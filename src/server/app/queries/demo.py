from datetime import datetime, timedelta, timezone

from psycopg import Connection

from app.core.errors import AppError
from . import common as q, matches


def simulate(conn: Connection, server_id: int, stats: list[dict[str, int]]) -> dict:
    q.moderation_lock(conn)
    server = q.get(conn, "servers", server_id, lock=True)
    if server["status_id"] != 1:
        raise AppError(409, "inactive_server", "Для имитации нужен активный сервер")
    for row in stats:
        q.active(conn, "players", row["player_id"])
        if conn.execute(
            "SELECT 1 FROM bans WHERE player_id = %s", (row["player_id"],)
        ).fetchone():
            raise AppError(
                409, "player_banned", "Один из участников заблокирован в регионе"
            )
    finished = datetime.now(timezone.utc)
    match = matches.create(
        conn,
        {
            "server_id": server_id,
            "status_id": 3,
            "started_at": finished - timedelta(minutes=15),
            "finished_at": finished,
        },
    )
    participants = [matches.add_participant(conn, match["id"], row) for row in stats]
    return {"match": match, "participants": participants}


def consolidate(conn: Connection, region_id: int) -> None:
    conn.execute("SELECT public.consolidate_region(%s)", (region_id,))


def refresh(conn: Connection) -> None:
    conn.execute("SELECT public.refresh_dictionaries()")
