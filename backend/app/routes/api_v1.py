import jwt
import math
import queue
import re
from datetime import date, datetime, timedelta, timezone

from flask import Blueprint, Response, request, current_app, stream_with_context
from flask_login import current_user, logout_user
from sqlalchemy import or_, func

from app.core.api_responses import resposta_ok, resposta_erro, ERRO_VALIDACAO, ERRO_NAO_ENCONTRADO, ERRO_INTERNO
from app.core.decorators import (
    admin_required,
    cargo_permitido,
    cargo_required,
    equipe_clinica_required,
    farmaceutico_required,
    medico_required,
)
from app.core.jwt_auth import jwt_ou_sessao_required, gerar_token, autenticar_requisicao, obter_usuario_do_token
from app.core import realtime
from app.core import push_service
from app.core.security import criptografar_senha, verificar_senha, validar_forca_senha
from app.database import db
from app.extensions import limiter
from app.models.campanha import Campanha
from app.models.device_token import DeviceToken
from app.models.doacao import Doacao
from app.models.feed_interacao import FeedInteracao
from app.models.farmacia import Farmacia
from app.models.idempotency import RequisicaoIdempotente
from app.models.instituicao import Instituicao
from app.models.log_atividade import LogAtividade
from app.models.medicamento import Medicamento
from app.models.medico import Medico
from app.models.paciente import Paciente
from app.models.receita import Receita
from app.models.reserva_oferta import ReservaOferta, StatusReserva
from app.models.oferta_medicamento import OfertaMedicamento
from app.models.aprovacao_farmaceutica import AprovacaoFarmaceutica, StatusAprovacao
from app.models.recuperacao_senha import RecuperacaoSenha
from app.models.usuario import Usuario
from app.schemas.med_schema import validar_entrada_medicamento
from app.services.triagem_service import TriagemMedicamentoService, TriagemError, TARJAS_VALIDAS
from app.utils.document_validation import validar_cpf
from app.utils.log_helper import registrar_log
from app.utils.sanitize import limpar
from app.utils.semaforo import calcular_status_semaforo
from app.utils.validators import sanitizar_input_string

api_v1_bp = Blueprint("api_v1", __name__, url_prefix="/api/v1")

CARGOS_CLINICA = ("Admin", "Operador", "Farmacêutico", "Médico")


def _paginacao():
    try:
        page = max(1, int(request.args.get("page", 1)))
        limit = max(1, min(100, int(request.args.get("limit", 20))))
    except (ValueError, TypeError):
        page, limit = 1, 20
    return page, limit


def _envelope_paginado(query, serializador, chave):
    page, limit = _paginacao()
    paginado = query.paginate(page=page, per_page=limit, error_out=False)
    return resposta_ok(
        {
            chave: [serializador(i) for i in paginado.items],
            "total": paginado.total,
            "pages": paginado.pages,
            "current_page": page,
            "per_page": limit,
            "has_next": paginado.has_next,
            "has_prev": paginado.has_prev,
        }
    )


def _usuario_json(u):
    return {
        "id": u.id,
        "nome": u.nome,
        "cpf": u.cpf,
        "email": u.email,
        "cargo": u.cargo,
        "ativo": u.ativo is not False,
        "farmacia_id": u.farmacia_id,
        "instituicao_id": u.instituicao_id,
    }


def _medicamento_json(m):
    return {
        "id": m.id,
        "nome": m.nome,
        "lote": m.lote,
        "data_validade": m.data_validade.isoformat() if m.data_validade else None,
        "data_validade_fmt": m.data_validade.strftime("%d/%m/%Y") if m.data_validade else "—",
        "quantidade": m.quantidade,
        "status_semaforo": m.status_semaforo,
        "semforo": {0: "SEGURO", 1: "ATENÇÃO", 2: "VENCIDO"}.get(m.status_semaforo, "—"),
        "tarja": m.tarja or "Sem Tarja",
        "principio_ativo": m.principio_ativo,
        "uso_continuo": bool(m.uso_continuo),
        "controlado": bool(m.controlado),
        "tipo_receita_requerida": m.tipo_receita_requerida,
    }


def _farmacia_json(f):
    return {
        "id": f.id,
        "nome": f.nome_fantasia,
        "razao_social": f.razao_social,
        "cnpj": f.cnpj,
        "endereco": f.endereco,
        "responsavel": f.responsavel,
        "latitude": f.latitude,
        "longitude": f.longitude,
    }


def _instituicao_json(i):
    return {
        "id": i.id,
        "nome": i.nome,
        "cnpj": i.cnpj,
        "endereco": i.endereco,
        "responsavel": i.responsavel,
        "telefone": i.telefone,
        "email": i.email,
        "ativo": bool(i.ativo),
    }


def _paciente_json(p):
    return {
        "id": p.id,
        "nome": p.nome,
        "cpf": p.cpf,
        "data_nascimento": p.data_nascimento.isoformat() if p.data_nascimento else None,
        "endereco": p.endereco,
        "telefone": p.telefone,
        "email": p.email,
    }


def _medico_json(m):
    return {
        "id": m.id,
        "nome": m.nome,
        "crm": m.crm,
        "especialidade": m.especialidade,
        "contato": m.contato,
    }


def _receita_json(r):
    return {
        "id": r.id,
        "paciente": _paciente_json(r.paciente) if r.paciente else None,
        "medico": _medico_json(r.medico) if r.medico else None,
        "medicamento": _medicamento_json(r.medicamento) if r.medicamento else None,
        "observacoes": r.observacoes,
        "tipo_receita": r.tipo_receita,
        "status": r.status,
        "data_emissao": r.data_emissao.isoformat() if r.data_emissao else None,
        "dispensada_em": r.dispensada_em.isoformat() if r.dispensada_em else None,
        "dispensada_por": r.dispensada_por.nome if r.dispensada_por else None,
    }


def _reserva_json(r):
    oferta = r.oferta
    return {
        "id": r.id,
        "oferta_id": r.oferta_id,
        "instituicao": _instituicao_json(r.instituicao) if r.instituicao else None,
        "quantidade_reservada": r.quantidade_reservada,
        "status": r.status,
        "observacoes": r.observacoes,
        "criado_em": r.criado_em.isoformat() if r.criado_em else None,
        "medicamento": _medicamento_json(oferta.medicamento) if oferta and oferta.medicamento else None,
        "farmacia_id": oferta.farmacia_id if oferta else None,
    }


