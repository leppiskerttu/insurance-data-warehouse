import csv
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path
import random

from pipeline.config import ROOT, settings

FIRST_NAMES = ("Aino", "Elias", "Emilia", "Leo", "Linnea", "Mikael", "Sofia", "Vilho")
LAST_NAMES = ("Korhonen", "Laine", "Manninen", "Niemi", "Ranta", "Salmi", "Virtanen")
CITIES = (
    ("Helsinki", "00100"),
    ("Tampere", "33100"),
    ("Turku", "20100"),
    ("Oulu", "90100"),
    ("Kuopio", "70100"),
    ("Vaasa", "65100"),
)
POLICY_TYPES = ("Vehicle", "Home", "Travel", "Accident")
CLAIM_STATUSES = ("Open", "Processing", "Approved", "Rejected", "Paid")


def _writer(path: Path, fields: tuple[str, ...]):
    handle = path.open("w", newline="", encoding="utf-8")
    writer = csv.DictWriter(handle, fieldnames=fields)
    writer.writeheader()
    return handle, writer


def generate(output_dir: Path | None = None) -> dict[str, Path]:
    """Create deterministic fictional snapshots; names/emails never represent real people."""
    output_dir = output_dir or ROOT / "data" / "generated"
    output_dir.mkdir(parents=True, exist_ok=True)
    rng = random.Random(settings.data_seed)
    base = datetime(2026, 8, 1, 12, 0, tzinfo=timezone.utc)
    paths = {name: output_dir / f"{name}.csv" for name in ("customers", "policies", "claims")}

    handle, writer = _writer(
        paths["customers"],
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
    )
    with handle:
        for customer_id in range(1, settings.customer_count + 1):
            first, last = rng.choice(FIRST_NAMES), rng.choice(LAST_NAMES)
            city, postal = rng.choice(CITIES)
            since = date(2010, 1, 1) + timedelta(days=rng.randrange(5_800))
            writer.writerow(
                {
                    "customer_id": f"C{customer_id:07d}",
                    "first_name": first,
                    "last_name": last,
                    "birth_date": date(1945, 1, 1) + timedelta(days=rng.randrange(21_000)),
                    "city": city,
                    "postal_code": postal,
                    "email": f"customer.{customer_id:07d}@example.invalid",
                    "customer_since": since,
                    "updated_at": base.isoformat(),
                }
            )

    policy_customer: list[int] = []
    policy_dates: list[tuple[date, date]] = []
    handle, writer = _writer(
        paths["policies"],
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
    )
    with handle:
        for policy_id in range(1, settings.policy_count + 1):
            customer_id = rng.randint(1, settings.customer_count)
            start = date(2018, 1, 1) + timedelta(days=rng.randrange(3_000))
            end = start + timedelta(days=rng.choice((365, 730, 1095)))
            policy_customer.append(customer_id)
            policy_dates.append((start, end))
            writer.writerow(
                {
                    "policy_id": f"P{policy_id:08d}",
                    "customer_id": f"C{customer_id:07d}",
                    "policy_type": rng.choice(POLICY_TYPES),
                    "start_date": start,
                    "end_date": end,
                    "premium_amount": Decimal(rng.randrange(8_000, 240_000)) / 100,
                    "status": "Active" if end >= date(2026, 8, 1) else "Expired",
                    "updated_at": base.isoformat(),
                }
            )

    handle, writer = _writer(
        paths["claims"],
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
    )
    with handle:
        for claim_id in range(1, settings.claim_count + 1):
            policy_id = rng.randint(1, settings.policy_count)
            start, end = policy_dates[policy_id - 1]
            claim_date = start + timedelta(days=rng.randrange(max(1, (end - start).days + 1)))
            status = rng.choices(CLAIM_STATUSES, weights=(4, 6, 30, 10, 50), k=1)[0]
            writer.writerow(
                {
                    "claim_id": f"CL{claim_id:09d}",
                    "policy_id": f"P{policy_id:08d}",
                    "claim_date": claim_date,
                    "claim_type": "Loss",
                    "claim_amount": Decimal(rng.randrange(5_000, 2_500_000)) / 100,
                    "status": status,
                    "description": f"Synthetic claim {claim_id}; no real-person data.",
                    "updated_at": (base + timedelta(days=rng.randrange(10))).isoformat(),
                }
            )
    return paths


if __name__ == "__main__":
    for name, path in generate().items():
        print(f"Generated {name}: {path}")
