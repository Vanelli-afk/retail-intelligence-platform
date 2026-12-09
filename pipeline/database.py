import os
from pathlib import Path

from sqlalchemy import URL, create_engine


PROJECT_DIR = Path(__file__).resolve().parents[1]


def open_engine():
    """Lê o .env local. Variáveis do terminal têm prioridade."""
    settings = {}
    env_file = PROJECT_DIR / ".env"
    if env_file.is_file():
        for line in env_file.read_text(encoding="utf-8-sig").splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                key, value = line.split("=", 1)
                settings[key.strip()] = value.strip().strip("'").strip('"')

    settings.update(os.environ)
    url = URL.create(
        "postgresql+psycopg",
        username=settings.get("POSTGRES_USER", "retail"),
        password=settings.get("POSTGRES_PASSWORD"),
        host=settings.get("POSTGRES_HOST", "127.0.0.1"),
        port=int(settings.get("POSTGRES_PORT", "5432")),
        database=settings.get("POSTGRES_DB", "retail"),
    )
    return create_engine(url)
