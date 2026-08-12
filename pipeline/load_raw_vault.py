import psycopg

from pipeline.db import execute_sql_file, sql_path


def load_raw_vault(connection: psycopg.Connection) -> None:
    execute_sql_file(connection, sql_path("raw_vault/020_ddl.sql"))
    execute_sql_file(connection, sql_path("raw_vault/021_load.sql"))