@api_v1_bp.route("/auth/login", methods=["POST"])
@limiter.limit("10 per minute", methods=["POST"])
def login():
    dados = request.get_json(silent=True) or {}
    cpf_raw = limpar(str(dados.get("cpf", "")), max_len=20)
    cpf = "".join(filter(str.isdigit, cpf_raw))
    senha = limpar(str(dados.get("senha", "")), max_len=128)

    if not cpf or not senha:
        return resposta_erro(ERRO_VALIDACAO, "CPF e senha são obrigatórios.", 422)

    usuario = Usuario.query.filter_by(cpf=cpf).first()
    if not usuario or not verificar_senha(usuario.senha, senha):
        registrar_log("Login API v1 Falhou", f"Tentativa inválida (CPF: {cpf[:3]}***)")
        return resposta_erro("UNAUTHORIZED", "CPF ou senha incorretos.", 401)

    if usuario.ativo is False:
        return resposta_erro("FORBIDDEN", "Conta desativada.", 403)

    token = gerar_token(usuario)
    registrar_log("Login API v1", f'Usuário "{usuario.nome}" autenticado via JWT v1')
    return resposta_ok({"token": token, "usuario": _usuario_json(usuario)}, "Login realizado.")


@api_v1_bp.route("/auth/register", methods=["POST"])
@limiter.limit("5 per minute", methods=["POST"])
def register():
    dados = request.get_json(silent=True) or {}
    nome = sanitizar_input_string(str(dados.get("nome", "")), max_length=150)
    cpf_raw = limpar(str(dados.get("cpf", "")), max_len=20)
    cpf = "".join(filter(str.isdigit, cpf_raw))
    email = limpar(str(dados.get("email", "")), max_len=150)
    senha = limpar(str(dados.get("senha", "")), max_len=128)
    confirmar = limpar(str(dados.get("confirmar_senha", "")), max_len=128)

    if not nome or not cpf or not senha:
        return resposta_erro(ERRO_VALIDACAO, "Preencha todos os campos obrigatórios.", 422)
    if not validar_cpf(cpf):
        return resposta_erro(ERRO_VALIDACAO, "CPF inválido.", 422)
    senha_valida, senha_msg = validar_forca_senha(senha)
    if not senha_valida:
        return resposta_erro(ERRO_VALIDACAO, senha_msg, 422)
    if senha != confirmar:
        return resposta_erro(ERRO_VALIDACAO, "As senhas não coincidem.", 422)
    if Usuario.query.filter_by(cpf=cpf).first():
        return resposta_erro("CONFLICT", "Este CPF já está cadastrado.", 409)
    if email and Usuario.query.filter_by(email=email).first():
        return resposta_erro("CONFLICT", "Este e-mail já está cadastrado.", 409)

    try:
        usuario = Usuario(
            nome=nome,
            cpf=cpf,
            email=email or None,
            senha=criptografar_senha(senha),
            cargo="Voluntário",
            ativo=True,
        )
        db.session.add(usuario)
        db.session.commit()
        registrar_log("Cadastro API v1", f'Novo usuário "{nome}" cadastrado via API')
        return resposta_ok(_usuario_json(usuario), "Cadastro realizado.", 201)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao realizar cadastro.", 500)


@api_v1_bp.route("/auth/refresh", methods=["POST"])
@limiter.limit("30 per minute", methods=["POST"])
def refresh_token():
    auth = request.headers.get("Authorization", "")
    token = auth[7:].strip() if auth.startswith("Bearer ") else ""
    if not token:
        dados = request.get_json(silent=True) or {}
        token = str(dados.get("token", "")).strip()
    if not token:
        return resposta_erro("UNAUTHORIZED", "Token ausente.", 401)
    try:
        payload = jwt.decode(
            token,
            current_app.config["JWT_SECRET_KEY"],
            algorithms=["HS256"],
            leeway=timedelta(hours=24),
        )
        usuario = Usuario.query.get(int(payload["sub"]))
        if not usuario or not usuario.ativo or usuario.credencial_versao != payload.get("cred_versao", 1):
            return resposta_erro("UNAUTHORIZED", "Sessão inválida.", 401)
        return resposta_ok({"token": gerar_token(usuario), "usuario": _usuario_json(usuario)}, "Token renovado.")
    except jwt.PyJWTError:
        return resposta_erro("UNAUTHORIZED", "Token expirado ou inválido.", 401)


@api_v1_bp.route("/auth/me", methods=["GET"])
@jwt_ou_sessao_required
def me():
    usuario = autenticar_requisicao()
    return resposta_ok(_usuario_json(usuario))


@api_v1_bp.route("/auth/logout", methods=["POST"])
@jwt_ou_sessao_required
def logout():
    logout_user()
    return resposta_ok(mensagem="Logout realizado.")


@api_v1_bp.route("/auth/recover-password", methods=["POST"])
@limiter.limit("5 per minute; 20 per hour", methods=["POST"])
def recover_password():
    dados = request.get_json(silent=True) or {}
    identificador = limpar(str(dados.get("identificador", "") or dados.get("email", "")), max_len=150)
    clean_cpf = "".join(filter(str.isdigit, identificador))

    usuario = None
    if "@" in identificador:
        usuario = Usuario.query.filter(Usuario.email.ilike(identificador.strip())).first()
    elif len(clean_cpf) == 11:
        usuario = Usuario.query.filter_by(cpf=clean_cpf).first()
    if not usuario and identificador:
        usuario = Usuario.query.filter(
            or_(
                Usuario.email.ilike(identificador.strip()),
                Usuario.cpf == identificador.strip(),
                Usuario.cpf == clean_cpf,
            )
        ).first()

    resposta = {"mensagem": "Se o e-mail ou CPF estiver cadastrado, você receberá instruções de recuperação."}
    if usuario:
        existente = RecuperacaoSenha.query.filter(
            RecuperacaoSenha.usuario_id == usuario.id,
            RecuperacaoSenha.usado_em == None,
            RecuperacaoSenha.expira_em > datetime.utcnow(),
        ).first()
        if not existente:
            recuperacao = RecuperacaoSenha.criar_token(
                usuario_id=usuario.id, ip_origem=request.remote_addr, expiracao_minutos=15, max_tentativas=5
            )
            registrar_log("Recuperação de Senha API v1", f'Token gerado para "{usuario.nome}"')
            if current_app.config.get("ENV") != "production":
                resposta["token_desenvolvimento"] = recuperacao.token
    return resposta_ok(resposta)


