import json
import queue
import threading

_lock = threading.Lock()
_subscribers = set()


def emitir_evento(evento, dados=None):
    payload = "event: {}\ndata: {}\n\n".format(
        evento, json.dumps(dados or {}, default=str, ensure_ascii=False)
    )
    with _lock:
        subs = list(_subscribers)
    for q in subs:
        try:
            q.put_nowait(payload)
        except queue.Full:
            pass


def assinar():
    q = queue.Queue(maxsize=200)
    with _lock:
        _subscribers.add(q)
    return q


def desassinar(q):
    with _lock:
        _subscribers.discard(q)


_MODELOS_EVENTOS = []
_ouvintes_registrados = False


def _configurar_modelos():
    from app.models.doacao import Doacao
    from app.models.doacao_etapa import DoacaoEtapa
    from app.models.farmacia import Farmacia
    from app.models.instituicao import Instituicao
    from app.models.log_atividade import LogAtividade
    from app.models.medicamento import Medicamento
    from app.models.medico import Medico
    from app.models.oferta_medicamento import OfertaMedicamento
    from app.models.paciente import Paciente
    from app.models.receita import Receita
    from app.models.reserva_oferta import ReservaOferta
    from app.models.agendamento_entrega import AgendamentoEntrega
    from app.models.necessidade_institucional import NecessidadeInstitucional
    from app.models.campanha import Campanha

    _MODELOS_EVENTOS.extend(
        [
            (Medicamento, "medicamento_atualizado"),
            (Doacao, "doacao_atualizada"),
            (DoacaoEtapa, "doacao_atualizada"),
            (Paciente, "cadastro_atualizado"),
            (Medico, "cadastro_atualizado"),
            (Farmacia, "cadastro_atualizado"),
            (Instituicao, "cadastro_atualizado"),
            (Receita, "receita_atualizada"),
            (ReservaOferta, "reserva_atualizada"),
            (OfertaMedicamento, "oferta_atualizada"),
            (AgendamentoEntrega, "entrega_atualizada"),
            (NecessidadeInstitucional, "necessidade_atualizada"),
            (Campanha, "feed_atualizado"),
            (LogAtividade, "novo_evento"),
        ]
    )


def _criar_handler(nome_evento):
    def handler(mapper, connection, target):
        emitir_evento(
            nome_evento,
            {
                "entidade": mapper.class_.__name__,
                "id": getattr(target, "id", None),
            },
        )

    return handler


def registrar_ouvintes():
    global _ouvintes_registrados
    if _ouvintes_registrados:
        return
    _configurar_modelos()
    from sqlalchemy import event

    for model, nome_evento in _MODELOS_EVENTOS:
        for operacao in ("after_insert", "after_update", "after_delete"):
            event.listen(model, operacao, _criar_handler(nome_evento))
    _ouvintes_registrados = True
