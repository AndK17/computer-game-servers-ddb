from fastapi import APIRouter
from app.core.context import require, regional
from app.core.database import db
from app.core.nodes import NODES
from app.queries import catalog as q, players
from .dependencies import Ctx, Paging, RegionPath, IntPath
from .schemas import (
    Item,
    Listing,
    Collection,
    PlayerLookup,
    DictionaryItem,
    DictionaryPatch,
    ReasonCreate,
)

router = APIRouter(tags=["Справочники"])


@router.get(
    "/dictionaries/{name}",
    response_model=Collection[DictionaryItem],
    description="ЦО: central_admin и analyst. Региональный снимок: только regional_admin своего региона.",
)
def items(name: q.DictionaryName, ctx: Ctx) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return q.items(conn, name)


@router.get(
    "/regions/{r}/dictionaries/{name}",
    response_model=Collection[DictionaryItem],
    description="ЦО: central_admin и analyst. Региональный снимок: только regional_admin своего региона.",
)
def regional_items(r: RegionPath, name: q.DictionaryName, ctx: Ctx) -> dict:
    require(ctx, "regional_admin")
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return q.items(conn, name)


@router.patch(
    "/dictionaries/{name}/{item_id}",
    response_model=Item[DictionaryItem],
    description="Только central_admin. Центральный оригинал. Добавление доступно только для report_reasons; удаление заменяется active=false. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit(
    name: q.DictionaryName, item_id: IntPath, ctx: Ctx, body: DictionaryPatch
) -> dict:
    require(ctx, "central_admin")
    with db.connection("central", write=True) as conn:
        return {
            "data": q.edit(conn, name, item_id, body.model_dump(exclude_unset=True))
        }


@router.post(
    "/dictionaries/report_reasons",
    status_code=201,
    response_model=Item[DictionaryItem],
    description="Только central_admin. Центральный оригинал. Добавление доступно только для report_reasons; удаление заменяется active=false.",
)
def create_reason(ctx: Ctx, body: ReasonCreate) -> dict:
    require(ctx, "central_admin")
    with db.connection("central", write=True) as conn:
        return {"data": q.create_reason(conn, body.model_dump())}


@router.get(
    "/regions/{r}/lookups/{name}",
    response_model=Listing[PlayerLookup] | Collection[DictionaryItem],
    description="Региональные связанные значения доступны всем ролям с региональным ограничением администратора. Центральный справочник исполнителей: central_admin и analyst.",
)
def lookup(r: RegionPath, name: str, ctx: Ctx, p: Paging) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        if name == "players":
            return players.players(conn, p, public=True, ids=True)
        return q.items(conn, q.lookup_name(name), active_only=True)


@router.get(
    "/lookups/worker-statuses",
    response_model=Collection[DictionaryItem],
    description="Региональные связанные значения доступны всем ролям с региональным ограничением администратора. Центральный справочник исполнителей: central_admin и analyst.",
)
def worker_statuses(ctx: Ctx) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return q.items(conn, "worker_statuses", active_only=True)
