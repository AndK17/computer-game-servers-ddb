import logging
import traceback

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from psycopg import Error as DatabaseError
from starlette.exceptions import HTTPException

from app.core.errors import AppError

log = logging.getLogger("game_api")


def response(
    status: int, code: str, message: str, fields: dict | None = None
) -> JSONResponse:
    return JSONResponse(
        status_code=status,
        content={"error": {"code": code, "message": message, "fields": fields or {}}},
    )


def register_errors(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def expected(request: Request, exc: AppError):
        return response(exc.status, exc.code, exc.message, exc.fields)

    @app.exception_handler(RequestValidationError)
    async def validation(request: Request, exc: RequestValidationError):
        fields = {str(e["loc"][-1]): e["msg"] for e in exc.errors()}
        return response(
            422, "validation_error", "Проверьте поля и параметры запроса", fields
        )

    @app.exception_handler(HTTPException)
    async def http_error(request: Request, exc: HTTPException):
        return response(
            exc.status_code,
            "http_error",
            {404: "Ресурс не найден", 405: "Метод не поддерживается"}.get(
                exc.status_code, str(exc.detail)
            ),
        )

    @app.exception_handler(DatabaseError)
    async def database_error(request: Request, exc: DatabaseError):
        constraint = exc.diag.constraint_name or ""
        if exc.sqlstate and (
            exc.sqlstate.startswith("08")
            or exc.sqlstate in ("HV00N", "57P01", "57P02", "57P03")
        ):
            return response(
                503, "node_unavailable", "Не удалось связаться с необходимым узлом БД"
            )
        if exc.sqlstate == "23505":
            fields = {}
            for field in ("nickname", "email", "name", "host", "port"):
                if field in constraint:
                    fields[field] = "Значение уже используется"
            message = "Такая запись уже существует: проверьте уникальные поля"
            if constraint.startswith("player_match_stats_match_id_player_id"):
                message = "Игрок уже участвует в этом матче"
            elif constraint.startswith("reports_match_id_reporter_id"):
                message = "Вы уже подавали жалобу на этого игрока в этом матче"
            return response(409, "unique_conflict", message, fields)
        if exc.sqlstate == "23503":
            return response(
                409,
                "relation_conflict",
                "Запись связана с другими данными либо выбранная связанная запись отсутствует",
            )
        if exc.sqlstate in ("23514", "23502", "42501"):
            message = "Операция нарушает ограничения или текущее состояние записи"
            trusted_messages = (
                "Оба игрока должны участвовать в матче",
                "Участие связано с жалобой: удаление/смена участника запрещены",
                "Удалять можно только открытые жалобы",
                "Итоговая жалоба неизменяема",
                "Исполнитель отсутствует или отключён",
                "Жалоба на себя запрещена",
                "Исполнитель назначается триггером",
            )
            if exc.diag.message_primary in trusted_messages:
                message = exc.diag.message_primary
            return response(409, "state_conflict", message)
        if exc.sqlstate == "57014":
            return response(
                500, "query_timeout", "Превышено время выполнения SQL-запроса"
            )
        log.error(
            "Database operation failed: path=%s sqlstate=%s type=%s frames=%s",
            request.url.path,
            exc.sqlstate,
            type(exc).__name__,
            traceback.format_tb(exc.__traceback__),
        )
        return response(
            500,
            "database_error",
            "Ошибка выполнения SQL: проверьте схему, функции и журнал сервера",
        )

    @app.exception_handler(Exception)
    async def unexpected(request: Request, exc: Exception):
        # Do not log DSNs or exception messages that may contain connection credentials.
        log.error(
            "Unexpected error: path=%s type=%s frames=%s",
            request.url.path,
            type(exc).__name__,
            traceback.format_tb(exc.__traceback__),
        )
        return response(500, "internal_error", "Внутренняя ошибка сервера")
