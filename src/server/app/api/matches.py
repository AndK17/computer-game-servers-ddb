from fastapi import APIRouter
from app.core.context import regional
from app.core.database import db
from app.core.nodes import NODES
from app.queries import matches as q
from .dependencies import Ctx, Paging, RegionPath, BigPath
from .schemas import (
    Item,
    Listing,
    Match,
    MatchCreate,
    MatchPatch,
    Stats,
    StatsCreate,
    StatsPatch,
)

router = APIRouter(prefix="/regions/{r}/matches", tags=["Матчи и участники"])


@router.get(
    "",
    response_model=Listing[Match],
    description="Чтение: все роли; regional_admin ограничен своим регионом.",
)
def matches(r: RegionPath, ctx: Ctx, p: Paging) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return q.matches(conn, p)


@router.post(
    "",
    status_code=201,
    response_model=Item[Match],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция.",
)
def create(r: RegionPath, ctx: Ctx, body: MatchCreate) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.create(conn, body.model_dump())}


@router.get(
    "/{match_id}",
    response_model=Item[Match],
    description="Чтение: все роли; regional_admin ограничен своим регионом.",
)
def match(r: RegionPath, match_id: BigPath, ctx: Ctx) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return {"data": q.match(conn, match_id)}


@router.patch(
    "/{match_id}",
    response_model=Item[Match],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit(r: RegionPath, match_id: BigPath, ctx: Ctx, body: MatchPatch) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.edit(conn, match_id, body.model_dump(exclude_unset=True))}


@router.delete(
    "/{match_id}",
    response_model=Item[Match],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция.",
)
def delete(r: RegionPath, match_id: BigPath, ctx: Ctx) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.delete(conn, match_id)}


@router.get(
    "/{match_id}/participants",
    response_model=Listing[Stats],
    description="Чтение: все роли; regional_admin ограничен своим регионом.",
)
def participants(r: RegionPath, match_id: BigPath, ctx: Ctx, p: Paging) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return q.participants(conn, match_id, p)


@router.post(
    "/{match_id}/participants",
    status_code=201,
    response_model=Item[Stats],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция.",
)
def add_participant(
    r: RegionPath, match_id: BigPath, ctx: Ctx, body: StatsCreate
) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.add_participant(conn, match_id, body.model_dump())}


@router.get(
    "/{match_id}/participants/{stat_id}",
    response_model=Item[Stats],
    description="Чтение: все роли; regional_admin ограничен своим регионом.",
)
def participant(r: RegionPath, match_id: BigPath, stat_id: BigPath, ctx: Ctx) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return {"data": q.participant(conn, match_id, stat_id)}


@router.patch(
    "/{match_id}/participants/{stat_id}",
    response_model=Item[Stats],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit_participant(
    r: RegionPath, match_id: BigPath, stat_id: BigPath, ctx: Ctx, body: StatsPatch
) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {
            "data": q.edit_participant(
                conn, match_id, stat_id, body.model_dump(exclude_unset=True)
            )
        }


@router.delete(
    "/{match_id}/participants/{stat_id}",
    response_model=Item[Stats],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция.",
)
def delete_participant(
    r: RegionPath, match_id: BigPath, stat_id: BigPath, ctx: Ctx
) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.delete_participant(conn, match_id, stat_id)}