@api_v1_bp.route("/dashboard", methods=["GET"])
@jwt_ou_sessao_required
def dashboard():
    hoje = date.today()
    em_30_dias = hoje + timedelta(days=30)
    try:
        vencidos = Medicamento.query.filter(Medicamento.data_validade < hoje).count()
    except Exception:
        vencidos = 0
    try:
        atencao = Medicamento.query.filter(
            Medicamento.data_validade >= hoje, Medicamento.data_validade <= em_30_dias
        ).count()
    except Exception:
        atencao = 0
    try:
        unidades_estoque = db.session.query(func.coalesce(func.sum(Medicamento.quantidade), 0)).scalar() or 0
    except Exception:
        unidades_estoque = 0
    try:
        controlados = Medicamento.query.filter(Medicamento.controlado == True).count()
    except Exception:
        controlados = 0
    try:
        receitas_pendentes = Receita.query.filter_by(status="pendente").count()
    except Exception:
        receitas_pendentes = 0
    try:
        reservas_pendentes = ReservaOferta.query.filter_by(status=StatusReserva.RESERVADA.value).count()
    except Exception:
        reservas_pendentes = 0

    return resposta_ok(
        {
            "medicamentos": Medicamento.query.count(),
            "vencidos": vencidos,
            "atencao": atencao,
            "unidades_estoque": int(unidades_estoque),
            "controlados": controlados,
            "doacoes": Doacao.query.count(),
            "pacientes": Paciente.query.count(),
            "medicos": Medico.query.count(),
            "farmacias": Farmacia.query.count(),
            "instituicoes": Instituicao.query.filter_by(ativo=True).count(),
            "receitas_pendentes": receitas_pendentes,
            "reservas_pendentes": reservas_pendentes,
        }
    )


@api_v1_bp.route("/inventario", methods=["GET"])
@jwt_ou_sessao_required
def listar_inventario():
    page, limit, sort_by, sort_order, search = 1, 20, "id", "desc", ""
    try:
        page = max(1, int(request.args.get("page", 1)))
        limit = max(1, min(100, int(request.args.get("limit", 20))))
        sort_by = request.args.get("sort_by", "id")
        sort_order = request.args.get("sort_order", "desc")
        search = request.args.get("search", "").strip()
    except (ValueError, TypeError):
        pass

    query = Medicamento.query
    tarja = request.args.get("tarja", "").strip()
    if tarja:
        query = query.filter(Medicamento.tarja == tarja)
    semaforo = request.args.get("semaforo", "").strip()
    if semaforo.isdigit():
        query = query.filter(Medicamento.status_semaforo == int(semaforo))
    if search:
        query = query.filter(
            or_(
                Medicamento.nome.ilike(f"%{search}%"),
                Medicamento.principio_ativo.ilike(f"%{search}%"),
                Medicamento.lote.ilike(f"%{search}%"),
            )
        )
    coluna = getattr(Medicamento, sort_by, Medicamento.id)
    query = query.order_by(coluna.asc() if sort_order == "asc" else coluna.desc())
    return _envelope_paginado(query, _medicamento_json, "medicamentos")


@api_v1_bp.route("/inventario", methods=["POST"])
@jwt_ou_sessao_required
@farmaceutico_required
def criar_medicamento():
    dados = request.get_json(silent=True) or {}
    campos = {
        "nome": str(dados.get("nome", "")).strip(),
        "lote": str(dados.get("lote", "")).strip(),
        "data_validade": str(dados.get("data_validade", "")).strip(),
        "quantidade": str(dados.get("quantidade", "")).strip(),
    }
    valido, erros = validar_entrada_medicamento(campos)
    if not valido:
        return resposta_erro(ERRO_VALIDACAO, "Dados inválidos.", 422, detalhes=erros)

    tarja = str(dados.get("tarja", "Sem Tarja")).strip()
    if tarja not in TARJAS_VALIDAS:
        tarja = "Sem Tarja"

    try:
        data_dt = datetime.strptime(campos["data_validade"], "%Y-%m-%d").date()
        med = Medicamento(
            nome=campos["nome"],
            lote=campos["lote"],
            data_validade=data_dt,
            quantidade=int(campos["quantidade"]),
            status_semaforo=calcular_status_semaforo(data_dt),
            tarja=tarja,
            principio_ativo=dados.get("principio_ativo") or None,
            uso_continuo=bool(dados.get("uso_continuo")),
            referencia_id=dados.get("referencia_id"),
        )
        db.session.add(med)
        db.session.commit()
        registrar_log("Novo Medicamento API v1", f'"{med.nome}" cadastrado via API v1')
        return resposta_ok(_medicamento_json(med), "Medicamento cadastrado.", 201)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao cadastrar medicamento.", 500)


@api_v1_bp.route("/inventario/<int:med_id>", methods=["GET"])
@jwt_ou_sessao_required
def detalhe_medicamento(med_id):
    med = db.session.get(Medicamento, med_id)
    if not med:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Medicamento não encontrado.", 404)
    dados = _medicamento_json(med)
    dados["created_at"] = med.created_at.isoformat() if getattr(med, "created_at", None) else None
    return resposta_ok(dados)


@api_v1_bp.route("/inventario/<int:med_id>", methods=["DELETE"])
@jwt_ou_sessao_required
@admin_required
def excluir_medicamento(med_id):
    med = db.session.get(Medicamento, med_id)
    if not med:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Medicamento não encontrado.", 404)
    try:
        nome = med.nome
        db.session.delete(med)
        db.session.commit()
        registrar_log("Exclusão de Medicamento API v1", f'"{nome}" removido via API v1')
        return resposta_ok(mensagem=f'Medicamento "{nome}" removido.')
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao remover medicamento.", 500)


@api_v1_bp.route("/medicamentos/buscar", methods=["GET"])
@jwt_ou_sessao_required
@equipe_clinica_required
def buscar_medicamentos():
    termo = request.args.get("q", "").strip()
    if len(termo) < 2:
        return resposta_ok([])
    internos = Medicamento.query.filter(Medicamento.nome.ilike(f"%{termo}%")).limit(10).all()
    return resposta_ok(
        [
            {
                "id": m.id,
                "nome": m.nome,
                "principio_ativo": m.principio_ativo or "",
                "tarja": m.tarja or "Sem Tarja",
                "quantidade": m.quantidade,
                "fonte": "Interno",
            }
            for m in internos
        ]
    )


@api_v1_bp.route("/triagem", methods=["POST"])
@jwt_ou_sessao_required
@cargo_required("Admin", "Operador", "Farmacêutico")
def triagem():
    dados = request.get_json(silent=True) or {}
    try:
        medicamento, aviso = TriagemMedicamentoService.processar_triagem(
            nome=str(dados.get("nome", "")).strip(),
            lote=str(dados.get("lote", "")).strip(),
            data_validade_str=str(dados.get("data_validade", "")).strip(),
            quantidade_str=str(dados.get("quantidade", "")).strip(),
            tarja=str(dados.get("tarja", "Sem Tarja")).strip(),
            principio_ativo=dados.get("principio_ativo"),
            doador=str(dados.get("doador", "")).strip() or "Não informado",
            observacoes=dados.get("observacoes"),
        )
        db.session.add(medicamento)
        db.session.commit()
        registrar_log("Triagem API v1", f'"{medicamento.nome}" recebido via API v1')
        return resposta_ok(_medicamento_json(medicamento), aviso, 201)
    except TriagemError as e:
        return resposta_erro(ERRO_VALIDACAO, e.mensagem, 422)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao registrar medicamento.", 500)


