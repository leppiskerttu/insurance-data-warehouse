import csv
from pathlib import Path

import psycopg
from psycopg import sql

from pipeline.db import execute_sql_file, sql_path

FILES = {
    "customer": (
        "customers.csv",
        (
            "customer_id",
            "first_name",
            "last_name",
            "birth_date",
            "city",
            "postal_code",
            "email",
            "customer_since",
            "updated_at",
        ),
    ),
    "policy": (
        "policies.csv",
        (
            "policy_id",
            "customer_id",
            "policy_type",
            "start_date",
            "end_date",
            "premium_amount",
            "status",
            "updated_at",
        ),
    ),
    "claim": (
        "claims.csv",
        (
            "claim_id",
            "policy_id",
            "claim_date",
            "claim_type",
            "claim_amount",
            "status",
            "description",
            "updated_at",
        ),
    ),
}


def load_source(connection: psycopg.Connection, data_dir: Path) -> None:
    execute_sql_file(connection, sql_path("source/001_source.sql"))
    connection.execute("TRUNCATE source.claim, source.policy, source.customer")
    for table, (filename, columns) in FILES.items():
        with (data_dir / filename).open(encoding="utf-8") as handle:
            rows = csv.reader(handle)
            next(rows)
            statement = sql.SQL("COPY source.{} ({}) FROM STDIN").format(
                sql.Identifier(table), sql.SQL(", ").join(map(sql.Identifier, columns))
            )
            with connection.cursor().copy(statement) as copy:
                for row in rows:
                    copy.write_row(row)


def load_staging(connection: psycopg.Connection) -> None:
    execute_sql_file(connection, sql_path("staging/010_staging.sql"))
