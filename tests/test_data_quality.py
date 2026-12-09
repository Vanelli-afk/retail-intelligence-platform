import csv
import os
from decimal import Decimal
from pathlib import Path

import pytest

from pipeline.database import PROJECT_DIR, open_engine
from pipeline.extract import CSV_FILES, extract_csvs
from pipeline.main import run_pipeline


DATA_DIR = Path(os.environ.get("OLIST_DATA_DIR", PROJECT_DIR / "data"))
PRIMARY_KEYS = {
    "dim_customers": "customer_id",
    "dim_products": "product_id",
    "dim_sellers": "seller_id",
    "dim_date": "calendar_date",
    "dim_order_status": "order_status",
    "fact_deliveries": "order_id",
    "fact_order_items": "order_id, order_item_id",
    "fact_payments": "order_id, payment_sequence",
    "fact_reviews": "order_id",
}
FACTS = ["fact_deliveries", "fact_order_items", "fact_payments", "fact_reviews"]


@pytest.fixture(scope="module")
def loaded_engine():
    # Os testes de integração recarregam o banco de desenvolvimento com os CSVs reais.
    engine = open_engine()
    try:
        run_pipeline(engine, DATA_DIR)
        yield engine
    finally:
        engine.dispose()


def read_count(engine, query):
    with engine.connect() as connection:
        return connection.exec_driver_sql(query).scalar_one()


def read_csv_rows(table):
    path = DATA_DIR / CSV_FILES[table]
    with path.open(encoding="utf-8-sig", newline="") as csv_file:
        yield from csv.DictReader(csv_file)


def test_missing_source_files(tmp_path):
    with pytest.raises(FileNotFoundError, match="olist_orders_dataset.csv"):
        extract_csvs(tmp_path)


def test_no_duplicate_primary_keys(loaded_engine):
    for table, keys in PRIMARY_KEYS.items():
        query = f"""
            SELECT COUNT(*) FROM (
                SELECT {keys} FROM warehouse.{table}
                GROUP BY {keys} HAVING COUNT(*) > 1
            ) AS duplicate_keys
        """
        assert read_count(loaded_engine, query) == 0, table


def test_required_fields(loaded_engine):
    columns_by_table = {
        "dim_customers": ["customer_id", "customer_unique_id", "region"],
        "dim_products": ["product_id", "category_name"],
        "dim_sellers": ["seller_id", "state"],
        "dim_date": ["calendar_date", "year_month"],
        "dim_order_status": ["order_status", "status_label"],
        "fact_deliveries": ["order_id", "customer_unique_id", "purchased_at", "delivery_class"],
        "fact_order_items": ["order_id", "order_item_id", "item_price", "freight_value"],
        "fact_payments": ["order_id", "payment_sequence", "payment_type", "payment_value"],
        "fact_reviews": ["order_id", "review_id", "review_score", "delivery_class"],
    }
    for table, columns in columns_by_table.items():
        checks = [f"({column} IS NULL OR TRIM({column}::text) = '')" for column in columns]
        condition = " OR ".join(checks)
        query = f"SELECT COUNT(*) FROM warehouse.{table} WHERE {condition}"
        assert read_count(loaded_engine, query) == 0, table


def test_no_negative_money(loaded_engine):
    assert read_count(loaded_engine, """
        SELECT COUNT(*) FROM warehouse.fact_order_items WHERE item_price < 0 OR freight_value < 0
    """) == 0
    assert read_count(loaded_engine, """
        SELECT COUNT(*) FROM warehouse.fact_payments WHERE payment_value < 0
    """) == 0


def test_fact_relationships(loaded_engine):
    common_links = [
        ("customer_id", "dim_customers", "customer_id"),
        ("purchase_date", "dim_date", "calendar_date"),
        ("order_status", "dim_order_status", "order_status"),
    ]
    for fact in FACTS:
        links = common_links.copy()
        if fact == "fact_order_items":
            links.extend([("product_id", "dim_products", "product_id"),
                          ("seller_id", "dim_sellers", "seller_id")])
        if fact != "fact_deliveries":
            links.append(("order_id", "fact_deliveries", "order_id"))
        for foreign_key, reference, key in links:
            query = f"""
                SELECT COUNT(*) FROM warehouse.{fact} AS fact
                LEFT JOIN warehouse.{reference} AS reference
                    ON reference.{key} = fact.{foreign_key}
                WHERE reference.{key} IS NULL
            """
            assert read_count(loaded_engine, query) == 0, (fact, foreign_key)


