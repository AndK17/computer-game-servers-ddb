from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.api import (
    analytics,
    catalog,
    demo,
    health,
    matches,
    moderation,
    players,
    servers,
    workers,
)
from app.api.errors import register_errors
from app.api.schemas import ErrorResponse
from app.core.config import settings
from app.core.database import db
from app.core.static import install_static


@asynccontextmanager
async def lifespan(app: FastAPI):
    db.open()
    try:
        yield
    finally:
        db.close()


app = FastAPI(
    title="Распределённая игровая платформа",
    version="1.0.0",
    lifespan=lifespan,
    description="Учебный API. Контекст задаётся X-Demo-Role, X-Demo-Region-Id и X-Demo-Player-Id. "
    "Свободный выбор роли не является аутентификацией. Запись серверов, матчей и исполнителей: "
    "только regional_admin своего региона. Игроки и справочники: central_admin. "
    "Жалобы создаёт player от своего имени; решения принимает regional_admin. "
    "Консолидацию и снятие блокировок выполняет central_admin. analyst имеет только чтение.",
    responses={
        code: {"model": ErrorResponse} for code in (403, 404, 405, 409, 422, 500, 503)
    },
)
register_errors(app)
for router in (
    health.router,
    players.router,
    servers.router,
    workers.router,
    matches.router,
    moderation.router,
    catalog.router,
    demo.router,
    analytics.router,
):
    app.include_router(router, prefix="/api/v1")
app.add_api_route("/health", health.health, include_in_schema=False)
if settings.static_dir:
    install_static(app, settings.static_dir)
