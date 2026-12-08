from psycopg import Connection
from app.core.pagination import Page
from . import common as q


def servers(conn: Connection, p: Page) -> dict:
    return q.listing(
        conn,
        "servers",
        p,
        columns=("id", "name", "host", "port", "status_id"),
        search=("name", "host"),
        status=True,
        ids=True,
    )


def server(conn: Connection, server_id: int) -> dict:
    return q.get(conn, "servers", server_id)


def create(conn: Connection, values: dict) -> dict:
    q.active(conn, "server_statuses", values["status_id"])
    return q.insert(conn, "servers", values)


def edit(conn: Connection, server_id: int, values: dict) -> dict:
    if "status_id" in values:
        q.active(conn, "server_statuses", values["status_id"])
    return q.update(conn, "servers", server_id, values)


def delete(conn: Connection, server_id: int) -> dict:
    return q.delete(conn, "servers", server_id)
