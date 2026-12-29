from datetime import datetime

from app.database import db


class RequisicaoIdempotente(db.Model):
    __tablename__ = "requisicoes_idempotentes"

    chave = db.Column(db.String(80), primary_key=True)
    usuario_id = db.Column(db.Integer, db.ForeignKey("usuarios.id"), nullable=False)
    endpoint = db.Column(db.String(120), nullable=False)
    status_code = db.Column(db.Integer, nullable=False)
    resposta = db.Column(db.Text, nullable=True)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
