"""Idempotently provision the local Metabase portfolio dashboard via its REST API."""

import json
import os
from time import monotonic, sleep
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from dotenv import load_dotenv

from pipeline.config import ROOT

load_dotenv(ROOT / ".env")

BASE_URL = os.getenv("METABASE_URL", f"http://localhost:{os.getenv('METABASE_PORT', '3000')}")
ADMIN_EMAIL = os.getenv("METABASE_ADMIN_EMAIL", "admin@example.invalid")
ADMIN_PASSWORD = os.getenv("METABASE_ADMIN_PASSWORD", "local_dashboard_only_123")


class MetabaseError(RuntimeError):
    pass


def request(path: str, method: str = "GET", body: dict | None = None, session: str | None = None):
    headers = {"Content-Type": "application/json"}
    if session:
        headers["X-Metabase-Session"] = session
    payload = json.dumps(body).encode() if body is not None else None
    try:
        with urlopen(
            Request(BASE_URL + path, data=payload, headers=headers, method=method)
        ) as response:
            content = response.read()
            return json.loads(content) if content else None
    except HTTPError as error:
        detail = error.read().decode(errors="replace")
        raise MetabaseError(f"Metabase {method} {path} failed ({error.code}): {detail}") from error


def wait_until_healthy(timeout_seconds: int = 180) -> None:
    deadline = monotonic() + timeout_seconds
    while monotonic() < deadline:
        try:
            if request("/api/health").get("status") == "ok":
                return
        except (URLError, MetabaseError):
            pass
        sleep(2)
    raise MetabaseError(f"Metabase did not become healthy at {BASE_URL}")


def initialize_instance() -> None:
    properties = request("/api/session/properties")
    token = properties.get("setup-token")
    if token and not properties.get("has-user-setup"):
        request(
            "/api/setup",
            "POST",
            {
                "token": token,
                "user": {
                    "email": ADMIN_EMAIL,
                    "password": ADMIN_PASSWORD,
                    "first_name": "Portfolio",
                    "last_name": "Admin",
                },
                "prefs": {"site_name": "Insurance Analytics", "site_locale": "en"},
            },
        )


def login() -> str:
    response = request(
        "/api/session", "POST", {"username": ADMIN_EMAIL, "password": ADMIN_PASSWORD}
    )
    return response["id"]


def find_named(items, name: str, model: str | None = None):
    for item in items:
        if item.get("name") == name and (model is None or item.get("model") == model):
            return item
    return None


def ensure_database(session: str) -> int:
    databases = request("/api/database", session=session)["data"]
    existing = find_named(databases, "Insurance Analytics")
    if existing:
        return existing["id"]
    created = request(
        "/api/database",
        "POST",
        {
            "name": "Insurance Analytics",
            "engine": "postgres",
            "details": {
                "host": "postgres",
                "port": 5432,
                "dbname": os.getenv("POSTGRES_DB", "insurance_dw"),
                "user": os.getenv("POSTGRES_USER", "insurance"),
                "password": os.getenv("POSTGRES_PASSWORD", "insurance_local_only"),
                "ssl": False,
                "schema-filters-type": "inclusion",
                "schema-filters-patterns": "analytics",
            },
            "is_full_sync": True,
            "is_on_demand": False,
            "connection_source": "admin",
        },
        session,
    )
    return created["id"]


def ensure_collection(session: str) -> int:
    response = request("/api/collection", session=session)
    collections = response.get("data", response) if isinstance(response, dict) else response
    existing = find_named(collections, "Insurance Portfolio")
    if existing:
        return existing["id"]
    return request(
        "/api/collection",
        "POST",
        {
            "name": "Insurance Portfolio",
            "description": "Curated BI assets backed by the analytics star schema.",
        },
        session,
    )["id"]


def collection_items(session: str, collection_id: int) -> list[dict]:
    return request(f"/api/collection/{collection_id}/items?limit=100", session=session)["data"]


def ensure_dashboard(session: str, collection_id: int) -> int:
    existing = find_named(
        collection_items(session, collection_id), "Insurance Claims Overview", "dashboard"
    )
    if existing:
        return existing["id"]
    return request(
        "/api/dashboard",
        "POST",
        {
            "name": "Insurance Claims Overview",
            "description": (
                "Executive overview of synthetic claims loaded through the Data Vault warehouse."
            ),
            "collection_id": collection_id,
        },
        session,
    )["id"]


