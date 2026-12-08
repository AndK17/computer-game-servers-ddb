from typing import Any

from psycopg import Connection, sql

from app.core.errors import AppError
from app.core.pagination import Page

Row = dict[str, Any]
BIG_TABLES = {"matches", "player_match_stats", "reports"}


def serialize(row: Row, table: str) -> Row:
    result = dict(row)
    for key in ("match_id", "report_id"):
        if result.get(key) is not None:
            result[key] = str(result[key])
    if table in BIG_TABLES and result.get("id") is not None:
        result["id"] = str(result["id"])
    return result


def listing(
    conn: Connection,
    table: str,
    p: Page,
    *,
    columns: tuple[str, ...],
    search: tuple[str, ...] = (),
    where: str = "TRUE",
    args: tuple = (),
    status: bool = False,
    region: bool = False,
    ids: bool = False,
    key: str = "id",
    projection: str = "*",
) -> Row:
    if (
        p.sort not in columns
        or (p.status_id is not None and not status)
        or (p.region_id is not None and not region)
        or (p.ids and not ids)
    ):
        raise AppError(422, "invalid_filter", "Недопустимый фильтр или поле сортировки")
    clauses = [sql.SQL(where)]
    params = list(args)
    if p.q:
        escaped = p.q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        tests = [sql.SQL("{} ILIKE %s").format(sql.Identifier(c)) for c in search]
        params.extend([f"%{escaped}%"] * len(search))
        tests.append(sql.SQL("{}::text = %s").format(sql.Identifier(key)))
        params.append(p.q)
        clauses.append(sql.SQL("({})").format(sql.SQL(" OR ").join(tests)))
    if p.status_id is not None:
        clauses.append(sql.SQL("status_id = %s"))
        params.append(p.status_id)
    if p.region_id is not None:
        clauses.append(sql.SQL("region_id = %s"))
        params.append(p.region_id)
    if p.ids:
        clauses.append(sql.SQL("{} = ANY(%s)").format(sql.Identifier(key)))
        params.append(p.ids)
    predicate = sql.SQL(" AND ").join(clauses)
    total = conn.execute(
        sql.SQL("SELECT count(*) AS n FROM {} WHERE {}").format(
            sql.Identifier(table), predicate
        ),
        params,
    ).fetchone()["n"]
    rows = conn.execute(
        sql.SQL(
            "SELECT {} FROM {} WHERE {} ORDER BY {} {}, {} ASC LIMIT %s OFFSET %s"
        ).format(
            sql.SQL(projection),
            sql.Identifier(table),
            predicate,
            sql.Identifier(p.sort),
            sql.SQL(p.order.upper()),
            sql.Identifier(key),
        ),
        params + [p.page_size, (p.page - 1) * p.page_size],
    ).fetchall()
    return {
        "data": [serialize(row, table) for row in rows],
        "total": total,
        "page": p.page,
        "page_size": p.page_size,
    }


def get(
    conn: Connection,
    table: str,
    record_id: int | str,
    *,
    key: str = "id",
    lock: bool = False,
) -> Row:
    row = conn.execute(
        sql.SQL("SELECT * FROM {} WHERE {} = %s{}").format(
            sql.Identifier(table),
            sql.Identifier(key),
            sql.SQL(" FOR UPDATE" if lock else ""),
        ),
        (record_id,),
    ).fetchone()
    if row is None:
        raise AppError(404, "not_found", "Запись не найдена")
    return serialize(row, table)


def insert(conn: Connection, table: str, values: Row) -> Row:
    row = conn.execute(
        sql.SQL("INSERT INTO {} ({}) VALUES ({}) RETURNING *").format(
            sql.Identifier(table),
            sql.SQL(", ").join(map(sql.Identifier, values)),
            sql.SQL(", ").join(sql.Placeholder() for _ in values),
        ),
        list(values.values()),
    ).fetchone()
    return serialize(row, table)


def update(conn: Connection, table: str, record_id: int | str, values: Row) -> Row:
    row = conn.execute(
        sql.SQL("UPDATE {} SET {} WHERE id = %s RETURNING *").format(
            sql.Identifier(table),
            sql.SQL(", ").join(
                sql.SQL("{} = %s").format(sql.Identifier(k)) for k in values
            ),
        ),
        [*values.values(), record_id],
    ).fetchone()
    if row is None:
        raise AppError(404, "not_found", "Запись не найдена")
    return serialize(row, table)


def delete(conn: Connection, table: str, record_id: int | str) -> Row:
    row = conn.execute(
        sql.SQL("DELETE FROM {} WHERE id = %s RETURNING *").format(
            sql.Identifier(table)
        ),
        (record_id,),
    ).fetchone()
    if row is None:
        raise AppError(404, "not_found", "Запись не найдена")
    return serialize(row, table)


def active(conn: Connection, table: str, record_id: int) -> Row:
    row = get(conn, table, record_id)
    if row.get("deleted_at") is not None:
        raise AppError(
            409,
            "inactive_record",
            "Выбранная запись недоступна",
            {"status_id": "Выберите действующую запись"},
        )
    return row


def moderation_lock(conn: Connection) -> None:
    # Acquire the same gate as statement triggers before taking any row locks.
    conn.execute("SELECT pg_advisory_xact_lock(7240, 0)")
