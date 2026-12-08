-- Запускать через psql после консолидации и доставки банов на региональные узлы.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ;
CREATE TEMP VIEW demo_servers AS
SELECT s.*
FROM servers s JOIN regions r ON r.id = s.region_id
WHERE s.host ~ ('^br-0[1-3]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW demo_players AS
SELECT p.*, r.id AS region_id
FROM players p JOIN regions r ON p.email LIKE '%@' || lower(r.code) || '.arena.example';

CREATE TEMP VIEW demo_workers AS
SELECT w.* FROM workers w JOIN regions r ON r.id = w.region_id
WHERE w.host ~ ('^mod-0[1-3]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW demo_matches AS
SELECT m.* FROM matches m JOIN demo_servers s ON s.id = m.server_id;

CREATE TEMP VIEW demo_stats AS
SELECT s.*, m.started_at, m.finished_at, score - kills * 100 - assists * 45 AS placement_score
FROM player_match_stats s JOIN demo_matches m ON m.id = s.match_id;

CREATE TEMP VIEW demo_reports AS
SELECT r.*, m.finished_at
FROM reports r JOIN demo_matches m ON m.id = r.match_id;

DO $$
DECLARE bad_id bigint;
BEGIN
    IF (SELECT count(*) FROM demo_servers WHERE status_id = 1) <> 3
       OR (SELECT count(DISTINCT region_id) FROM demo_servers) <> 1
       OR (SELECT count(*) FROM demo_workers) <> 3
       OR (SELECT count(*) FROM demo_workers WHERE status_id = 1) <> 2 THEN
        RAISE EXCEPTION 'Ожидалось три сервера и три модератора, из них два активных';
    END IF;

    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               GROUP BY r.id HAVING count(p.id) <> 120)
       OR (SELECT count(DISTINCT player_id) FROM demo_stats) <> 120 THEN
        RAISE EXCEPTION 'Ожидалось по 120 реплицированных игроков из каждого региона и 120 участников местных матчей';
    END IF;

    IF (SELECT count(*) FROM demo_matches) <> 12
       OR (SELECT count(DISTINCT server_id) FROM demo_matches) <> 3 THEN
        RAISE EXCEPTION 'Ожидалось 12 демонстрационных матчей на трёх серверах';
    END IF;

    SELECT id INTO bad_id FROM demo_matches
    WHERE status_id <> 3 OR started_at IS NULL OR finished_at IS NULL
       OR started_at >= finished_at OR finished_at > clock_timestamp() LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверный статус или время матча %', bad_id; END IF;

    -- В матче 60 игроков, в победившей команде трое. Респауны позволяют
    -- игроку умереть повторно. На убийство в тройке приходится до двух ассистов.
    SELECT m.id INTO bad_id FROM demo_matches m LEFT JOIN demo_stats s ON s.match_id = m.id
    GROUP BY m.id HAVING count(DISTINCT s.player_id) <> 60
       OR count(*) FILTER (WHERE result_id = 1) <> 3
       OR count(*) FILTER (WHERE result_id = 2 AND deaths >= 1) <> 57
       OR sum(kills) NOT BETWEEN 57 AND 62 OR sum(kills) <> sum(deaths) OR sum(assists) > 2 * sum(kills)
       OR min(least(kills, deaths, assists, score)) < 0 LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверный состав лобби или боевая статистика матча %', bad_id; END IF;

    -- Генератор начисляет 12 * (21 - место) очков каждому игроку тройки.
    -- По этим очкам проверяем все 20 троек, поскольку отдельного поля команды нет.
    SELECT match_id INTO bad_id FROM demo_stats GROUP BY match_id, placement_score
    HAVING count(*) <> 3 OR placement_score NOT BETWEEN 12 AND 240 OR placement_score % 12 <> 0
       OR bool_or((result_id = 1) <> (placement_score = 240)) LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверное место или размер команды в матче %', bad_id; END IF;

    SELECT s.player_id INTO bad_id
    FROM demo_stats s LEFT JOIN demo_players p ON p.id = s.player_id AND p.region_id = s.region_id
    WHERE p.id IS NULL OR p.created_at > s.started_at OR p.deleted_at <= s.finished_at
       OR EXISTS (SELECT FROM bans b WHERE b.player_id = s.player_id AND b.created_at < s.finished_at)
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Участник % недоступен для этого матча', bad_id; END IF;

    SELECT a.id INTO bad_id FROM demo_matches a JOIN demo_matches b
      ON a.id < b.id AND a.started_at < b.finished_at AND b.started_at < a.finished_at
    WHERE a.server_id = b.server_id OR EXISTS (
        SELECT FROM demo_stats x JOIN demo_stats y USING (player_id)
        WHERE x.match_id = a.id AND y.match_id = b.id
    ) LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Конфликт расписания сервера или участников матча %', bad_id; END IF;

    IF (SELECT array_agg(status_count ORDER BY status_id) FROM (
            SELECT status_id, count(*) AS status_count FROM demo_reports GROUP BY status_id
        ) statuses) IS DISTINCT FROM ARRAY[3, 2, 3, 1, 1]::bigint[]
       OR (SELECT array_agg(DISTINCT status_id ORDER BY status_id) FROM demo_reports)
           IS DISTINCT FROM ARRAY[1, 2, 3, 4, 5]::smallint[] THEN
        RAISE EXCEPTION 'Демонстрационные жалобы имеют неожиданные статусы';
    END IF;

    SELECT r.id INTO bad_id FROM demo_reports r
    LEFT JOIN public.workers w ON w.id = r.worker_id AND w.region_id = r.region_id
    LEFT JOIN demo_stats reporter ON reporter.match_id = r.match_id AND reporter.player_id = r.reporter_id
    LEFT JOIN demo_stats accused ON accused.match_id = r.match_id AND accused.player_id = r.reported_player_id
    WHERE r.reporter_id = r.reported_player_id OR r.created_at < r.finished_at
       OR r.created_at > clock_timestamp() OR r.resolved_at > clock_timestamp() OR r.resolved_at < r.created_at
       OR ((r.status_id IN (3, 4, 5, 6)) <> (r.resolved_at IS NOT NULL))
       OR trim(r.comment) = ''
       OR (r.status_id IN (1, 2) AND w.status_id IS DISTINCT FROM 1)
       OR (r.status_id IN (3, 4) AND w.id IS NULL)
       OR reporter.id IS NULL OR accused.id IS NULL OR reporter.placement_score = accused.placement_score
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверные участники, назначение, статус или время жалобы %', bad_id; END IF;

    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               LEFT JOIN bans b ON b.player_id = p.id GROUP BY r.id HAVING count(b.player_id) <> 1)
       OR EXISTS (SELECT FROM demo_reports r JOIN report_reasons reason ON reason.id = r.reason_id
                  LEFT JOIN bans b ON b.player_id = r.reported_player_id
                  WHERE r.status_id = 4 AND (b.reason IS DISTINCT FROM reason.description OR b.created_at < r.resolved_at))
       OR EXISTS (SELECT FROM demo_reports r WHERE r.status_id = 5 AND NOT EXISTS (
                      SELECT FROM demo_reports decision WHERE decision.status_id = 4
                      AND decision.reported_player_id = r.reported_player_id AND decision.resolved_at <= r.resolved_at
                  )) THEN
        RAISE EXCEPTION 'Бан, его основание или автоматически закрытая жалоба не совпали с ожидаемыми';
    END IF;
END
$$;

SELECT count(DISTINCT match_id) AS matches, count(*) AS participations,
       count(DISTINCT player_id) AS players, sum(kills) AS kills, sum(deaths) AS deaths,
       sum(assists) AS assists, max(kills) AS most_kills,
       round(100.0 * count(*) FILTER (WHERE kills = 0) / count(*), 1) AS zero_kill_pct,
       (SELECT count(*) FROM demo_reports) AS reports
FROM demo_stats;
ROLLBACK;
