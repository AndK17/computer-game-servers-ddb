from psycopg import Connection
from app.core.errors import AppError
from app.core.pagination import Page
from . import common as q


def reports(
    conn: Connection,
    p: Page,
    *,
    reporter: int | None = None,
    reported_player_id: int | None = None,
    central: bool = False,
) -> dict:
    filters = []
    args = []
    if reporter is not None:
        filters.append("reporter_id = %s")
        args.append(reporter)
    if reported_player_id is not None:
        filters.append("reported_player_id = %s")
        args.append(reported_player_id)
    projection = "*"
    if central:
        projection = """
            reports.*,
            (SELECT name FROM public.report_reasons WHERE id = reports.reason_id)
                AS reason_name
        """
    return q.listing(
        conn,
        "reports",
        p,
        columns=(
            "id",
            "created_at",
            "resolved_at",
            "status_id",
            "region_id",
            "reported_player_id",
        ),
        search=("comment",),
        status=True,
        region=central,
        where=" AND ".join(filters) or "TRUE",
        args=tuple(args),
        projection=projection,
    )


def report(
    conn: Connection, report_id: str, *, reporter: int | None = None, lock: bool = False
) -> dict:
    row = q.get(conn, "reports", report_id, lock=lock)
    if reporter is not None and row["reporter_id"] != reporter:
        raise AppError(403, "forbidden", "Доступны только собственные жалобы")
    return row


def create(conn: Connection, reporter_id: int, values: dict) -> dict:
    q.moderation_lock(conn)
    q.active(conn, "players", reporter_id)
    q.active(conn, "players", values["reported_player_id"])
    q.active(conn, "report_reasons", values["reason_id"])
    if reporter_id == values["reported_player_id"]:
        raise AppError(422, "self_report", "Нельзя подать жалобу на себя")
    count = conn.execute(
        "SELECT count(*) AS n FROM player_match_stats WHERE match_id = %s AND player_id = ANY(%s)",
        (values["match_id"], [reporter_id, values["reported_player_id"]]),
    ).fetchone()["n"]
    if count != 2:
        raise AppError(
            409, "not_participants", "Оба игрока должны участвовать в выбранном матче"
        )
    return q.insert(conn, "reports", values | {"reporter_id": reporter_id})


def editable(conn: Connection, report_id: str, reporter: int | None) -> dict:
    q.moderation_lock(conn)
    row = report(conn, report_id, reporter=reporter, lock=True)
    if row["status_id"] not in (1, 2):
        raise AppError(
            409, "report_closed", "Итоговую жалобу нельзя изменить или удалить"
        )
    return row


def edit(conn: Connection, report_id: str, values: dict, reporter: int | None) -> dict:
    editable(conn, report_id, reporter)
    if "reason_id" in values:
        q.active(conn, "report_reasons", values["reason_id"])
    return q.update(conn, "reports", report_id, values)


def delete(conn: Connection, report_id: str, reporter: int | None) -> dict:
    editable(conn, report_id, reporter)
    return q.delete(conn, "reports", report_id)


def decide(conn: Connection, report_id: str, worker_id: int, action: str) -> dict:
    row = editable(conn, report_id, None)
    worker = q.get(conn, "workers", worker_id, lock=True)
    if row["worker_id"] != worker_id or worker["status_id"] != 1:
        raise AppError(
            409,
            "worker_changed",
            "Назначенный исполнитель изменился или отключён. Обновите жалобу",
        )
    expected, target = {"start": (1, 2), "reject": (2, 3), "ban": (2, 4)}[action]
    if row["status_id"] != expected:
        raise AppError(
            409, "invalid_transition", "Действие недоступно в текущем состоянии жалобы"
        )
    return q.update(conn, "reports", report_id, {"status_id": target})


def bans(conn: Connection, p: Page, player_id: int | None = None) -> dict:
    if p.sort == "id":
        p = p.model_copy(update={"sort": "player_id"})
    return q.listing(
        conn,
        "bans",
        p,
        columns=("player_id", "created_at"),
        search=("reason",),
        key="player_id",
        where="player_id = %s" if player_id is not None else "TRUE",
        args=(player_id,) if player_id is not None else (),
    )


def central_bans(conn: Connection, p: Page) -> dict:
    result = bans(conn, p)
    if not result["data"]:
        return result
    report_ids = [int(row["report_id"]) for row in result["data"]]
    reports = conn.execute(
        """
        SELECT id, region_id, worker_id
        FROM public.reports
        WHERE id = ANY(%s::bigint[])
        """,
        (report_ids,),
    ).fetchall()
    reports_by_id = {str(row["id"]): row for row in reports}
    for ban in result["data"]:
        report = reports_by_id[ban["report_id"]]
        ban.update(region_id=report["region_id"], worker_id=report["worker_id"])
    return result


def revoke(conn: Connection, player_id: int) -> None:
    conn.execute("CALL public.unban_player(%s)", (player_id,))
