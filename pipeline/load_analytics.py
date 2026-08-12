import psycopg

from pipeline.db import execute_sql_file, sql_path


def load_analytics(connection: psycopg.Connection) -> None:
    execute_sql_file(connection, sql_path("analytics/030_model.sql"))
