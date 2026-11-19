"""Интеграционный тест: нужна psycopg 3 и право CREATE DATABASE.

TEST_POSTGRES_DSN='postgresql://game_platform:dev_password@localhost:5433/postgres' \
    uv run --with 'psycopg[binary]' python tests/test_trigger_concurrency.py

Создаёт и удаляет отдельную временную БД, рабочие таблицы не трогает.
"""
import os
import re
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import psycopg
from psycopg import sql
from psycopg.conninfo import make_conninfo

ROOT = Path(__file__).resolve().parents[1]
DSN = os.environ.get(
    "TEST_POSTGRES_DSN",
    "postgresql://game_platform:dev_password@localhost:5433/postgres",
)
DATABASE = "trigger_test_" + uuid.uuid4().hex
VARIABLES = {
    "region_id": 1,
    "server_id_start": 10000001,
    "server_id_end": 19999999,
    "big_id_start": 1000000000000001,
    "big_id_end": 1999999999999999,
}
BASE = VARIABLES["big_id_start"]


def init_schema(conn):
    for directory in ("common", "seeds", "regional"):
        for path in sorted((ROOT / "sql" / directory).glob("*.sql")):
            text = re.sub(
                r":(region_id|server_id_start|server_id_end|big_id_start|big_id_end)\b",
                lambda match: str(VARIABLES[match[1]]),
                path.read_text(),
            )
            conn.execute(text)
    conn.execute("""
        INSERT INTO players (id, nickname, email) VALUES
            (1, 'a', 'a@test.invalid'), (2, 'b', 'b@test.invalid'), (3, 'c', 'c@test.invalid');
        INSERT INTO workers (id, status_id, host, port, model_name, model_version)
            VALUES (10000001, 1, 'test', 8080, 'test', '1');
        INSERT INTO servers (id, status_id, name, host, port)
            VALUES (10000001, 1, 'test', 'test', 27015);
        INSERT INTO matches (id, status_id, server_id)
            VALUES (1000000000000001, 1, 10000001);
        INSERT INTO player_match_stats
            (id, match_id, player_id, result_id, kills, deaths, assists, score)
            VALUES (1000000000000001, 1000000000000001, 1, 1, 0, 0, 0, 0),
                   (1000000000000002, 1000000000000001, 2, 1, 0, 0, 0, 0),
                   (1000000000000003, 1000000000000001, 3, 1, 0, 0, 0, 0);
    """)
    conn.commit()


def insert_report(conn, report_id, reporter, accused):
    conn.execute(
        """INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
           VALUES (%s, %s, %s, %s, 1, 'concurrent test')""",
        (report_id, BASE, reporter, accused),
    )


def wait_for_advisory_wait(observer, pid):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        row = observer.execute(
            "SELECT wait_event FROM pg_stat_activity WHERE pid = %s", (pid,)
        ).fetchone()
        if row and row[0] == "advisory":
            return
        time.sleep(0.02)
    raise AssertionError("Вторая транзакция не ожидала advisory lock")


def check_interleaving(dsn, decision_first):
    # 1-й сценарий: BANNED перед новой жалобой на игрока 2.
    # 2-й сценарий: новая жалоба перед BANNED на игрока 3.
    accused = 2 if decision_first else 3
    existing = BASE if decision_first else BASE + 2
    incoming = existing + 1
    incoming_reporter = 3 if decision_first else 2
    with psycopg.connect(dsn) as setup:
        insert_report(setup, existing, 1, accused)
        setup.execute("UPDATE reports SET status_id = 2 WHERE id = %s", (existing,))

    with psycopg.connect(dsn) as first, psycopg.connect(dsn) as second, \
            psycopg.connect(dsn, autocommit=True) as observer:
        first.execute("SET LOCAL statement_timeout = '15s'")
        second.execute("SET LOCAL statement_timeout = '15s'")
        if decision_first:
            first.execute("UPDATE reports SET status_id = 4 WHERE id = %s", (existing,))
        else:
            insert_report(first, incoming, incoming_reporter, accused)

        def competing_write():
            if decision_first:
                insert_report(second, incoming, incoming_reporter, accused)
            else:
                second.execute("UPDATE reports SET status_id = 4 WHERE id = %s", (existing,))
            second.commit()

        with ThreadPoolExecutor(max_workers=1) as pool:
            future = pool.submit(competing_write)
            try:
                wait_for_advisory_wait(observer, second.info.backend_pid)
            finally:
                # Освободить ожидание и при ошибке проверки.
                first.commit()
            future.result(timeout=20)

        rows = observer.execute(
            "SELECT id, status_id FROM reports WHERE reported_player_id = %s ORDER BY id",
            (accused,),
        ).fetchall()
        assert rows == [(existing, 4), (incoming, 5)], rows
    print("PASS", "decision -> report" if decision_first else "report -> decision")


def main():
    with psycopg.connect(DSN, autocommit=True) as admin:
        admin.execute(sql.SQL("CREATE DATABASE {} TEMPLATE template0").format(sql.Identifier(DATABASE)))
        try:
            dsn = make_conninfo(DSN, dbname=DATABASE)
            with psycopg.connect(dsn) as conn:
                init_schema(conn)
            check_interleaving(dsn, decision_first=True)
            check_interleaving(dsn, decision_first=False)
        finally:
            admin.execute(sql.SQL("DROP DATABASE {} WITH (FORCE)").format(sql.Identifier(DATABASE)))


if __name__ == "__main__":
    main()
