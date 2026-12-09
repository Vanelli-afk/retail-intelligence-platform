from sqlalchemy import Text


def load_raw_tables(connection, tables):
    for table_name, frame in tables.items():
        # Mantém as colunas como texto. Os tipos analíticos são definidos em SQL.
        frame.to_sql(
            name=table_name,
            con=connection,
            schema="raw",
            if_exists="replace",
            index=False,
            dtype=Text(),
            chunksize=5000,
        )
        print(f"raw.{table_name}: {len(frame):,} linhas")
