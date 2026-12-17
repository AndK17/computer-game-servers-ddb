from datetime import datetime, timezone
from typing import Literal

from psycopg import Connection, sql

from app.core.errors import AppError
from . import common as q

DictionaryName = Literal[
    "server_statuses",
    "worker_statuses",
    "match_statuses",
    "player_match_results",
    "report_statuses",
    "report_reasons",
]
LOOKUPS = {
    "server-statuses": "server_statuses",
    "worker-statuses": "worker_statuses",
    "match-statuses": "match_statuses",
    "player-match-results": "player_match_results",
    "report-reasons": "report_reasons",
}


def items(conn: Connection, name: str, *, active_only: bool = False) -> dict:
    rows = conn.execute(
        sql.SQL("SELECT *, deleted_at IS NULL AS active FROM {} {} ORDER BY id").format(
            sql.Identifier(name),
            sql.SQL("WHERE deleted_at IS NULL" if active_only else ""),
        )
    ).fetchall()
    return {"data": rows, "total": len(rows)}


def edit(conn: Connection, name: str, item_id: int, values: dict) -> dict:
    if "active" in values:
        values["deleted_at"] = (
            None if values.pop("active") else datetime.now(timezone.utc)
        )
    row = q.update(conn, name, item_id, values)
    return row | {"active": row["deleted_at"] is None}


def create_reason(conn: Connection, values: dict) -> dict:
    values["deleted_at"] = None if values.pop("active") else datetime.now(timezone.utc)
    row = q.insert(conn, "report_reasons", values)
    return row | {"active": row["deleted_at"] is None}


def lookup_name(name: str) -> str:
    if name not in LOOKUPS:
        raise AppError(404, "not_found", "Справочник не найден")
    return LOOKUPS[name]
