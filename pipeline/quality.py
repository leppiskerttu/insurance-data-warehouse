from pathlib import Path

import psycopg

from pipeline.db import connect, sql_path


class DataQualityError(RuntimeError):
    pass


def run_checks(connection: psycopg.Connection, path: Path) -> list[tuple[str, int]]:
    results = [
        (name, int(failures))
        for name, failures in connection.execute(path.read_text(encoding="utf-8")).fetchall()
    ]
    failed = [(name, count) for name, count in results if count]
    if failed:
        detail = ", ".join(f"{name}={count}" for name, count in failed)
        raise DataQualityError(f"Critical data-quality checks failed: {detail}")
    return results


def main() -> None:
    with connect() as connection:
        results = run_checks(connection, sql_path("quality/post_load.sql"))
    print(f"Data quality passed ({len(results)} checks).")


if __name__ == "__main__":
    main()
