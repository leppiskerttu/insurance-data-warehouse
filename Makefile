.PHONY: setup db-up db-down pipeline generate test lint quality analytics history-demo dashboard clean-data

PYTHON ?= python3

setup:
	$(PYTHON) -m venv .venv
	.venv/bin/pip install -r requirements.txt

db-up:
	docker compose up -d --wait

db-down:
	docker compose down

generate:
	$(PYTHON) -m pipeline.generate_data

pipeline:
	$(PYTHON) -m pipeline.run

quality:
	$(PYTHON) -m pipeline.quality

analytics:
	$(PYTHON) -m pipeline.query_analytics

history-demo:
	$(PYTHON) -m pipeline.history_demo

dashboard:
	$(PYTHON) -m pipeline.setup_metabase

test:
	pytest

lint:
	ruff check pipeline tests
	ruff format --check pipeline tests

clean-data:
	find data/generated -type f -name '*.csv' -delete
