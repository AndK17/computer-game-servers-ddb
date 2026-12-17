from fastapi import APIRouter
from app.core.context import regional
from app.core.database import db
from app.core.nodes import NODES
from app.queries import servers as q
from .dependencies import Ctx, Paging, RegionPath, IntPath
from .schemas import Item, Listing, Server, ServerCreate, ServerPatch

router = APIRouter(prefix="/regions/{r}/servers", tags=["Серверы"])


@router.get(
    "",
    response_model=Listing[Server],
    description="Чтение: все роли; regional_admin ограничен своим регионом.",
)
def servers(r: RegionPath, ctx: Ctx, p: Paging) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return q.servers(conn, p)


@router.post(
    "",
    status_code=201,
    response_model=Item[Server],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция.",
)
def create(r: RegionPath, ctx: Ctx, body: ServerCreate) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.create(conn, body.model_dump())}


@router.get(
    "/{server_id}",
    response_model=Item[Server],
    description="Чтение: все роли; regional_admin ограничен своим регионом.",
)
def server(r: RegionPath, server_id: IntPath, ctx: Ctx) -> dict:
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return {"data": q.server(conn, server_id)}


@router.patch(
    "/{server_id}",
    response_model=Item[Server],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit(r: RegionPath, server_id: IntPath, ctx: Ctx, body: ServerPatch) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.edit(conn, server_id, body.model_dump(exclude_unset=True))}


@router.delete(
    "/{server_id}",
    response_model=Item[Server],
    description="Запись: только regional_admin своего региона. Одна локальная транзакция.",
)
def delete(r: RegionPath, server_id: IntPath, ctx: Ctx) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.delete(conn, server_id)}