@api_v1_bp.route("/doacoes", methods=["GET"])
@jwt_ou_sessao_required
def listar_doacoes():
    def serializar(d):
        return {
            "id": d.id,
            "medicamento": d.medicamento.nome if d.medicamento else "—",
            "quantidade": d.quantidade,
            "peso_gramas": d.peso_gramas,
            "status_conferencia": d.status_conferencia,
            "cancelado": bool(d.cancelado),
            "data": d.data_doacao.strftime("%d/%m/%Y %H:%M") if d.data_doacao else "—",
            "usuario": d.usuario.nome if d.usuario else "—",
        }

    query = Doacao.query.order_by(Doacao.data_doacao.desc())
    return _envelope_paginado(query, serializar, "doacoes")


@api_v1_bp.route("/pacientes", methods=["GET"])
@jwt_ou_sessao_required
def listar_pacientes():
    query = Paciente.query.order_by(Paciente.nome)
    search = request.args.get("search", "").strip()
    if search:
        query = query.filter(
            or_(Paciente.nome.ilike(f"%{search}%"), Paciente.cpf.ilike(f"%{search}%"))
        )
    return _envelope_paginado(query, _paciente_json, "pacientes")


@api_v1_bp.route("/pacientes", methods=["POST"])
@jwt_ou_sessao_required
@cargo_required("Admin", "Médico", "Operador", "Farmacêutico")
def criar_paciente():
    dados = request.get_json(silent=True) or {}
    nome = sanitizar_input_string(str(dados.get("nome", "")), max_length=150)
    cpf_raw = limpar(str(dados.get("cpf", "")), max_len=20)
    cpf = "".join(filter(str.isdigit, cpf_raw))

    if not nome or not cpf:
        return resposta_erro(ERRO_VALIDACAO, "Nome e CPF são obrigatórios.", 422)
    if not validar_cpf(cpf):
        return resposta_erro(ERRO_VALIDACAO, "CPF inválido.", 422)
    if Paciente.query.filter_by(cpf=cpf).first():
        return resposta_erro("CONFLICT", "CPF já cadastrado.", 409)

    data_nasc = None
    try:
        data_nasc = datetime.strptime(str(dados.get("data_nascimento", "")), "%Y-%m-%d").date()
    except (ValueError, TypeError):
        return resposta_erro(ERRO_VALIDACAO, "Data de nascimento inválida (YYYY-MM-DD).", 422)

    try:
        paciente = Paciente(
            nome=nome,
            cpf=cpf,
            data_nascimento=data_nasc,
            endereco=limpar(str(dados.get("endereco", "")), max_len=255) or None,
            telefone=limpar(str(dados.get("telefone", "")), max_len=20) or None,
            email=limpar(str(dados.get("email", "")), max_len=150) or None,
        )
        db.session.add(paciente)
        db.session.commit()
        registrar_log("Novo Paciente API v1", f'"{nome}" cadastrado via API')
        return resposta_ok(_paciente_json(paciente), "Paciente cadastrado.", 201)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao cadastrar paciente.", 500)


@api_v1_bp.route("/pacientes/<int:pid>", methods=["GET"])
@jwt_ou_sessao_required
def detalhe_paciente(pid):
    paciente = db.session.get(Paciente, pid)
    if not paciente:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Paciente não encontrado.", 404)
    return resposta_ok(_paciente_json(paciente))


@api_v1_bp.route("/medicos", methods=["GET"])
@jwt_ou_sessao_required
def listar_medicos():
    query = Medico.query.order_by(Medico.nome)
    return _envelope_paginado(query, _medico_json, "medicos")


@api_v1_bp.route("/medicos", methods=["POST"])
@jwt_ou_sessao_required
@medico_required
def criar_medico():
    dados = request.get_json(silent=True) or {}
    nome = sanitizar_input_string(str(dados.get("nome", "")), max_length=150)
    crm = limpar(str(dados.get("crm", "")), max_len=30)
    especialidade = sanitizar_input_string(str(dados.get("especialidade", "")), max_length=100)

    if not nome or not crm or not especialidade:
        return resposta_erro(ERRO_VALIDACAO, "Nome, CRM e especialidade são obrigatórios.", 422)
    if Medico.query.filter_by(crm=crm).first():
        return resposta_erro("CONFLICT", "CRM já cadastrado.", 409)

    try:
        medico = Medico(
            nome=nome,
            crm=crm,
            especialidade=especialidade,
            contato=limpar(str(dados.get("contato", "")), max_len=30) or None,
        )
        db.session.add(medico)
        db.session.commit()
        registrar_log("Novo Médico API v1", f'"{nome}" (CRM {crm}) cadastrado via API')
        return resposta_ok(_medico_json(medico), "Médico cadastrado.", 201)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao cadastrar médico.", 500)


@api_v1_bp.route("/farmacias", methods=["GET"])
@jwt_ou_sessao_required
def listar_farmacias_v1():
    query = Farmacia.query.order_by(Farmacia.nome_fantasia)
    search = request.args.get("search", "").strip()
    if search:
        query = query.filter(
            or_(
                Farmacia.nome_fantasia.ilike(f"%{search}%"),
                Farmacia.razao_social.ilike(f"%{search}%"),
                Farmacia.endereco.ilike(f"%{search}%"),
            )
        )
    return _envelope_paginado(query, _farmacia_json, "farmacias")


@api_v1_bp.route("/farmacias", methods=["POST"])
@jwt_ou_sessao_required
@admin_required
def criar_farmacia():
    dados = request.get_json(silent=True) or {}
    nome = sanitizar_input_string(str(dados.get("nome_fantasia", "") or dados.get("nome", "")), max_length=150)
    cnpj = "".join(filter(str.isdigit, str(dados.get("cnpj", ""))))
    endereco = sanitizar_input_string(str(dados.get("endereco", "")), max_length=255)
    responsavel = sanitizar_input_string(str(dados.get("responsavel", "")), max_length=150)

    if not nome or not cnpj or not endereco or not responsavel:
        return resposta_erro(ERRO_VALIDACAO, "Nome, CNPJ, endereço e responsável são obrigatórios.", 422)
    if Farmacia.query.filter_by(cnpj=cnpj).first():
        return resposta_erro("CONFLICT", "CNPJ já cadastrado.", 409)

    try:
        farmacia = Farmacia(
            nome_fantasia=nome,
            razao_social=limpar(str(dados.get("razao_social", "")), max_len=200) or None,
            cnpj=cnpj,
            endereco=endereco,
            responsavel=responsavel,
            latitude=dados.get("latitude"),
            longitude=dados.get("longitude"),
        )
        db.session.add(farmacia)
        db.session.commit()
        registrar_log("Nova Farmácia API v1", f'"{nome}" cadastrada via API')
        return resposta_ok(_farmacia_json(farmacia), "Farmácia cadastrada.", 201)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao cadastrar farmácia.", 500)


