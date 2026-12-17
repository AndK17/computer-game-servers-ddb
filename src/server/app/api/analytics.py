from fastapi import APIRouter
from app.core.context import require, regional
from app.core.database import db
from app.core.nodes import NODES
from app.queries import analytics as q
from .dependencies import Ctx, RegionPath
from .schemas import CentralAnalytics, Collection, Item, RegionalAnalytics

router = APIRouter(tags=["Отчёты"])
ReportRow = dict[str, int | str | None]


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


@router.get(
    "/analytics/{name}",
    response_model=Collection[ReportRow],
    description="Игровые сводки читают все регионы через ЦО; сводки модерации читают консолидированные данные ЦО.",
)
def central_summary(name: q.CentralReportName, ctx: Ctx) -> dict:
    if name in ("moderation-decisions", "worker-workload"):
        require(ctx, "central_admin")
    else:
        require(ctx, "analyst")
    with db.connection("central") as conn:
        rows = q.central_report(conn, name)
        return {"data": rows, "total": len(rows)}


@router.get(
    "/regions/{r}/analytics/banned-participants",
    response_model=Collection[ReportRow],
    description="Администратор региона. Участия в матчах региона и действующие блокировки из его копии.",
)
def banned_participants(r: RegionPath, ctx: Ctx) -> dict:
    require(ctx, "regional_admin")
    regional(ctx, r)
    with db.connection(NODES[r]) as conn:
        rows = q.banned_participants(conn)
        return {"data": rows, "total": len(rows)}
