from pathlib import Path

import pandas as pd


CSV_FILES = {
    "orders": "olist_orders_dataset.csv",
    "customers": "olist_customers_dataset.csv",
    "products": "olist_products_dataset.csv",
    "order_items": "olist_order_items_dataset.csv",
    "payments": "olist_order_payments_dataset.csv",
    "sellers": "olist_sellers_dataset.csv",
    "reviews": "olist_order_reviews_dataset.csv",
    "category_translations": "product_category_name_translation.csv",
}


def extract_csvs(data_dir):
    data_dir = Path(data_dir)
    missing_files = []
    for filename in CSV_FILES.values():
        if not (data_dir / filename).is_file():
            missing_files.append(filename)
    if missing_files:
        filenames = ", ".join(missing_files)
        raise FileNotFoundError(f"CSV(s) ausentes em {data_dir}: {filenames}")

    tables = {}
    for table_name, filename in CSV_FILES.items():
        # Texto preserva os zeros à esquerda dos CEPs e o valor original em centavos.
        frame = pd.read_csv(
            data_dir / filename,
            dtype=str,
            keep_default_na=False,
            na_values=[""],
            encoding="utf-8-sig",
        )
        if frame.empty:
            raise ValueError(f"CSV sem registros: {filename}")
        tables[table_name] = frame
    return tables
