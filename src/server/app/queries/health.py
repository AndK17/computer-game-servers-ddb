from psycopg import Connection


def check(conn: Connection) -> dict:
    return conn.execute("SELECT current_timestamp AS checked_at").fetchone()
