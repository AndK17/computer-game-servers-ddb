import logging
from typing import Annotated

from fastapi import APIRouter, Query
from psycopg import Error as DatabaseError

from app.core.context import require, regional
from app.core.database import db
from app.core.errors import AppError
from app.core.nodes import NODES
from app.queries import moderation as q
from .dependencies import Ctx, Paging, RegionPath, BigPath, IntPath
from .schemas import (
    Item,
    Listing,
    Report,
    CentralReport,
    CentralReportListItem,
    ReportCreate,
    ReportPatch,
    Decision,
    Ban,
    CentralBan,
    RevokeResult,
)

router = APIRouter(tags=["Модерация"])


@router.get(
    "/reports",
    response_model=Listing[CentralReportListItem],
    description="Только central_admin и analyst. Центральная копия жалоб с названиями причин и фильтром по обвиняемому.",
)
def central_reports(
    ctx: Ctx,
    p: Paging,
    reported_player_id: Annotated[int | None, Query(ge=1, le=2147483647)] = None,
) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return q.reports(conn, p, central=True, reported_player_id=reported_player_id)


@router.get(
    "/reports/{report_id}",
    response_model=Item[CentralReport],
    description="Только central_admin и analyst. Центральная проекция; отсутствующие региональные поля не добавляются.",
)
def central_report(report_id: BigPath, ctx: Ctx) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return {"data": q.report(conn, report_id)}


@router.get(
    "/regions/{r}/reports",
    response_model=Listing[Report],
    description="Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW.",
)
def reports(r: RegionPath, ctx: Ctx, p: Paging) -> dict:
    require(ctx, "player", "regional_admin")
    regional(ctx, r, private=True)
    with db.connection(NODES[r]) as conn:
        return q.reports(conn, p, reporter=ctx.player_id)


@router.post(
    "/regions/{r}/reports",
    status_code=201,
    response_model=Item[Report],
    description="Только player своего региона. Автор определяется контекстом. Оба игрока должны участвовать в матче; назначение выполняет триггер.",
)
def create(r: RegionPath, ctx: Ctx, body: ReportCreate) -> dict:
    require(ctx, "player")
    regional(ctx, r, private=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.create(conn, ctx.player_id, body.model_dump())}


@router.get(
    "/regions/{r}/reports/{report_id}",
    response_model=Item[Report],
    description="Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW.",
)
def report(r: RegionPath, report_id: BigPath, ctx: Ctx) -> dict:
    require(ctx, "player", "regional_admin")
    regional(ctx, r, private=True)
    with db.connection(NODES[r]) as conn:
        return {"data": q.report(conn, report_id, reporter=ctx.player_id)}


@router.patch(
    "/regions/{r}/reports/{report_id}",
    response_model=Item[Report],
    description="Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit(r: RegionPath, report_id: BigPath, ctx: Ctx, body: ReportPatch) -> dict:
    require(ctx, "player", "regional_admin")
    regional(ctx, r, private=True)
    with db.connection(NODES[r], write=True) as conn:
        return {
            "data": q.edit(
                conn, report_id, body.model_dump(exclude_unset=True), ctx.player_id
            )
        }


@router.delete(
    "/regions/{r}/reports/{report_id}",
    response_model=Item[Report],
    description="Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW.",
)
def delete(r: RegionPath, report_id: BigPath, ctx: Ctx) -> dict:
    require(ctx, "player", "regional_admin")
    regional(ctx, r, private=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.delete(conn, report_id, ctx.player_id)}


@router.post(
    "/regions/{r}/reports/{report_id}/decision",
    response_model=Item[Report],
    description="Только regional_admin своего региона. Назначение и состояние повторно проверяются под блокировкой. start: NEW→IN_REVIEW; reject/ban: только из IN_REVIEW.",
)
def decide(r: RegionPath, report_id: BigPath, ctx: Ctx, body: Decision) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.decide(conn, report_id, body.worker_id, body.action)}


@router.get(
    "/bans",
    response_model=Listing[CentralBan],
    description="Только central_admin и analyst. Центральные блокировки с регионом и исполнителем жалобы-основания.",
)
def central_bans(ctx: Ctx, p: Paging) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return q.central_bans(conn, p)


@router.get(
    "/regions/{r}/bans",
    response_model=Listing[Ban],
    description="Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW.",
)
def bans(r: RegionPath, ctx: Ctx, p: Paging) -> dict:
    require(ctx, "player", "regional_admin")
    regional(ctx, r, private=True)
    with db.connection(NODES[r]) as conn:
        return q.bans(conn, p, ctx.player_id)


@router.post(
    "/bans/{player_id}/revoke",
    response_model=Item[RevokeResult],
    description="Только central_admin. Вызывает public.unban_player. При ошибке удалённые изменения могут быть частично завершены; общий откат не гарантируется.",
)
def revoke(player_id: IntPath, ctx: Ctx) -> dict:
    require(ctx, "central_admin")
    try:
        with db.connection("central", write=True, exchange=True) as conn:
            q.revoke(conn, player_id)
    except (DatabaseError, AppError) as exc:
        logging.getLogger("game_api").error(
            "Unban incomplete: player=%s type=%s", player_id, type(exc).__name__
        )
        status = exc.status if isinstance(exc, AppError) else 500
        raise AppError(
            status,
            "unban_incomplete",
            "Снятие не подтверждено. Некоторые региональные изменения могли завершиться. Обновите данные; повторный вызов процедуры допустим",
        ) from None
    return {
        "data": {
            "player_id": player_id,
            "message": "Процедура завершена. Региональные копии обновятся после репликации",
        }
    }
