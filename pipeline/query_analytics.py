from pipeline.db import connect


def main() -> None:
    query = """
        SELECT p.policy_type, count(*) AS claims,
               round(avg(f.claim_amount), 2) AS average_amount,
               sum(f.claim_amount) AS total_amount
        FROM analytics.fact_claim f
        JOIN analytics.dim_policy p ON p.policy_key=f.policy_key
        GROUP BY p.policy_type ORDER BY total_amount DESC
    """
    with connect() as connection:
        rows = connection.execute(query).fetchall()
    print("policy_type | claims | average_amount | total_amount")
    for row in rows:
        print(" | ".join(map(str, row)))


if __name__ == "__main__":
    main()
