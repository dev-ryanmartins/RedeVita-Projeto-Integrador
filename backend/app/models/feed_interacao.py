from datetime import datetime

from app.database import db


class FeedInteracao(db.Model):
    __tablename__ = "feed_interacoes"

    id = db.Column(db.Integer, primary_key=True)
    campanha_id = db.Column(db.Integer, db.ForeignKey("campanhas.id"), nullable=False, index=True)
    usuario_id = db.Column(db.Integer, db.ForeignKey("usuarios.id"), nullable=False)
    tipo = db.Column(db.String(20), nullable=False)
    reacao = db.Column(db.String(30), nullable=True)
    texto = db.Column(db.Text, nullable=True)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
