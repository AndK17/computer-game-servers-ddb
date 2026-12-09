from fastapi import APIRouter
from app.core.context import require, regional
from app.core.database import db
from app.core.nodes import NODES
from app.queries import analytics as q
from .dependencies import Ctx, RegionPath
from .schemas import Item, CentralAnalytics, RegionalAnalytics

router = APIRouter(tags=["Отчёты"])


@router.get(
    "/analytics",
    response_model=Item[CentralAnalytics],
    description="ЦО: central_admin и analyst. Модерация читается из локального снимка ЦО, число матчей — из global.matches по всем регионам. Для числа матчей нужны три доступных региона.",
)
def central(ctx: Ctx) -> dict:
    require(ctx, "central_admin", "analyst")
    with db.connection("central") as conn:
        return {"data": q.report(conn, "central")}


@router.get(
    "/regions/{r}/analytics",
    response_model=Item[RegionalAnalytics],
    description="ЦО: central_admin и analyst. Регион: также regional_admin своего региона. Все части отчёта читаются из одного локального снимка.",
)
def regional_report(r: RegionPath, ctx: Ctx) -> dict:
    require(ctx, "regional_admin", "central_admin", "analyst")
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        return {"data": q.report(conn, NODES[r])}
