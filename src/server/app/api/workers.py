from fastapi import APIRouter
from app.core.context import require, regional
from app.core.database import db
from app.core.nodes import NODES
from app.queries import workers as q
from .dependencies import Ctx, Paging, RegionPath, IntPath
from .schemas import Item, Listing, Worker, WorkerCreate, WorkerPatch

router = APIRouter(tags=["Исполнители"])


@router.get(
    "/workers",
    response_model=Listing[Worker],
    description="Только central_admin и analyst. Сводная копия ЦО.",
)
def central_workers(ctx: Ctx, p: Paging) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return q.workers(conn, p, central=True)


@router.get(
    "/workers/{worker_id}",
    response_model=Item[Worker],
    description="Только central_admin и analyst. Сводная копия ЦО.",
)
def central_worker(worker_id: IntPath, ctx: Ctx) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return {"data": q.worker(conn, worker_id)}


@router.get(
    "/regions/{r}/workers",
    response_model=Listing[Worker],
    description="Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет.",
)
def workers(r: RegionPath, ctx: Ctx, p: Paging) -> dict:
    require(ctx, "regional_admin")
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return q.workers(conn, p)


@router.post(
    "/regions/{r}/workers",
    status_code=201,
    response_model=Item[Worker],
    description="Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет.",
)
def create(r: RegionPath, ctx: Ctx, body: WorkerCreate) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.create(conn, body.model_dump())}


@router.get(
    "/regions/{r}/workers/{worker_id}",
    response_model=Item[Worker],
    description="Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет.",
)
def worker(r: RegionPath, worker_id: IntPath, ctx: Ctx) -> dict:
    require(ctx, "regional_admin")
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return {"data": q.worker(conn, worker_id)}


@router.patch(
    "/regions/{r}/workers/{worker_id}",
    response_model=Item[Worker],
    description="Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit(r: RegionPath, worker_id: IntPath, ctx: Ctx, body: WorkerPatch) -> dict:
    regional(ctx, r, write=True)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.edit(conn, worker_id, body.model_dump(exclude_unset=True))}
