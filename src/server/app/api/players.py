from fastapi import APIRouter

from app.core.context import require
from app.core.database import db
from app.core.errors import AppError
from app.core.nodes import NODES
from app.queries import players as q
from .dependencies import Ctx, Paging, IntPath
from .schemas import (
    Item,
    Listing,
    Player,
    PlayerCreate,
    PlayerPatch,
    PlayerLookup,
    RegionRecord,
    ConfirmedContext,
    History,
)

router = APIRouter(tags=["Игроки и контекст"])


@router.get(
    "/regions",
    response_model=Item[list[RegionRecord]],
    description="Без выбора режима. Действующие регионы из ЦО.",
)
def regions() -> dict:
    with db.connection("central") as conn:
        return {"data": q.regions(conn)}


@router.get(
    "/demo/players",
    response_model=Listing[PlayerLookup],
    description="Без выбора режима. Поиск по нику или точному ID; email не возвращается.",
)
def demo_players(p: Paging) -> dict:
    with db.connection("central") as conn:
        return q.players(conn, p, public=True)


@router.post(
    "/demo/players",
    status_code=201,
    response_model=Item[Player],
    description="Без выбора режима. Создаёт демонстрационного игрока в ЦО.",
)
def demo_create(body: PlayerCreate) -> dict:
    with db.connection("central", write=True) as conn:
        return {"data": q.create(conn, body.model_dump())}


@router.post(
    "/demo/context",
    response_model=Item[ConfirmedContext],
    response_model_exclude_none=True,
    description="Проверяет заголовки контекста и существование региональных данных. Это не аутентификация.",
)
def confirm_context(ctx: Ctx) -> dict:
    data = ctx.model_dump()
    if ctx.region_id is not None:
        with db.connection(NODES[ctx.region_id]) as conn:
            regions = q.regions(conn)
            region = next((r for r in regions if r["id"] == ctx.region_id), None)
            if region is None:
                raise AppError(
                    422, "invalid_region", "Регион отсутствует или недоступен"
                )
            data["region_name"] = region["name"]
            if ctx.player_id is not None:
                try:
                    player = q.player(conn, ctx.player_id)
                except AppError as exc:
                    if exc.status == 404:
                        raise AppError(
                            409,
                            "player_not_replicated",
                            "Игрок отсутствует в региональной копии. Дождитесь репликации",
                        ) from None
                    raise
                data["nickname"] = player["nickname"]
    return {"data": data}


@router.get(
    "/players/me",
    response_model=Item[Player],
    description="Только player. ID владельца определяется контекстом; чтение региональной копии.",
)
def me(ctx: Ctx) -> dict:
    require(ctx, "player")
    with db.connection(NODES[ctx.region_id]) as conn:
        return {"data": q.player(conn, ctx.player_id)}


@router.get(
    "/players/me/source",
    response_model=Item[Player],
    description="Только player. Чтение собственного центрального оригинала перед редактированием.",
)
def me_source(ctx: Ctx) -> dict:
    require(ctx, "player")
    with db.connection("central") as conn:
        return {"data": q.player(conn, ctx.player_id)}


@router.patch(
    "/players/me",
    response_model=Item[Player],
    description="Только player. Изменение собственного оригинала в ЦО; доставка в регион асинхронна. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit_me(body: PlayerPatch, ctx: Ctx) -> dict:
    require(ctx, "player")
    with db.connection("central", write=True) as conn:
        return {
            "data": q.edit(conn, ctx.player_id, body.model_dump(exclude_unset=True))
        }


@router.get(
    "/players/me/history",
    response_model=History,
    description="Только player. Вызов public.player_history на выбранном региональном узле; недоступные регионы возвращаются отдельно.",
)
def history(ctx: Ctx, p: Paging) -> dict:
    require(ctx, "player")
    with db.connection(NODES[ctx.region_id], exchange=True) as conn:
        return q.history(conn, ctx.player_id, p)


@router.get(
    "/players",
    response_model=Listing[Player],
    description="Только central_admin. Центральные оригиналы игроков.",
)
def players(ctx: Ctx, p: Paging) -> dict:
    require(ctx, "central_admin")
    with db.connection("central") as conn:
        return q.players(conn, p)


@router.post(
    "/players",
    status_code=201,
    response_model=Item[Player],
    description="Только central_admin. Центральные оригиналы игроков.",
)
def create(body: PlayerCreate, ctx: Ctx) -> dict:
    require(ctx, "central_admin")
    with db.connection("central", write=True) as conn:
        return {"data": q.create(conn, body.model_dump())}


@router.get(
    "/players/{player_id}",
    response_model=Item[Player],
    description="Только central_admin. Центральные оригиналы игроков.",
)
def player(player_id: IntPath, ctx: Ctx) -> dict:
    require(ctx, "central_admin")
    with db.connection("central") as conn:
        return {"data": q.player(conn, player_id)}


@router.patch(
    "/players/{player_id}",
    response_model=Item[Player],
    description="Только central_admin. Центральные оригиналы игроков. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча.",
)
def edit(player_id: IntPath, body: PlayerPatch, ctx: Ctx) -> dict:
    require(ctx, "central_admin")
    with db.connection("central", write=True) as conn:
        return {"data": q.edit(conn, player_id, body.model_dump(exclude_unset=True))}
