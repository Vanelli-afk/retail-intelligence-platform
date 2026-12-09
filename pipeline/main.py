import argparse
from pathlib import Path

from pipeline.database import PROJECT_DIR, open_engine
from pipeline.extract import extract_csvs
from pipeline.load import load_raw_tables


SQL_DIR = PROJECT_DIR / "sql"


def run_sql_file(connection, filename):
    script = (SQL_DIR / filename).read_text(encoding="utf-8")
    connection.exec_driver_sql(script, execution_options={"no_parameters": True})
    print(f"SQL executado: {filename}")


def run_pipeline(engine, data_dir):
    tables = extract_csvs(data_dir)

    # Um erro reverte toda a fotografia, inclusive a substituição das tabelas raw.
    with engine.begin() as connection:
        # Execuções simultâneas neste banco aguardam a conclusão da carga atual.
        connection.exec_driver_sql("SELECT pg_advisory_xact_lock(50217)")
        run_sql_file(connection, "01_create_schemas.sql")
        load_raw_tables(connection, tables)
        run_sql_file(connection, "02_staging.sql")
        run_sql_file(connection, "03_dimensions.sql")
        run_sql_file(connection, "04_facts.sql")
    print("Pipeline concluído. Os três schemas foram atualizados.")


def show_analysis(engine):
    script = (SQL_DIR / "05_analysis.sql").read_text(encoding="utf-8")
    # Cada consulta do arquivo é delimitada por um título em comentário SQL.
    with engine.connect() as connection:
        for section in script.split("-- análise: ")[1:]:
            title, query = section.split("\n", 1)
            result = connection.exec_driver_sql(query.strip())
            print(f"\n{title}\n" + " | ".join(result.keys()))
            for row in result:
                values = ["—" if value is None else str(value) for value in row]
                print(" | ".join(values))


def main():
    parser = argparse.ArgumentParser(description="Pipeline ELT da Retail Intelligence Platform")
    parser.add_argument("--data-dir", type=Path, default=PROJECT_DIR / "data")
    parser.add_argument("--analysis", action="store_true", help="Consulta um warehouse já carregado")
    args = parser.parse_args()

    engine = open_engine()
    try:
        if args.analysis:
            show_analysis(engine)
        else:
            run_pipeline(engine, args.data_dir)
    finally:
        engine.dispose()


if __name__ == "__main__":
    main()
