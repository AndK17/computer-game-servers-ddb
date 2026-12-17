from fastapi import APIRouter
from app.core.context import require
from app.core.database import db
from app.core.errors import AppError
from app.core.nodes import NODES, Node
from app.queries.health import check
from .dependencies import Ctx
from .schemas import Item, Health, NodeHealth

router = APIRouter(tags=["Диагностика"])


@router.get(
    "/health",
    response_model=Item[Health],
    description="Без контекста. Проверяет HTTP-приложение без подключения к БД.",
)
def health() -> dict:
    return {"data": {"status": "ok"}}


@router.get(
    "/health/nodes/{node}",
    response_model=Item[NodeHealth],
    description="central_admin и analyst: любой узел. regional_admin: только собственный регион. player: запрещено.",
)
def node_health(node: Node, ctx: Ctx) -> dict:
    require(ctx, "central_admin", "analyst", "regional_admin")
    if ctx.role == "regional_admin" and node != NODES[ctx.region_id]:
        raise AppError(403, "forbidden", "Доступна проверка только собственного узла")
    with db.connection(node) as conn:
        return {"data": {"node": node, "status": "ok", **check(conn)}}
