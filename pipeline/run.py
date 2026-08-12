from time import perf_counter

from pipeline.config import ROOT
from pipeline.db import connect, sql_path
from pipeline.generate_data import generate
from pipeline.load_analytics import load_analytics
from pipeline.load_raw_vault import load_raw_vault
from pipeline.load_staging import load_source, load_staging
from pipeline.quality import run_checks


def run() -> None:
    started = perf_counter()
    paths = generate()
    print(f"1/5 Generated snapshots in {paths['customers'].parent}")
    with connect() as connection:
        load_source(connection, ROOT / "data" / "generated")
        load_staging(connection)
        print("2/5 Loaded and standardized source snapshots")
        checks = run_checks(connection, sql_path("quality/pre_vault.sql"))
        print(f"3/5 Passed {len(checks)} pre-load quality gates")
        load_raw_vault(connection)
        print("4/5 Loaded append-only Raw Vault")
        load_analytics(connection)
        checks = run_checks(connection, sql_path("quality/post_load.sql"))
        print(f"5/5 Built star schema and passed {len(checks)} reconciliation checks")
    print(f"Pipeline complete in {perf_counter() - started:.1f}s")


if __name__ == "__main__":
    run()
