import os
import subprocess
import sys
from pathlib import Path

from airflow.sdk import dag, task


OLIST_DIR = Path("/opt/olist")


def database_conninfo():
    from psycopg.conninfo import make_conninfo

    return make_conninfo(
        host="host.docker.internal",
        port=5434,
        dbname=os.environ["POSTGRES_DB"],
        user=os.environ["POSTGRES_USER"],
        password=os.environ["POSTGRES_PASSWORD"],
        connect_timeout=10,
    )


def execute_sql_files(*file_names):
    import psycopg

    with psycopg.connect(database_conninfo()) as connection:
        for file_name in file_names:
            print(f"Выполняю {file_name}", flush=True)
            script = (OLIST_DIR / "sql" / file_name).read_text(encoding="utf-8")
            with connection.cursor() as cursor:
                cursor.execute(script, prepare=False)


@dag(schedule=None, max_active_runs=1, tags=["olist", "etl"])
def olist_etl():
    @task
    def load_raw():
        environment = {**os.environ, "DATABASE_URL": database_conninfo()}
        subprocess.run(
            [sys.executable, str(OLIST_DIR / "scripts" / "load_data.py")],
            env=environment,
            check=True,
        )

    @task
    def build_staging():
        execute_sql_files("3_staging.sql")

    @task
    def check_staging():
        import psycopg

        with psycopg.connect(database_conninfo()) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT COUNT(*), COUNT(order_id), COUNT(DISTINCT order_id)
                    FROM staging.orders
                    """
                )
                total, non_null, distinct = cursor.fetchone()

        print(f"Заказы: всего {total}, с ID {non_null}, уникальных ID {distinct}")
        if total == 0 or not (total == non_null == distinct):
            raise ValueError("staging.orders пуста или содержит пустые либо повторяющиеся order_id")

    @task
    def build_dwh_and_marts():
        execute_sql_files("5_dwh.sql", "6_mart.sql")

    load_raw() >> build_staging() >> check_staging() >> build_dwh_and_marts()


olist_etl()
