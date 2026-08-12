from pathlib import Path

import psycopg

from pipeline.config import ROOT, settings


def connect() -> psycopg.Connection:
    return psycopg.connect(settings.dsn)


def execute_sql_file(connection: psycopg.Connection, path: Path) -> None:
    connection.execute(path.read_text(encoding="utf-8"))


def sql_path(relative: str) -> Path:
    return ROOT / "sql" / relative
