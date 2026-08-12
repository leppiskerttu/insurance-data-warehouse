import csv
from types import SimpleNamespace

from pipeline.generate_data import generate


def test_generator_creates_valid_relationships(tmp_path, monkeypatch):
    monkeypatch.setattr(
        "pipeline.generate_data.settings",
        SimpleNamespace(customer_count=10, policy_count=25, claim_count=50, data_seed=42),
    )
    paths = generate(tmp_path)
    customers = {r["customer_id"] for r in csv.DictReader(paths["customers"].open())}
    policies = list(csv.DictReader(paths["policies"].open()))
    policy_ids = {r["policy_id"] for r in policies}
    claims = list(csv.DictReader(paths["claims"].open()))
    assert len(customers) == 10
    assert all(row["customer_id"] in customers for row in policies)
    assert all(row["policy_id"] in policy_ids for row in claims)
    assert all(float(row["claim_amount"]) >= 0 for row in claims)
