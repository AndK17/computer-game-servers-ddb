from typing import Annotated, Literal

from fastapi import Header
from pydantic import BaseModel

from .errors import AppError

Role = Literal["player", "regional_admin", "central_admin", "analyst"]


class DemoContext(BaseModel):
    role: Role
    region_id: int | None = None
    player_id: int | None = None


def context(
    demo_role: Annotated[Role, Header(alias="X-Demo-Role")],
    demo_region: Annotated[
        int | None, Header(alias="X-Demo-Region-Id", ge=1, le=3)
    ] = None,
    demo_player: Annotated[
        int | None, Header(alias="X-Demo-Player-Id", ge=1, le=2147483647)
    ] = None,
) -> DemoContext:
    if (demo_role in ("player", "regional_admin")) != (demo_region is not None):
        raise AppError(
            422,
            "invalid_context",
            "Регион нужен только игроку и администратору региона",
        )
    if (demo_role == "player") != (demo_player is not None):
        raise AppError(422, "invalid_context", "ID игрока нужен только в режиме игрока")
    return DemoContext(role=demo_role, region_id=demo_region, player_id=demo_player)


def require(ctx: DemoContext, *roles: str) -> None:
    if ctx.role not in roles:
        raise AppError(403, "forbidden", "Действие недоступно выбранной роли")


def regional(
    ctx: DemoContext, region: int, *, write: bool = False, private: bool = False
) -> None:
    if write:
        require(ctx, "regional_admin")
    if ctx.role == "regional_admin" and ctx.region_id != region:
        raise AppError(403, "region_forbidden", "Доступен только собственный регион")
    if private and ctx.role == "player" and ctx.region_id != region:
        raise AppError(
            403, "region_forbidden", "Доступны только данные выбранного региона игрока"
        )
