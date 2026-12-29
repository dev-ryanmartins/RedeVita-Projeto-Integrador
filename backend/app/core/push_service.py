import json
import logging
import os

from app.database import db
from app.models.device_token import DeviceToken

_logger = logging.getLogger(__name__)
_app_firebase = None
_tentou_inicializar = False


def _obter_app_firebase():
    global _app_firebase, _tentou_inicializar
    if _tentou_inicializar:
        return _app_firebase
    _tentou_inicializar = True
    cred_json = os.getenv("FIREBASE_CREDENTIALS_JSON")
    cred_path = os.getenv("FIREBASE_CREDENTIALS_PATH")
    if not cred_json and not cred_path:
        return None
    try:
        import firebase_admin
        from firebase_admin import credentials

        if cred_json:
            credencial = credentials.Certificate(json.loads(cred_json))
        else:
            credencial = credentials.Certificate(cred_path)
        _app_firebase = firebase_admin.initialize_app(credencial)
    except Exception as exc:
        _logger.warning("FCM desabilitado: %s", exc)
    return _app_firebase


def fcm_disponivel():
    return _obter_app_firebase() is not None


def notificar_usuarios(titulo, corpo, dados=None, excluir_usuario_id=None, plataforma=None):
    app = _obter_app_firebase()
    if app is None:
        return 0
    try:
        from firebase_admin import messaging

        query = DeviceToken.query.filter_by(ativo=True)
        if excluir_usuario_id is not None:
            query = query.filter(DeviceToken.usuario_id != excluir_usuario_id)
        if plataforma:
            query = query.filter(DeviceToken.plataforma == plataforma)
        devices = query.all()
        if not devices:
            return 0
        tokens = [d.token for d in devices]
        mensagem = messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(title=titulo, body=corpo),
            data={k: str(v) for k, v in (dados or {}).items()},
        )
        resposta = messaging.send_each_for_multicast(mensagem)
        tokens_invalidos = set()
        for device, resp in zip(devices, resposta.responses):
            exc = getattr(resp, "exception", None)
            nome_exc = type(exc).__name__ if exc else ""
            if nome_exc in ("UnregisteredError", "InvalidArgumentError", "SenderIdMismatchError"):
                tokens_invalidos.add(device.token)
                device.ativo = False
        if tokens_invalidos:
            db.session.commit()
            _logger.info("FCM: %s tokens inválidos desativados", len(tokens_invalidos))
        _logger.info("FCM enviado: %s sucessos, %s falhas", resposta.success_count, resposta.failure_count)
        return resposta.success_count
    except Exception as exc:
        db.session.rollback()
        _logger.warning("Falha ao enviar push FCM: %s", exc)
        return 0
