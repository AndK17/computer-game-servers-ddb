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
WHERE w.host ~ ('^mod-0[1-9]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW source_workers AS
SELECT * FROM source_eu.workers UNION ALL
SELECT * FROM source_as.workers UNION ALL
SELECT * FROM source_us.workers;

CREATE TEMP VIEW demo_source_workers AS
SELECT w.* FROM source_workers w JOIN regions r ON r.id = w.region_id
WHERE w.host ~ ('^mod-0[1-9]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW source_reports AS
SELECT * FROM source_eu.reports UNION ALL
SELECT * FROM source_as.reports UNION ALL
SELECT * FROM source_us.reports;

CREATE TEMP VIEW demo_source_reports AS
SELECT r.* FROM source_reports r JOIN demo_players p ON p.id = r.reporter_id;

DO $$
DECLARE bad_id bigint;
BEGIN
    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               GROUP BY r.id HAVING count(p.id) <> CASE r.id WHEN 1 THEN 3340 ELSE 3330 END)
       OR EXISTS (SELECT FROM regions r LEFT JOIN demo_workers w ON w.region_id = r.id
                  GROUP BY r.id HAVING count(w.id) <> 9)
       OR EXISTS (SELECT FROM regions r LEFT JOIN demo_reports d ON d.region_id = r.id
                  GROUP BY r.id HAVING count(d.id) <> CASE r.id WHEN 3 THEN 277 ELSE 278 END) THEN
        RAISE EXCEPTION 'В ЦО ожидалось 10000 игроков, 27 модераторов и 833 жалобы с заданным распределением по регионам';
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
               LEFT JOIN bans b ON b.player_id = p.id GROUP BY r.id HAVING count(b.player_id) <> 27)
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
       (SELECT count(*) FROM demo_workers w WHERE w.region_id = r.id) AS workers,
       (SELECT count(*) FROM demo_reports d WHERE d.region_id = r.id) AS reports,
       (SELECT count(*) FROM bans b JOIN demo_players p ON p.id = b.player_id WHERE p.region_id = r.id) AS bans
FROM regions r ORDER BY r.id;
ROLLBACK;
