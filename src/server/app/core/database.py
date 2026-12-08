from contextlib import contextmanager
from collections.abc import Iterator

from psycopg import Connection, OperationalError
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool, PoolTimeout

from .config import settings
from .errors import AppError
from .nodes import Node


class Database:
    def __init__(self) -> None:
        self.pools: dict[str, ConnectionPool] = {}

    def open(self) -> None:
        for node in ("central", "eu", "as", "us"):
            self.pools[node] = ConnectionPool(
                getattr(settings, f"{node}_dsn").get_secret_value(),
                min_size=0,
                max_size=settings.pool_size,
                open=False,
                timeout=settings.pool_timeout,
                name=node,
                kwargs={
                    "row_factory": dict_row,
                    "connect_timeout": settings.connect_timeout,
                    "options": f"-c statement_timeout={settings.statement_timeout_ms} -c timezone=UTC",
                },
            )
            self.pools[node].open(wait=False)

    def close(self) -> None:
        for pool in self.pools.values():
            pool.close()

    @contextmanager
    def connection(
        self, node: Node, *, write: bool = False, exchange: bool = False
    ) -> Iterator[Connection]:
        try:
            with self.pools[node].connection() as conn:
                with conn.transaction():
                    if not write:
                        conn.execute(
                            "SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY"
                        )
                    if exchange:
                        conn.execute(
                            "SELECT set_config('statement_timeout', %s, true)",
                            (str(settings.exchange_timeout_ms),),
                        )
                    yield conn
        except PoolTimeout:
            raise AppError(
                503, "node_unavailable", f"Узел {node} недоступен или занят"
            ) from None
        except OperationalError as exc:
            if (
                exc.sqlstate is None
                or exc.sqlstate.startswith("08")
                or exc.sqlstate in ("57P01", "57P02", "57P03", "HV00N")
            ):
                raise AppError(
                    503, "node_unavailable", f"Соединение с узлом {node} недоступно"
                ) from None
            raise


db = Database()
