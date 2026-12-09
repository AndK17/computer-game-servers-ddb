from datetime import datetime, timezone
from psycopg import Connection


def report(conn: Connection, node: str) -> dict:
    counts = conn.execute(
        """
        SELECT (SELECT count(*) FROM players WHERE deleted_at IS NULL) AS players,
               (SELECT count(*) FROM workers) AS workers,
               (SELECT count(*) FROM workers WHERE status_id = 1) AS active_workers,
               (SELECT count(*) FROM reports) AS reports,
               (SELECT count(*) FROM reports WHERE status_id IN (1, 2)) AS open_reports,
               (SELECT count(*) FROM bans) AS bans
    """
    ).fetchone()
    statuses = conn.execute(
        """SELECT s.id, s.name, count(r.id) AS count FROM report_statuses s
        LEFT JOIN reports r ON r.status_id = s.id GROUP BY s.id, s.name ORDER BY s.id"""
    ).fetchall()
    reasons = conn.execute(
        """SELECT s.id, s.name, count(r.id) AS count FROM report_reasons s
        LEFT JOIN reports r ON r.reason_id = s.id GROUP BY s.id, s.name ORDER BY s.id"""
    ).fetchall()
    data = {
        "source": node,
        "counts": counts,
        "by_status": statuses,
        "by_reason": reasons,
    }
    counts["matches"] = conn.execute(
        "SELECT count(*) AS n FROM global.matches"
        if node == "central"
        else "SELECT count(*) AS n FROM matches"
    ).fetchone()["n"]
    if node != "central":
        data["top_players"] = conn.execute(
            """SELECT p.id, p.nickname, sum(s.score)::bigint AS score
            FROM players p JOIN player_match_stats s ON s.player_id = p.id
            GROUP BY p.id, p.nickname ORDER BY sum(s.score) DESC, p.id LIMIT 20"""
        ).fetchall()
        for row in data["top_players"]:
            row["score"] = str(row["score"])
    data["received_at"] = datetime.now(timezone.utc)
    return data
