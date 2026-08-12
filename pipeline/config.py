from dataclasses import dataclass
from pathlib import Path
import os

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / ".env")


@dataclass(frozen=True)
class Settings:
    host: str = os.getenv("POSTGRES_HOST", "localhost")
    port: int = int(os.getenv("POSTGRES_PORT", "5432"))
    dbname: str = os.getenv("POSTGRES_DB", "insurance_dw")
    user: str = os.getenv("POSTGRES_USER", "insurance")
    password: str = os.getenv("POSTGRES_PASSWORD", "insurance_local_only")
    data_seed: int = int(os.getenv("DATA_SEED", "20260812"))
    customer_count: int = int(os.getenv("CUSTOMER_COUNT", "20000"))
    policy_count: int = int(os.getenv("POLICY_COUNT", "50000"))
    claim_count: int = int(os.getenv("CLAIM_COUNT", "150000"))

    @property
    def dsn(self) -> str:
        return (
            f"host={self.host} port={self.port} dbname={self.dbname} "
            f"user={self.user} password={self.password}"
        )


settings = Settings()
