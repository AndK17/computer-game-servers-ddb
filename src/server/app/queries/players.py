from psycopg import Connection

from app.core.errors import AppError
from app.core.pagination import Page
from . import common as q


def players(
    conn: Connection, p: Page, *, public: bool = False, ids: bool = False
) -> dict:
    return q.listing(
        conn,
        "players",
        p,
        columns=(
            ("id", "nickname", "email", "created_at")
            if not public
            else ("id", "nickname")
        ),
        search=("nickname",) if public else ("nickname", "email"),
        where="deleted_at IS NULL",
        projection="id, nickname" if public else "*",
        ids=ids,
    )


def player(conn: Connection, player_id: int) -> dict:
    row = q.get(conn, "players", player_id)
    if row["deleted_at"] is not None:
        raise AppError(404, "not_found", "Игрок не найден")
    return row


def create(conn: Connection, values: dict) -> dict:
    return q.insert(conn, "players", values)


def edit(conn: Connection, player_id: int, values: dict) -> dict:
    q.active(conn, "players", player_id)
    return q.update(conn, "players", player_id, values)


def history(conn: Connection, player_id: int, p: Page) -> dict:
    if (
        p.q
        or p.status_id is not None
        or p.region_id is not None
        or p.ids
        or p.sort not in ("id", "match_id")
    ):
        raise AppError(
            422, "invalid_filter", "История поддерживает сортировку по ID и пагинацию"
        )
    result = conn.execute(
        "SELECT public.player_history(%s) AS history", (player_id,)
    ).fetchone()["history"]
    rows = sorted(
        result["matches"],
        key=lambda row: (int(row["match_id"]), int(row["id"])),
        reverse=p.order == "desc",
    )
    start = (p.page - 1) * p.page_size
    return {
        "data": [
            q.serialize(row, "player_match_stats")
            for row in rows[start : start + p.page_size]
        ],
        "total": len(rows),
        "page": p.page,
        "page_size": p.page_size,
        "unavailable_regions": result["unavailable_regions"],
    }


def regions(conn: Connection) -> list[dict]:
    return conn.execute(
        "SELECT id, code, name FROM regions WHERE deleted_at IS NULL ORDER BY id"
    ).fetchall()