def test_date_and_delivery_rules(loaded_engine):
    assert read_count(loaded_engine, """
        SELECT COUNT(*) FROM warehouse.fact_deliveries
        WHERE delivered_at < purchased_at OR estimated_date < purchase_date
            OR purchase_date <> purchased_at::date OR delivery_days < 0
            OR delivery_days IS DISTINCT FROM CASE WHEN order_status = 'delivered'
                THEN delivered_at::date - purchase_date END
            OR delivery_class <> CASE
                WHEN order_status <> 'delivered' OR delivered_at IS NULL OR estimated_date IS NULL
                    THEN 'Sem classificação'
                WHEN delivered_at::date > estimated_date THEN 'Atrasado'
                ELSE 'No prazo'
            END
    """) == 0
    assert read_count(loaded_engine, """
        SELECT COUNT(*) FROM warehouse.fact_reviews
        WHERE answered_at::date < review_created_date OR review_score NOT BETWEEN 1 AND 5
    """) == 0


def test_source_row_coverage(loaded_engine):
    for table in CSV_FILES:
        expected_rows = sum(1 for row in read_csv_rows(table))
        assert read_count(loaded_engine, f"SELECT COUNT(*) FROM raw.{table}") == expected_rows
    pairs = {
        "orders": ("fact_deliveries", "order_id"),
        "order_items": ("fact_order_items", "*"),
        "payments": ("fact_payments", "*"),
        "reviews": ("fact_reviews", "DISTINCT order_id"),
    }
    for raw_table, (fact, field) in pairs.items():
        expected = read_count(loaded_engine, f"SELECT COUNT({field}) FROM raw.{raw_table}")
        actual = read_count(loaded_engine, f"SELECT COUNT(*) FROM warehouse.{fact}")
        assert actual == expected, fact


def test_financial_reconciliation(loaded_engine):
    # Decimal soma centavos sem erros de ponto flutuante. O CSV é o controle independente.
    delivered_ids = set()
    for row in read_csv_rows("orders"):
        if row["order_status"].strip().lower() == "delivered":
            delivered_ids.add(row["order_id"].strip())

    source_merchandise = Decimal("0")
    source_freight = Decimal("0")
    source_gmv = Decimal("0")
    for row in read_csv_rows("order_items"):
        price = Decimal(row["price"])
        source_merchandise += price
        source_freight += Decimal(row["freight_value"])
        if row["order_id"].strip() in delivered_ids:
            source_gmv += price
    source_payments = sum(Decimal(row["payment_value"]) for row in read_csv_rows("payments"))
    controls = [
        ("SELECT SUM(item_price) FROM warehouse.fact_order_items", source_merchandise),
        ("SELECT SUM(freight_value) FROM warehouse.fact_order_items", source_freight),
        ("SELECT SUM(item_price) FROM warehouse.fact_order_items WHERE order_status = 'delivered'", source_gmv),
        ("SELECT SUM(payment_value) FROM warehouse.fact_payments", source_payments),
    ]
    for query, expected in controls:
        assert read_count(loaded_engine, query) == expected, query


def warehouse_snapshot(engine):
    snapshot = {}
    with engine.connect() as connection:
        for table in PRIMARY_KEYS:
            query = f"""
                SELECT COUNT(*), SUM(HASHTEXTEXTENDED(rows::text, 0))
                FROM warehouse.{table} AS rows
            """
            snapshot[table] = tuple(connection.exec_driver_sql(query).one())
    return snapshot


def test_pipeline_is_idempotent(loaded_engine):
    before = warehouse_snapshot(loaded_engine)
    run_pipeline(loaded_engine, DATA_DIR)
    assert warehouse_snapshot(loaded_engine) == before