CARDS = (
    {
        "name": "Total Claim Amount",
        "description": "Total value of all synthetic claims.",
        "display": "scalar",
        "query": "SELECT sum(claim_amount) AS total_claim_amount FROM analytics.fact_claim",
        "visualization_settings": {"scalar.field": "TOTAL_CLAIM_AMOUNT"},
        "layout": (0, 0, 8, 4),
    },
    {
        "name": "Claim Count",
        "description": "Number of claims at the fact table grain.",
        "display": "scalar",
        "query": "SELECT count(*) AS claim_count FROM analytics.fact_claim",
        "visualization_settings": {"scalar.field": "CLAIM_COUNT"},
        "layout": (0, 8, 8, 4),
    },
    {
        "name": "Average Processing Days",
        "description": "Average synthetic claim-processing duration.",
        "display": "scalar",
        "query": (
            "SELECT round(avg(processing_days), 1) AS average_processing_days "
            "FROM analytics.fact_claim"
        ),
        "visualization_settings": {"scalar.field": "AVERAGE_PROCESSING_DAYS"},
        "layout": (0, 16, 8, 4),
    },
    {
        "name": "Claim Amount by Month",
        "description": "Monthly claim amount trend from the date dimension.",
        "display": "line",
        "query": (
            "SELECT month_start, total_claim_amount "
            "FROM analytics.vw_claim_monthly ORDER BY month_start"
        ),
        "visualization_settings": {
            "graph.dimensions": ["month_start"],
            "graph.metrics": ["total_claim_amount"],
        },
        "layout": (4, 0, 24, 8),
    },
    {
        "name": "Claims by Policy Type",
        "description": "Claim totals grouped by insurance product.",
        "display": "bar",
        "query": (
            "SELECT policy_type, claim_count, total_claim_amount "
            "FROM analytics.vw_policy_type_summary ORDER BY total_claim_amount DESC"
        ),
        "visualization_settings": {
            "graph.dimensions": ["policy_type"],
            "graph.metrics": ["total_claim_amount"],
        },
        "layout": (12, 0, 12, 8),
    },
    {
        "name": "Claim Outcomes",
        "description": "Approved/Paid, rejected, and pending claim volumes.",
        "display": "pie",
        "query": (
            "SELECT outcome, claim_count FROM analytics.vw_claim_outcomes ORDER BY claim_count DESC"
        ),
        "visualization_settings": {},
        "layout": (12, 12, 12, 8),
    },
    {
        "name": "Claim Amount by City",
        "description": "Geographic distribution of claim amounts.",
        "display": "bar",
        "query": (
            "SELECT city, claim_count, total_claim_amount "
            "FROM analytics.vw_city_claim_summary ORDER BY total_claim_amount DESC"
        ),
        "visualization_settings": {
            "graph.dimensions": ["city"],
            "graph.metrics": ["total_claim_amount"],
        },
        "layout": (20, 0, 12, 8),
    },
    {
        "name": "Highest-Value Customers",
        "description": "Top 25 synthetic customers by cumulative claim amount.",
        "display": "table",
        "query": "SELECT * FROM analytics.vw_high_value_customers",
        "visualization_settings": {},
        "layout": (20, 12, 12, 8),
    },
)


def ensure_cards(session: str, collection_id: int, database_id: int) -> list[dict]:
    items = collection_items(session, collection_id)
    cards = []
    for definition in CARDS:
        existing = find_named(items, definition["name"], "card")
        if existing:
            cards.append({**definition, "id": existing["id"]})
            continue
        created = request(
            "/api/card",
            "POST",
            {
                "name": definition["name"],
                "description": definition["description"],
                "collection_id": collection_id,
                "display": definition["display"],
                "visualization_settings": definition["visualization_settings"],
                "dataset_query": {
                    "database": database_id,
                    "type": "native",
                    "native": {"query": definition["query"], "template-tags": {}},
                },
            },
            session,
        )
        cards.append({**definition, "id": created["id"]})
    return cards


def arrange_dashboard(session: str, dashboard_id: int, cards: list[dict]) -> None:
    dashboard = request(f"/api/dashboard/{dashboard_id}", session=session)
    existing = {item["card_id"]: item for item in dashboard["dashcards"]}
    dashcards = []
    for index, card in enumerate(cards):
        row, col, size_x, size_y = card["layout"]
        prior = existing.get(card["id"])
        dashcards.append(
            {
                "id": prior["id"] if prior else -(index + 1),
                "card_id": card["id"],
                "row": row,
                "col": col,
                "size_x": size_x,
                "size_y": size_y,
                "parameter_mappings": [],
                "visualization_settings": {},
            }
        )
    request(f"/api/dashboard/{dashboard_id}", "PUT", {"dashcards": dashcards}, session)


def main() -> None:
    wait_until_healthy()
    initialize_instance()
    session = login()
    database_id = ensure_database(session)
    collection_id = ensure_collection(session)
    dashboard_id = ensure_dashboard(session, collection_id)
    cards = ensure_cards(session, collection_id, database_id)
    arrange_dashboard(session, dashboard_id, cards)
    print(f"Metabase dashboard ready: {BASE_URL}/dashboard/{dashboard_id}")
    print(f"Local login: {ADMIN_EMAIL} (password is read from METABASE_ADMIN_PASSWORD)")


if __name__ == "__main__":
    main()