@api_v1_bp.route("/instituicoes", methods=["GET"])
@jwt_ou_sessao_required
def listar_instituicoes():
    query = Instituicao.query.filter_by(ativo=True).order_by(Instituicao.nome)
    return _envelope_paginado(query, _instituicao_json, "instituicoes")


@api_v1_bp.route("/prescricoes", methods=["GET"])
@jwt_ou_sessao_required
@cargo_required("Admin", "Médico", "Farmacêutico", "Operador")
def listar_prescricoes():
    query = (
        Receita.query.order_by(Receita.data_emissao.desc())
    )
    status = request.args.get("status", "").strip()
    if status:
        query = query.filter(Receita.status == status)
    return resposta_ok(
        {
            "prescricoes": [_receita_json(r) for r in query.limit(200).all()],
            "total": query.count(),
        }
    )


@api_v1_bp.route("/prescricoes", methods=["POST"])
@jwt_ou_sessao_required
@medico_required
def criar_prescricao():
    dados = request.get_json(silent=True) or {}
    paciente_id = dados.get("paciente_id", type=int)
    medico_id = dados.get("medico_id", type=int)
    medicamento_id = dados.get("medicamento_id", type=int) or None
    observacoes = limpar(str(dados.get("observacoes", "")), max_len=1000)
    tipo_receita = limpar(str(dados.get("tipo_receita", "")), max_len=60) or None

    if not paciente_id or not medico_id:
        return resposta_erro(ERRO_VALIDACAO, "Selecione o paciente e o médico.", 422)
    paciente = db.session.get(Paciente, paciente_id)
    medico = db.session.get(Medico, medico_id)
    if not paciente or not medico:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Paciente ou médico não encontrado.", 404)

    if medicamento_id:
        med = db.session.get(Medicamento, medicamento_id)
        if med and med.controlado and not tipo_receita:
            return resposta_erro(
                ERRO_VALIDACAO,
                f'"{med.nome}" é controlado (Portaria 344). O tipo de receita especial é obrigatório.',
                422,
            )

    try:
        receita = Receita(
            paciente_id=paciente_id,
            medico_id=medico_id,
            medicamento_id=medicamento_id,
            observacoes=observacoes or None,
            tipo_receita=tipo_receita,
            status="pendente",
        )
        db.session.add(receita)
        db.session.commit()
        registrar_log(
            "Prescrição API v1",
            f'Receita #{receita.id} emitida por "{medico.nome}" para "{paciente.nome}"',
        )
        return resposta_ok(_receita_json(receita), "Prescrição emitida.", 201)
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao emitir prescrição.", 500)


@api_v1_bp.route("/prescricoes/<int:rid>/dispensar", methods=["POST"])
@jwt_ou_sessao_required
@farmaceutico_required
def dispensar_prescricao(rid):
    receita = db.session.get(Receita, rid)
    if not receita:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Receita não encontrada.", 404)
    if receita.status == "dispensada":
        return resposta_erro("CONFLICT", "Esta receita já foi dispensada.", 409)

    if receita.medicamento and receita.medicamento.controlado:
        if not receita.tipo_receita:
            return resposta_erro(
                ERRO_VALIDACAO,
                "Medicamento controlado (Portaria 344) exige tipo de receita especial.",
                422,
            )
        crm = receita.medico.crm if receita.medico else ""
        if not crm or len(re.sub(r"\D", "", crm)) < 4:
            return resposta_erro(ERRO_VALIDACAO, "CRM do médico prescriptor inválido.", 422)

    try:
        usuario = autenticar_requisicao()
        receita.status = "dispensada"
        receita.dispensada_em = datetime.utcnow()
        receita.dispensada_por_id = usuario.id
        db.session.commit()
        registrar_log(
            "Dispensação API v1",
            f'Receita #{receita.id} dispensada por "{usuario.nome}"',
        )
        return resposta_ok(_receita_json(receita), "Receita dispensada.")
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao dispensar receita.", 500)


@api_v1_bp.route("/reservas", methods=["GET"])
@jwt_ou_sessao_required
@cargo_required(*CARGOS_CLINICA)
def listar_reservas_v1():
    query = ReservaOferta.query.order_by(ReservaOferta.criado_em.desc())
    status = request.args.get("status", "").strip()
    if status:
        query = query.filter(ReservaOferta.status == status)
    return resposta_ok(
        {
            "reservas": [_reserva_json(r) for r in query.limit(300).all()],
            "total": query.count(),
        }
    )


def _verificar_permissao_reserva(reserva):
    usuario = autenticar_requisicao()
    if cargo_permitido(usuario.cargo, ("Admin",)):
        return usuario, None
    if not cargo_permitido(usuario.cargo, ("Admin", "Farmacêutico")):
        return usuario, resposta_erro("FORBIDDEN", "Apenas farmacêuticos ou administradores.", 403)
    if usuario.farmacia_id != reserva.oferta.farmacia_id:
        return usuario, resposta_erro("FORBIDDEN", "Reserva de outra farmácia.", 403)
    return usuario, None


@api_v1_bp.route("/reservas/<int:rid>/aprovar", methods=["POST"])
@jwt_ou_sessao_required
def aprovar_reserva(rid):
    reserva = db.session.get(ReservaOferta, rid)
    if not reserva:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Reserva não encontrada.", 404)
    usuario, erro = _verificar_permissao_reserva(reserva)
    if erro:
        return erro
    if reserva.status != StatusReserva.RESERVADA.value:
        return resposta_erro("CONFLICT", "Reserva não está em status Reservada.", 409)

    from app.models.receita_anexo import ReceitaAnexo

    if reserva.oferta.medicamento.controlado:
        if not ReceitaAnexo.query.filter_by(reserva_id=reserva.id).first():
            return resposta_erro(
                ERRO_VALIDACAO,
                "Medicamento controlado exige receita digitalizada anexada antes da aprovação.",
                422,
            )

    try:
        dados = request.get_json(silent=True) or {}
        aprovacao = AprovacaoFarmaceutica(
            reserva_id=reserva.id,
            usuario_id=usuario.id,
            status=StatusAprovacao.APROVADA.value,
            observacoes=limpar(str(dados.get("observacoes", "")), max_len=500) or None,
        )
        db.session.add(aprovacao)
        if not reserva.aprovar() or not reserva.oferta.aprovar():
            db.session.rollback()
            return resposta_erro("CONFLICT", "Erro ao aprovar reserva.", 409)
        db.session.commit()
        registrar_log("Aprovação Farmacêutica API v1", f"Reserva {reserva.id} aprovada por {usuario.nome}")
        return resposta_ok(_reserva_json(reserva), "Reserva aprovada.")
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao aprovar reserva.", 500)


