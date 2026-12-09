-- Запускать через psql на ЦО после консолидации демонстрационных данных.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ;
CREATE TEMP VIEW demo_players AS
SELECT p.*, r.id AS region_id
FROM players p JOIN regions r ON p.email LIKE '%@' || lower(r.code) || '.arena.example';

CREATE TEMP VIEW demo_reports AS
SELECT r.* FROM reports r JOIN demo_players p ON p.id = r.reporter_id;

CREATE TEMP VIEW demo_workers AS
SELECT w.* FROM workers w JOIN regions r ON r.id = w.region_id
WHERE w.host ~ ('^mod-0[1-3]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW source_workers AS
SELECT * FROM source_eu.workers UNION ALL
SELECT * FROM source_as.workers UNION ALL
SELECT * FROM source_us.workers;

CREATE TEMP VIEW demo_source_workers AS
SELECT w.* FROM source_workers w JOIN regions r ON r.id = w.region_id
WHERE w.host ~ ('^mod-0[1-3]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW source_reports AS
SELECT * FROM source_eu.reports UNION ALL
SELECT * FROM source_as.reports UNION ALL
SELECT * FROM source_us.reports;

CREATE TEMP VIEW demo_source_reports AS
SELECT r.* FROM source_reports r JOIN demo_players p ON p.id = r.reporter_id;

CREATE TEMP VIEW demo_matches AS
SELECT m.* FROM global.matches m JOIN regions r ON r.id = m.region_id
WHERE m.server_id BETWEEN r.id * 10000000 + 9000001 AND r.id * 10000000 + 9000003;

CREATE TEMP VIEW demo_stats AS
SELECT s.* FROM global.player_match_stats s
JOIN demo_matches m ON (m.id, m.region_id) = (s.match_id, s.region_id);

DO $$
DECLARE bad_id bigint;
BEGIN
    IF (SELECT count(*) FROM demo_matches) <> 300
       OR EXISTS (SELECT FROM regions r LEFT JOIN demo_matches m ON m.region_id = r.id
                  GROUP BY r.id HAVING count(m.id) <> 100)
       OR (SELECT count(*) FROM demo_stats) <> 18000 THEN
        RAISE EXCEPTION 'В ЦО ожидалось 300 демонстрационных матчей (по 100 на регион) и 18000 участий';
    END IF;

    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               GROUP BY r.id HAVING count(p.id) <> 120)
       OR EXISTS (SELECT FROM regions r LEFT JOIN demo_workers w ON w.region_id = r.id
                  GROUP BY r.id HAVING count(w.id) <> 3)
       OR EXISTS (SELECT FROM regions r LEFT JOIN demo_reports d ON d.region_id = r.id
                  GROUP BY r.id HAVING count(d.id) <> 10) THEN
        RAISE EXCEPTION 'В ЦО ожидалось по 120 игроков, три модератора и десять жалоб на каждый регион';
    END IF;

    SELECT coalesce(c.id, s.id) INTO bad_id
    FROM demo_workers c FULL JOIN demo_source_workers s USING (id)
    WHERE (c.id, c.region_id, c.status_id, c.host, c.port, c.model_name, c.model_version)
          IS DISTINCT FROM (s.id, s.region_id, s.status_id, s.host, s.port, s.model_name, s.model_version)
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Копия модератора % отличается от исходной записи', bad_id; END IF;

    SELECT coalesce(c.id, s.id) INTO bad_id
    FROM demo_reports c FULL JOIN demo_source_reports s USING (id)
    WHERE (c.id, c.region_id, c.reporter_id, c.reported_player_id, c.status_id,
           c.worker_id, c.reason_id, c.created_at, c.resolved_at, c.comment)
          IS DISTINCT FROM
          (s.id, s.region_id, s.reporter_id, s.reported_player_id, s.status_id,
           s.worker_id, s.reason_id, s.created_at, s.resolved_at, s.comment)
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Копия жалобы % отличается от исходной записи', bad_id; END IF;

    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               LEFT JOIN bans b ON b.player_id = p.id GROUP BY r.id HAVING count(b.player_id) <> 1)
       OR EXISTS (SELECT FROM bans b JOIN demo_players p ON p.id = b.player_id
                  LEFT JOIN demo_reports r ON r.id = b.report_id
                  LEFT JOIN report_reasons reason ON reason.id = r.reason_id
                  WHERE r.status_id IS DISTINCT FROM 4 OR r.reported_player_id IS DISTINCT FROM b.player_id
                     OR b.reason IS DISTINCT FROM reason.description OR b.created_at < r.resolved_at)
       OR EXISTS (SELECT FROM demo_reports r LEFT JOIN bans b ON b.report_id = r.id
                  WHERE r.status_id = 4 AND b.report_id IS NULL) THEN
        RAISE EXCEPTION 'Центральный бан расходится с жалобой-основанием';
    END IF;
END
$$;

SELECT r.code,
       (SELECT count(*) FROM demo_players p WHERE p.region_id = r.id) AS players,
       (SELECT count(*) FROM demo_matches m WHERE m.region_id = r.id) AS matches,
       (SELECT count(*) FROM demo_stats s WHERE s.region_id = r.id) AS participations,
       (SELECT count(*) FROM demo_workers w WHERE w.region_id = r.id) AS workers,
       (SELECT count(*) FROM demo_reports d WHERE d.region_id = r.id) AS reports,
       (SELECT count(*) FROM bans b JOIN demo_players p ON p.id = b.player_id WHERE p.region_id = r.id) AS bans
FROM regions r ORDER BY r.id;
ROLLBACK;
