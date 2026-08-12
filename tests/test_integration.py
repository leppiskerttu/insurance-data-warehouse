import os

import psycopg
import pytest

from pipeline.config import settings


pytestmark = pytest.mark.skipif(
    os.getenv("RUN_INTEGRATION") != "1", reason="set RUN_INTEGRATION=1 with PostgreSQL running"
)


def test_warehouse_reconciles_and_has_no_orphans():
    with psycopg.connect(settings.dsn) as connection:
        counts = connection.execute("""
            SELECT (SELECT count(*) FROM staging.claim),
                   (SELECT count(*) FROM raw_vault.hub_claim),
                   (SELECT count(*) FROM analytics.fact_claim)
        """).fetchone()
        orphans = connection.execute("""
            SELECT count(*) FROM analytics.fact_claim f
            LEFT JOIN analytics.dim_policy p USING (policy_key)
            LEFT JOIN analytics.dim_customer c USING (customer_key)
            WHERE p.policy_key IS NULL OR c.customer_key IS NULL
        """).fetchone()[0]
    assert counts[0] == counts[1] == counts[2]
    assert orphans == 0


def test_satellite_hashdiff_prevents_duplicate_versions():
    with psycopg.connect(settings.dsn) as connection:
        duplicates = connection.execute("""
            SELECT count(*) FROM (
              SELECT customer_hk, hashdiff,
                     lag(hashdiff) OVER (PARTITION BY customer_hk ORDER BY load_dts) AS prior
              FROM raw_vault.sat_customer
            ) d
            WHERE hashdiff = prior
        """).fetchone()[0]
    assert duplicates == 0
