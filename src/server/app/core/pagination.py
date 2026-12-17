from typing import Annotated, Literal

from fastapi import Query
from pydantic import BaseModel


class Page(BaseModel):
    page: int = 1
    page_size: int = 20
    q: str = ""
    sort: str = "id"
    order: Literal["asc", "desc"] = "asc"
    status_id: int | None = None
    region_id: int | None = None
    ids: list[int] = []


def pagination(
    page: Annotated[int, Query(ge=1, le=2147483647)] = 1,
    page_size: Annotated[int, Query(ge=1, le=100)] = 20,
    q: Annotated[str, Query(max_length=256)] = "",
    sort: str = "id",
    order: Literal["asc", "desc"] = "asc",
    status_id: Annotated[int | None, Query(ge=1, le=32767)] = None,
    region_id: Annotated[int | None, Query(ge=1, le=3)] = None,
    ids: Annotated[
        list[Annotated[int, Query(ge=1, le=2147483647)]] | None, Query(max_length=100)
    ] = None,
) -> Page:
    return Page(
        page=page,
        page_size=page_size,
        q=q,
        sort=sort,
        order=order,
        status_id=status_id,
        region_id=region_id,
        ids=ids or [],
    )
