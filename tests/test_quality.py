import pytest

from pipeline.quality import DataQualityError, run_checks


class FakeResult:
    def __init__(self, rows):
        self.rows = rows

    def fetchall(self):
        return self.rows


class FakeConnection:
    def __init__(self, rows):
        self.rows = rows

    def execute(self, _sql):
        return FakeResult(self.rows)


def test_quality_gate_passes(tmp_path):
    path = tmp_path / "check.sql"
    path.write_text("SELECT 1")
    assert run_checks(FakeConnection([("valid", 0)]), path) == [("valid", 0)]


def test_quality_gate_fails_pipeline(tmp_path):
    path = tmp_path / "check.sql"
    path.write_text("SELECT 1")
    with pytest.raises(DataQualityError, match="orphan_claim_policy=2"):
        run_checks(FakeConnection([("orphan_claim_policy", 2)]), path)
