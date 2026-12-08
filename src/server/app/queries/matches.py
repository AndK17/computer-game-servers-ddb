from psycopg import Connection
from app.core.errors import AppError
from app.core.pagination import Page
from . import common as q


def matches(conn: Connection, p: Page) -> dict:
    columns = ("id", "server_id", "status_id", "started_at", "finished_at")
    if not p.q:
        return q.listing(conn, "matches", p, columns=columns, status=True)
    escaped = p.q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return q.listing(
        conn,
        "matches",
        p.model_copy(update={"q": ""}),
        columns=columns,
        status=True,
        where="(id::text = %s OR server_id IN (SELECT id FROM servers WHERE name ILIKE %s OR host ILIKE %s))",
        args=(p.q, f"%{escaped}%", f"%{escaped}%"),
    )


def match(conn: Connection, match_id: str) -> dict:
    return q.get(conn, "matches", match_id)


def validate(conn: Connection, values: dict) -> None:
    q.get(conn, "servers", values["server_id"])
    q.active(conn, "match_statuses", values["status_id"])
    start, finish = values.get("started_at"), values.get("finished_at")
    if finish is not None and (start is None or finish < start):
        raise AppError(
            422,
            "invalid_dates",
            "Завершение требует начала и не может быть раньше него",
            {"finished_at": "Проверьте время начала и завершения"},
        )


def create(conn: Connection, values: dict) -> dict:
    validate(conn, values)
    return q.insert(conn, "matches", values)


def edit(conn: Connection, match_id: str, values: dict) -> dict:
    row = q.get(conn, "matches", match_id, lock=True)
    merged = row | values
    validate(conn, merged)
    return q.update(conn, "matches", match_id, values)


def delete(conn: Connection, match_id: str) -> dict:
    return q.delete(conn, "matches", match_id)


def participants(conn: Connection, match_id: str, p: Page) -> dict:
    match(conn, match_id)
    return q.listing(
        conn,
        "player_match_stats",
        p,
        columns=("id", "player_id", "result_id", "kills", "deaths", "assists", "score"),
        where="match_id = %s",
        args=(match_id,),
    )


def participant(
    conn: Connection, match_id: str, stat_id: str, *, lock: bool = False
) -> dict:
    row = q.get(conn, "player_match_stats", stat_id, lock=lock)
    if row["match_id"] != match_id:
        raise AppError(404, "not_found", "Участие в этом матче не найдено")
    return row


def add_participant(conn: Connection, match_id: str, values: dict) -> dict:
    q.moderation_lock(conn)
    match(conn, match_id)
    q.active(conn, "players", values["player_id"])
    q.active(conn, "player_match_results", values["result_id"])
    return q.insert(conn, "player_match_stats", values | {"match_id": match_id})


def edit_participant(
    conn: Connection, match_id: str, stat_id: str, values: dict
) -> dict:
    q.moderation_lock(conn)
    participant(conn, match_id, stat_id, lock=True)
    if "result_id" in values:
        q.active(conn, "player_match_results", values["result_id"])
    return q.update(conn, "player_match_stats", stat_id, values)


def delete_participant(conn: Connection, match_id: str, stat_id: str) -> dict:
    q.moderation_lock(conn)
    participant(conn, match_id, stat_id, lock=True)
    return q.delete(conn, "player_match_stats", stat_id)
