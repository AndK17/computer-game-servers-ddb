from typing import Annotated

from fastapi import Depends, Path
from pydantic import AfterValidator
from .schemas import validate_big_id

from app.core.context import DemoContext, context
from app.core.pagination import Page, pagination

Ctx = Annotated[DemoContext, Depends(context)]
Paging = Annotated[Page, Depends(pagination)]
RegionPath = Annotated[int, Path(ge=1, le=3)]
IntPath = Annotated[int, Path(ge=1, le=2147483647)]
BigPath = Annotated[
    str, Path(pattern=r"^[1-9][0-9]{0,18}$"), AfterValidator(validate_big_id)
]
