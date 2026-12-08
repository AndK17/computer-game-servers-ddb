import logging
from fastapi import APIRouter
from psycopg import Error as DatabaseError
from app.core.context import require, regional
from app.core.database import db
from app.core.errors import AppError
from app.core.nodes import NODES
from app.core.simulation import generate_stats
from app.queries import demo as q
from .dependencies import Ctx, RegionPath
from .schemas import Item, Simulation, Exchange, SimulationResult, ExchangeResult

router = APIRouter(tags=["Демонстрационные операции"])


@router.post(
    "/regions/{r}/demo/matches",
    status_code=201,
    response_model=Item[SimulationResult],
    description="Только regional_admin своего региона. Завершённый матч и все участия сохраняются атомарно; seed повторяет показатели при том же порядке игроков.",
)
def simulate(r: RegionPath, ctx: Ctx, body: Simulation) -> dict:
    regional(ctx, r, write=True)
    stats = generate_stats(body.player_ids, body.seed)
    with db.connection(NODES[r], write=True) as conn:
        return {"data": q.simulate(conn, body.server_id, stats)}


def exchange(region_ids: list[int], *, dictionaries: bool) -> dict:
    results = []
    for region_id in region_ids:
        node = NODES[region_id] if dictionaries else "central"
        try:
            with db.connection(node, write=True, exchange=True) as conn:
                if dictionaries:
                    q.refresh(conn)
                else:
                    q.consolidate(conn, region_id)
            results.append(
                {"region_id": region_id, "ok": True, "message": "Обмен завершён"}
            )
        except (DatabaseError, AppError) as exc:
            logging.getLogger("game_api").error(
                "Exchange failed: region=%s type=%s sqlstate=%s",
                region_id,
                type(exc).__name__,
                getattr(exc, "sqlstate", None),
            )
            code = exc.code if isinstance(exc, AppError) else "database_error"
            message = (
                exc.message
                if isinstance(exc, AppError)
                else "Ошибка SQL при обмене: проверьте настройки и журнал сервера"
            )
            results.append(
                {"region_id": region_id, "ok": False, "code": code, "message": message}
            )
    return {"data": results}


@router.post(
    "/demo/consolidate",
    response_model=Item[list[ExchangeResult]],
    response_model_exclude_none=True,
    description="Только central_admin. Для каждого региона отдельная транзакция и результат; ошибка одного не отменяет успех остальных.",
)
def consolidate(ctx: Ctx, body: Exchange) -> dict:
    require(ctx, "central_admin")
    return exchange(body.region_ids, dictionaries=False)


@router.post(
    "/demo/dictionaries",
    response_model=Item[list[ExchangeResult]],
    response_model_exclude_none=True,
    description="Только central_admin. Для каждого региона отдельная транзакция и результат; ошибка одного не отменяет успех остальных.",
)
def dictionaries(ctx: Ctx, body: Exchange) -> dict:
    require(ctx, "central_admin")
    return exchange(body.region_ids, dictionaries=True)