@api_v1_bp.route("/reservas/<int:rid>/rejeitar", methods=["POST"])
@jwt_ou_sessao_required
def rejeitar_reserva_v1(rid):
    reserva = db.session.get(ReservaOferta, rid)
    if not reserva:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Reserva não encontrada.", 404)
    usuario, erro = _verificar_permissao_reserva(reserva)
    if erro:
        return erro
    if reserva.status not in [StatusReserva.RESERVADA.value, StatusReserva.APROVADA.value]:
        return resposta_erro("CONFLICT", "Reserva não pode ser rejeitada no status atual.", 409)

    try:
        dados = request.get_json(silent=True) or {}
        motivo = limpar(str(dados.get("motivo", "")), max_len=500)
        aprovacao = AprovacaoFarmaceutica(
            reserva_id=reserva.id,
            usuario_id=usuario.id,
            status=StatusAprovacao.REJEITADA.value,
            observacoes=motivo or None,
        )
        db.session.add(aprovacao)
        if not reserva.rejeitar(usuario.id, motivo):
            db.session.rollback()
            return resposta_erro("CONFLICT", "Erro ao rejeitar reserva.", 409)
        if reserva.oferta:
            OfertaMedicamento.liberar_reserva_atomico(db.session, reserva.oferta.id, reserva.quantidade_reservada)
        db.session.commit()
        registrar_log("Rejeição Farmacêutica API v1", f"Reserva {reserva.id} rejeitada por {usuario.nome}")
        return resposta_ok(_reserva_json(reserva), "Reserva rejeitada.")
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao rejeitar reserva.", 500)


@api_v1_bp.route("/mapa/estabelecimentos", methods=["GET"])
@jwt_ou_sessao_required
def mapa_estabelecimentos():
    farmacias = Farmacia.query.filter(Farmacia.latitude.isnot(None), Farmacia.longitude.isnot(None)).all()
    pontos = [
        {
            "id": f.id,
            "nome": f.nome_fantasia,
            "tipo": "farmacia",
            "endereco": f.endereco,
            "latitude": f.latitude,
            "longitude": f.longitude,
            "parceiro": True,
        }
        for f in farmacias
    ]
    return resposta_ok({"pontos": pontos, "total": len(pontos)})


@api_v1_bp.route("/busca", methods=["GET"])
@jwt_ou_sessao_required
def busca_global():
    termo = request.args.get("q", "").strip()
    if len(termo) < 2:
        return resposta_ok({"medicamentos": [], "pacientes": [], "medicos": [], "farmacias": []})
    like = f"%{termo}%"
    return resposta_ok(
        {
            "medicamentos": [
                _medicamento_json(m)
                for m in Medicamento.query.filter(Medicamento.nome.ilike(like)).limit(10).all()
            ],
            "pacientes": [
                _paciente_json(p)
                for p in Paciente.query.filter(Paciente.nome.ilike(like)).limit(10).all()
            ],
            "medicos": [
                _medico_json(m)
                for m in Medico.query.filter(Medico.nome.ilike(like)).limit(10).all()
            ],
            "farmacias": [
                _farmacia_json(f)
                for f in Farmacia.query.filter(Farmacia.nome_fantasia.ilike(like)).limit(10).all()
            ],
        }
    )


@api_v1_bp.route("/usuarios", methods=["GET"])
@jwt_ou_sessao_required
@admin_required
def listar_usuarios():
    query = Usuario.query.order_by(Usuario.nome)
    return _envelope_paginado(query, _usuario_json, "usuarios")


@api_v1_bp.route("/logs", methods=["GET"])
@jwt_ou_sessao_required
@admin_required
def listar_logs():
    def serializar(l):
        return {
            "id": l.id,
            "acao": l.acao,
            "detalhes": l.detalhes,
            "usuario": l.usuario.nome if l.usuario else None,
            "ip": l.ip,
            "created_at": l.created_at.strftime("%d/%m/%Y %H:%M:%S") if l.created_at else None,
        }

    query = LogAtividade.query.order_by(LogAtividade.created_at.desc())
    return _envelope_paginado(query, serializar, "logs")


def _haversine_km(lat1, lng1, lat2, lng2):
    raio_terra = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * raio_terra * math.asin(math.sqrt(a))


def _coords_usuario(usuario):
    farmacia_id = getattr(usuario, "farmacia_id", None)
    if not farmacia_id:
        return None, None
    farmacia = db.session.get(Farmacia, farmacia_id)
    if farmacia and farmacia.latitude is not None and farmacia.longitude is not None:
        return farmacia.latitude, farmacia.longitude
    return None, None


def _mascarar_nome(nome):
    if not nome:
        return None
    partes = str(nome).strip().split()
    if len(partes) == 1:
        return partes[0]
    return f"{partes[0]} {partes[-1][0].upper()}."


def _feed_item(tipo, titulo, descricao, criado_em, status=None, autor=None, usuario=None, extra=None):
    lat, lng = _coords_usuario(usuario) if usuario else (None, None)
    item = {
        "tipo": tipo,
        "titulo": titulo,
        "descricao": descricao,
        "status": status,
        "autor": autor,
        "criado_em": criado_em.isoformat() if hasattr(criado_em, "isoformat") else None,
        "latitude": lat,
        "longitude": lng,
    }
    if extra:
        item.update(extra)
    return item


def _interacoes_por_campanha(campanha_ids):
    resultado = {}
    if not campanha_ids:
        return resultado
    reacoes_validas = ("posso_retirar", "tenho_unidade", "confirmado")
    for inter in FeedInteracao.query.filter(FeedInteracao.campanha_id.in_(campanha_ids)).order_by(FeedInteracao.created_at.asc()).all():
        entrada = resultado.setdefault(inter.campanha_id, {"reacoes": {}, "comentarios": []})
        if inter.tipo == "reacao" and inter.reacao in reacoes_validas:
            contagem = entrada["reacoes"].setdefault(inter.reacao, {"total": 0, "eu_reagi": False})
            contagem["total"] += 1
            if inter.usuario_id == current_user.id:
                contagem["eu_reagi"] = True
        elif inter.tipo == "comentario" and inter.texto:
            if len(entrada["comentarios"]) < 5:
                autor = db.session.get(Usuario, inter.usuario_id)
                entrada["comentarios"].append(
                    {
                        "autor": _mascarar_nome(autor.nome if autor else None),
                        "texto": inter.texto,
                        "criado_em": inter.created_at.isoformat() if inter.created_at else None,
                    }
                )
    for entrada in resultado.values():
        entrada.setdefault("reacoes", {})
        entrada.setdefault("comentarios", [])
    return resultado


