from datetime import datetime, timezone
from typing import Literal

from psycopg import Connection

CentralReportName = Literal[
    "leaderboard",
    "regional-activity",
    "moderation-decisions",
    "worker-workload",
    "report-reasons-by-region",
]

CENTRAL_REPORTS: dict[CentralReportName, str] = {
    "leaderboard": """
        SELECT player_id, SUM(score)::text AS total_score
        FROM global.player_match_stats
        GROUP BY player_id
        ORDER BY SUM(score) DESC, player_id
        LIMIT 20
    """,
    "regional-activity": """
        SELECT region_id,
               COUNT(DISTINCT match_id) AS matches_with_players,
               COUNT(DISTINCT player_id) AS players,
               COUNT(*) AS participations,
               ROUND(AVG(score), 2)::text AS average_score
        FROM global.player_match_stats
        GROUP BY region_id
        ORDER BY region_id
    """,
    "moderation-decisions": """
        SELECT region_id, worker_id,
               COUNT(*) FILTER (WHERE status_id = 3) AS rejected,
               COUNT(*) FILTER (WHERE status_id = 4) AS ban_decisions,
               COUNT(*) FILTER (WHERE status_id = 6) AS revoked_decisions
        FROM public.reports
        WHERE status_id IN (3, 4, 6)
        GROUP BY region_id, worker_id
        ORDER BY region_id, worker_id
    """,
    "worker-workload": """
        SELECT w.region_id, w.id AS worker_id, w.model_name,
               COUNT(r.id) AS open_reports
        FROM public.workers w
        LEFT JOIN public.reports r
            ON r.worker_id = w.id AND r.status_id IN (1, 2)
        GROUP BY w.region_id, w.id, w.model_name
        ORDER BY open_reports DESC, w.id
    """,
    "report-reasons-by-region": """
        SELECT r.region_id, rr.id AS reason_id, rr.name AS reason,
               COUNT(*) AS reports_count
        FROM public.reports r
        JOIN public.report_reasons rr ON rr.id = r.reason_id
        GROUP BY r.region_id, rr.id, rr.name
        ORDER BY r.region_id, reports_count DESC, rr.id
    """,
}


def central_report(conn: Connection, name: CentralReportName) -> list[dict]:
    return conn.execute(CENTRAL_REPORTS[name]).fetchall()


def banned_participants(conn: Connection) -> list[dict]:
    return conn.execute(
        """
        SELECT p.id AS player_id, p.nickname, b.reason AS ban_reason,
               COUNT(*) AS matches_played
        FROM public.player_match_stats s
        JOIN public.players p ON p.id = s.player_id
        JOIN public.bans b ON b.player_id = p.id
        GROUP BY p.id, p.nickname, b.reason
        ORDER BY matches_played DESC, p.id
        """
    ).fetchall()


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
