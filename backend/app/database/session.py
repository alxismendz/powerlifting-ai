"""Conexión a la base de datos (SQLAlchemy 2).

SQLite en local; para migrar a PostgreSQL basta con cambiar ``DATABASE_URL``
(p. ej. ``postgresql+psycopg://usuario:clave@host/powerlifting``) e instalar
el controlador. En producción se recomienda gestionar el esquema con Alembic.
"""
from __future__ import annotations

from pathlib import Path

from sqlalchemy import create_engine
from sqlalchemy.engine import Engine
from sqlalchemy.orm import DeclarativeBase, sessionmaker


class Base(DeclarativeBase):
    pass


_engine: Engine | None = None
SessionLocal = sessionmaker(autoflush=False, expire_on_commit=False)


def init_engine(database_url: str) -> Engine:
    global _engine
    connect_args = {}
    if database_url.startswith("sqlite"):
        connect_args["check_same_thread"] = False
        path = database_url.split("sqlite:///", 1)[-1]
        if path and path != ":memory:":
            Path(path).parent.mkdir(parents=True, exist_ok=True)
    _engine = create_engine(database_url, connect_args=connect_args, pool_pre_ping=True)
    SessionLocal.configure(bind=_engine)
    from app.database import models  # noqa: F401  (registra las tablas)

    Base.metadata.create_all(_engine)
    return _engine


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