@api_v1_bp.route("/feed", methods=["GET"])
@jwt_ou_sessao_required
def feed_publico():
    limite = min(request.args.get("limite", 30, type=int) or 30, 100)
    pagina = max(request.args.get("pagina", 1, type=int) or 1, 1)
    lat = request.args.get("lat", type=float)
    lng = request.args.get("lng", type=float)
    raio_km = request.args.get("raio_km", type=float)
    usar_geo = lat is not None and lng is not None
    if usar_geo and raio_km is None:
        raio_km = 50.0

    busca_por_fonte = min(pagina * limite, 300)
    itens = []
    agora = datetime.utcnow()
    campanhas = (
        Campanha.query.filter(
            Campanha.status == "ativa",
            Campanha.oculto.is_(False),
            (Campanha.expira_em.is_(None)) | (Campanha.expira_em > agora),
        )
        .order_by(Campanha.created_at.desc())
        .limit(busca_por_fonte)
        .all()
    )
    interacoes = _interacoes_por_campanha([c.id for c in campanhas])
    for c in campanhas:
        autor = db.session.get(Usuario, c.criador_id) if c.criador_id else None
        itens.append(
            _feed_item(
                "campanha",
                c.titulo,
                c.descricao,
                c.created_at,
                status=c.status,
                autor=_mascarar_nome(autor.nome if autor else None),
                usuario=autor,
                extra={
                    "id": c.id,
                    "proprio": c.criador_id == current_user.id,
                    "campanha_tipo": c.tipo,
                    "e_status_relampago": c.tipo == "alerta" and c.expira_em is not None,
                    "expira_em": c.expira_em.isoformat() if c.expira_em else None,
                    "data_fim": c.data_fim.isoformat() if c.data_fim else None,
                    **interacoes.get(c.id, {}),
                },
            )
        )

    doacoes = (
        Doacao.query.filter(Doacao.cancelado.is_(False))
        .order_by(Doacao.data_doacao.desc())
        .limit(busca_por_fonte)
        .all()
    )
    for d in doacoes:
        nome = d.medicamento.nome if d.medicamento else f"Medicamento #{d.medicamento_id}"
        itens.append(
            _feed_item(
                "doacao",
                f"Doação de {nome}",
                f"{d.quantidade} unidade(s) doadas por {_mascarar_nome(d.usuario.nome if d.usuario else None) or 'um usuário'}.",
                d.data_doacao,
                status=d.status_conferencia,
                autor=_mascarar_nome(d.usuario.nome if d.usuario else None),
                usuario=d.usuario,
                extra={"doacao_id": d.id, "medicamento_id": d.medicamento_id, "quantidade": d.quantidade},
            )
        )

    if usar_geo:
        filtrados = []
        for item in itens:
            if item["latitude"] is None or item["longitude"] is None:
                continue
            distancia = _haversine_km(lat, lng, item["latitude"], item["longitude"])
            if distancia <= raio_km:
                item["distancia_km"] = round(distancia, 2)
                filtrados.append(item)
        itens = filtrados

    itens.sort(key=lambda i: i["criado_em"] or "", reverse=True)
    total = len(itens)
    inicio = (pagina - 1) * limite
    paginas = max((total + limite - 1) // limite, 1)
    return resposta_ok(
        {
            "itens": itens[inicio : inicio + limite],
            "total": total,
            "pagina": pagina,
            "paginas": paginas,
            "limite": limite,
        }
    )


@api_v1_bp.route("/feed/publicacoes", methods=["POST"])
@jwt_ou_sessao_required
def criar_publicacao_feed():
    chave_idempotencia = request.headers.get("Idempotency-Key", "").strip()[:80]
    if chave_idempotencia:
        existente = RequisicaoIdempotente.query.filter_by(
            chave=chave_idempotencia, usuario_id=current_user.id
        ).first()
        if existente:
            return Response(existente.resposta or "{}", status=existente.status_code, mimetype="application/json")

    dados = request.get_json(silent=True) or {}
    titulo = sanitizar_input_string(dados.get("titulo", ""), max_length=200)
    mensagem = sanitizar_input_string(dados.get("mensagem", ""), max_length=2000)
    tipo = str(dados.get("tipo", "informativo")).strip().lower()
    if tipo not in ("informativo", "alerta", "arrecadacao"):
        tipo = "informativo"
    if not titulo or not mensagem:
        return resposta_erro(ERRO_VALIDACAO, "Título e mensagem são obrigatórios.", 422)

    expira_em = None
    duracao_horas = dados.get("duracao_horas")
    if duracao_horas is not None:
        try:
            horas = int(duracao_horas)
            if horas in (24, 48, 72):
                expira_em = datetime.utcnow() + timedelta(hours=horas)
        except (TypeError, ValueError):
            pass
    if expira_em is None and dados.get("expira_em"):
        try:
            expira_em = datetime.fromisoformat(str(dados["expira_em"]).replace("Z", "+00:00"))
            if expira_em.tzinfo is not None:
                expira_em = expira_em.replace(tzinfo=None)
            if expira_em <= datetime.utcnow():
                expira_em = None
        except (TypeError, ValueError):
            expira_em = None

    campanha = Campanha(
        titulo=titulo,
        descricao=mensagem,
        tipo=tipo,
        data_inicio=date.today(),
        status="ativa",
        criador_id=current_user.id,
        expira_em=expira_em,
    )
    db.session.add(campanha)
    try:
        db.session.commit()
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao publicar.", 500)

    realtime.emitir_evento("feed_atualizado", {"id": campanha.id, "tipo": "publicacao"})
    realtime.emitir_evento("novo_post_feed", {"id": campanha.id, "tipo": tipo})
    if expira_em is not None:
        realtime.emitir_evento("status_atualizado", {"id": campanha.id, "expira_em": expira_em.isoformat()})
    push_service.notificar_usuarios(
        f"[RedeVita] {titulo}",
        mensagem[:180],
        {"tipo": "feed", "campanha_id": campanha.id},
        excluir_usuario_id=current_user.id,
    )
    registrar_log("Publicação no feed", f'"{titulo}" publicada via API v1 por {current_user.nome}')
    resposta = resposta_ok(
        {"id": campanha.id, "titulo": campanha.titulo, "tipo": campanha.tipo, "status": campanha.status, "expira_em": expira_em.isoformat() if expira_em else None},
        "Publicação criada.",
        201,
    )
    if chave_idempotencia:
        db.session.add(
            RequisicaoIdempotente(
                chave=chave_idempotencia,
                usuario_id=current_user.id,
                endpoint="/feed/publicacoes",
                status_code=resposta[1],
                resposta=resposta[0].get_data(as_text=True),
            )
        )
        db.session.commit()
    return resposta


def _obter_campanha_feed(item_id):
    campanha = db.session.get(Campanha, item_id)
    if not campanha:
        return None, resposta_erro(ERRO_NAO_ENCONTRADO, "Publicação não encontrada.", 404)
    return campanha, None


@api_v1_bp.route("/feed/<tipo>/<int:item_id>/ocultar", methods=["POST"])
@jwt_ou_sessao_required
def ocultar_item_feed(tipo, item_id):
    if tipo not in ("campanha", "publicacao"):
        return resposta_erro(ERRO_VALIDACAO, "Apenas publicações podem ser ocultadas.", 422)
    campanha, erro = _obter_campanha_feed(item_id)
    if erro:
        return erro
    eh_dono = campanha.criador_id == current_user.id
    eh_admin = cargo_permitido(current_user.cargo, ("Admin",))
    if not (eh_dono or eh_admin):
        return resposta_erro("FORBIDDEN", "Sem permissão para ocultar este item.", 403)
    campanha.oculto = True
    db.session.commit()
    realtime.emitir_evento("feed_atualizado", {"id": campanha.id, "tipo": "ocultar"})
    return resposta_ok({"id": campanha.id, "oculto": True}, "Publicação ocultada.")


@api_v1_bp.route("/feed/<tipo>/<int:item_id>/denunciar", methods=["POST"])
@jwt_ou_sessao_required
def denunciar_item_feed(tipo, item_id):
    if tipo not in ("campanha", "publicacao"):
        return resposta_erro(ERRO_VALIDACAO, "Apenas publicações podem ser denunciadas.", 422)
    campanha, erro = _obter_campanha_feed(item_id)
    if erro:
        return erro
    dados = request.get_json(silent=True) or {}
    motivo = sanitizar_input_string(dados.get("motivo", ""), max_length=500)
    campanha.denuncias = (campanha.denuncias or 0) + 1
    ocultou = False
    if campanha.denuncias >= 3:
        campanha.oculto = True
        ocultou = True
    db.session.commit()
    registrar_log(
        "Denúncia no feed",
        f'Publicação #{campanha.id} denunciada por {current_user.nome} ({campanha.denuncias}x). Motivo: {motivo or "não informado"}',
    )
    realtime.emitir_evento("feed_atualizado", {"id": campanha.id, "tipo": "denuncia"})
    return resposta_ok({"id": campanha.id, "denuncias": campanha.denuncias, "oculto": ocultou}, "Denúncia registrada.")


@api_v1_bp.route("/feed/<tipo>/<int:item_id>/reagir", methods=["POST"])
@jwt_ou_sessao_required
def reagir_feed(tipo, item_id):
    if tipo not in ("campanha", "publicacao"):
        return resposta_erro(ERRO_VALIDACAO, "Apenas publicações aceitam reações.", 422)
    campanha, erro = _obter_campanha_feed(item_id)
    if erro:
        return erro
    dados = request.get_json(silent=True) or {}
    reacao = str(dados.get("reacao", "")).strip()
    if reacao not in ("posso_retirar", "tenho_unidade", "confirmado"):
        return resposta_erro(ERRO_VALIDACAO, "Reação inválida.", 422)
    existente = FeedInteracao.query.filter_by(
        campanha_id=campanha.id, usuario_id=current_user.id, tipo="reacao"
    ).first()
    if existente:
        existente.reacao = reacao
    else:
        db.session.add(FeedInteracao(campanha_id=campanha.id, usuario_id=current_user.id, tipo="reacao", reacao=reacao))
    try:
        db.session.commit()
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao registrar reação.", 500)
    realtime.emitir_evento("reacao_feed", {"id": campanha.id, "reacao": reacao})
    return resposta_ok({"id": campanha.id, "reacao": reacao}, "Reação registrada.")


@api_v1_bp.route("/feed/<tipo>/<int:item_id>/comentar", methods=["POST"])
@jwt_ou_sessao_required
def comentar_feed(tipo, item_id):
    if tipo not in ("campanha", "publicacao"):
        return resposta_erro(ERRO_VALIDACAO, "Apenas publicações aceitam comentários.", 422)
    campanha, erro = _obter_campanha_feed(item_id)
    if erro:
        return erro
    dados = request.get_json(silent=True) or {}
    texto = sanitizar_input_string(dados.get("texto", ""), max_length=500)
    if not texto:
        return resposta_erro(ERRO_VALIDACAO, "Comentário vazio.", 422)
    db.session.add(
        FeedInteracao(campanha_id=campanha.id, usuario_id=current_user.id, tipo="comentario", texto=texto)
    )
    try:
        db.session.commit()
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao comentar.", 500)
    realtime.emitir_evento("reacao_feed", {"id": campanha.id, "tipo": "comentario"})
    return resposta_ok({"id": campanha.id}, "Comentário publicado.", 201)


@api_v1_bp.route("/devices/register", methods=["POST"])
@jwt_ou_sessao_required
def registrar_device():
    dados = request.get_json(silent=True) or {}
    token = str(dados.get("token", "")).strip()
    plataforma = str(dados.get("plataforma", "android")).strip().lower()
    if not token:
        return resposta_erro(ERRO_VALIDACAO, "Token do dispositivo é obrigatório.", 422)
    if plataforma not in ("android", "ios", "web", "windows", "macos"):
        plataforma = "android"

    device = DeviceToken.query.filter_by(token=token).first()
    if device:
        device.usuario_id = current_user.id
        device.plataforma = plataforma
        device.ativo = True
    else:
        device = DeviceToken(usuario_id=current_user.id, token=token, plataforma=plataforma)
        db.session.add(device)
    try:
        db.session.commit()
    except Exception:
        db.session.rollback()
        return resposta_erro(ERRO_INTERNO, "Erro ao registrar dispositivo.", 500)
    return resposta_ok({"id": device.id}, "Dispositivo registrado.")


@api_v1_bp.route("/devices/register", methods=["DELETE"])
@jwt_ou_sessao_required
def remover_device():
    dados = request.get_json(silent=True) or {}
    token = str(dados.get("token", "")).strip()
    device = DeviceToken.query.filter_by(token=token, usuario_id=current_user.id).first()
    if not device:
        return resposta_erro(ERRO_NAO_ENCONTRADO, "Dispositivo não encontrado.", 404)
    device.ativo = False
    db.session.commit()
    return resposta_ok(None, "Dispositivo removido.")


@api_v1_bp.route("/events", methods=["GET"])
def eventos_stream():
    auth = request.headers.get("Authorization", "")
    token = request.args.get("token") or (auth[7:].strip() if auth.startswith("Bearer ") else None)
    usuario = obter_usuario_do_token(token) if token else autenticar_requisicao()
    if not usuario or usuario.ativo is False:
        return resposta_erro("Autenticação necessária.", 401)

    @stream_with_context
    def stream():
        q = realtime.assinar()
        try:
            yield "retry: 3000\n\n"
            while True:
                try:
                    yield q.get(timeout=15)
                except queue.Empty:
                    yield ": heartbeat\n\n"
        finally:
            realtime.desassinar(q)

    return Response(
        stream(),
        mimetype="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
            "Connection": "keep-alive",
        },
    )
