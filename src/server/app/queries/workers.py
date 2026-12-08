from psycopg import Connection
from app.core.pagination import Page
from . import common as q


def workers(conn: Connection, p: Page, *, central: bool = False) -> dict:
    return q.listing(
        conn,
        "workers",
        p,
        columns=(
            "id",
            "host",
            "port",
            "model_name",
            "model_version",
            "status_id",
            "region_id",
        ),
        search=("host", "model_name", "model_version"),
        status=True,
        region=central,
    )


def worker(conn: Connection, worker_id: int) -> dict:
    return q.get(conn, "workers", worker_id)


def create(conn: Connection, values: dict) -> dict:
    q.active(conn, "worker_statuses", values["status_id"])
    return q.insert(conn, "workers", values)


def edit(conn: Connection, worker_id: int, values: dict) -> dict:
    if "status_id" in values:
        q.active(conn, "worker_statuses", values["status_id"])
    return q.update(conn, "workers", worker_id, values)
