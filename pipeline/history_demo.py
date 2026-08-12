from pipeline.db import connect
from pipeline.load_analytics import load_analytics
from pipeline.load_raw_vault import load_raw_vault
from pipeline.load_staging import load_staging


def main() -> None:
    with connect() as connection:
        current_city = connection.execute("""
            SELECT city FROM source.customer WHERE customer_id='C0000001'
        """).fetchone()[0]
        new_city, new_postal = (
            ("Tampere", "33100") if current_city == "Helsinki" else ("Helsinki", "00100")
        )
        before = connection.execute("""
            SELECT count(*) FROM raw_vault.sat_customer s
            JOIN raw_vault.hub_customer h USING (customer_hk)
            WHERE h.customer_bk='C0000001'
        """).fetchone()[0]
        connection.execute(
            """UPDATE source.customer SET city=%s, postal_code=%s,
                 updated_at=clock_timestamp() WHERE customer_id='C0000001'""",
            (new_city, new_postal),
        )
        load_staging(connection)
        load_raw_vault(connection)
        load_analytics(connection)
        rows = connection.execute("""
            SELECT s.city, s.load_dts FROM raw_vault.sat_customer s
            JOIN raw_vault.hub_customer h USING (customer_hk)
            WHERE h.customer_bk='C0000001' ORDER BY s.load_dts
        """).fetchall()
    print(f"Satellite versions before={before}, after={len(rows)}")
    for city, loaded_at in rows:
        print(f"{loaded_at.isoformat()} | {city}")


if __name__ == "__main__":
    main()
