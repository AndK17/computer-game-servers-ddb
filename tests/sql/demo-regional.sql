-- Запускать через psql после консолидации и доставки банов на региональные узлы.
\set ON_ERROR_STOP on
BEGIN ISOLATION LEVEL REPEATABLE READ;
CREATE TEMP VIEW demo_servers AS
SELECT s.*
FROM servers s JOIN regions r ON r.id = s.region_id
WHERE s.host ~ ('^br-(0[1-9]|1[0-2])\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW demo_players AS
SELECT p.*, r.id AS region_id
FROM players p JOIN regions r ON p.email LIKE '%@' || lower(r.code) || '.arena.example';

CREATE TEMP VIEW demo_workers AS
SELECT w.* FROM workers w JOIN regions r ON r.id = w.region_id
WHERE w.host ~ ('^mod-0[1-9]\.' || lower(r.code) || '\.arena\.example$');

CREATE TEMP VIEW demo_matches AS
SELECT m.* FROM matches m JOIN demo_servers s ON s.id = m.server_id;

CREATE TEMP VIEW demo_stats AS
SELECT s.*, m.started_at, m.finished_at, score - kills * 100 AS placement_score
FROM player_match_stats s JOIN demo_matches m ON m.id = s.match_id;

CREATE TEMP VIEW demo_reports AS
SELECT r.*, m.finished_at
FROM reports r JOIN demo_matches m ON m.id = r.match_id;

DO $$
DECLARE
    bad_id bigint;
    local_region smallint;
    expected_status_counts bigint[];
BEGIN
    SELECT min(region_id) INTO local_region FROM demo_servers;
    expected_status_counts := CASE local_region
        WHEN 3 THEN ARRAY[83, 56, 84, 27, 27]
        ELSE ARRAY[84, 56, 84, 27, 27]
    END;
    IF (SELECT count(*) FROM demo_servers WHERE status_id = 1) <> 12
       OR (SELECT count(DISTINCT region_id) FROM demo_servers) <> 1
       OR (SELECT count(*) FROM demo_workers) <> 9
       OR (SELECT count(*) FROM demo_workers WHERE status_id = 1) <> 8 THEN
        RAISE EXCEPTION 'Ожидалось 12 серверов и 9 модераторов, из них 8 активных';
    END IF;

    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               GROUP BY r.id HAVING count(p.id) <> CASE r.id WHEN 1 THEN 3340 ELSE 3330 END)
       OR EXISTS (SELECT FROM demo_players p WHERE p.region_id = local_region
                     AND NOT EXISTS (SELECT FROM demo_stats s WHERE s.player_id = p.id)) THEN
        RAISE EXCEPTION 'Ожидалось 10000 реплицированных игроков и участие всех местных игроков в матчах';
    END IF;

    IF (SELECT count(*) FROM demo_matches) <> (CASE local_region WHEN 1 THEN 334 ELSE 333 END)
       OR (SELECT count(DISTINCT server_id) FROM demo_matches) <> 12 THEN
        RAISE EXCEPTION 'Ожидалось 334 матча в EU или 333 матча в AS/US на 12 серверах';
    END IF;

    SELECT id INTO bad_id FROM demo_matches
    WHERE status_id <> 3 OR started_at IS NULL OR finished_at IS NULL
       OR started_at >= finished_at OR finished_at > clock_timestamp() LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверный статус или время матча %', bad_id; END IF;

    -- В одиночном матче победитель выживает, остальные выбывают по одному разу.
    SELECT m.id INTO bad_id FROM demo_matches m LEFT JOIN demo_stats s ON s.match_id = m.id
    GROUP BY m.id HAVING count(DISTINCT s.player_id) <> 60
       OR count(*) FILTER (WHERE result_id = 1 AND deaths = 0 AND kills >= 1) <> 1
       OR count(*) FILTER (WHERE result_id = 2 AND deaths = 1) <> 59
       OR sum(kills) > sum(deaths) OR sum(kills) <> 59
       OR count(*) FILTER (WHERE result_id = 1 AND deaths <> 0) <> 0
       OR sum(assists) NOT BETWEEN 1 AND 58
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверный состав лобби или боевая статистика матча %', bad_id; END IF;

    -- Место определяется по очкам за выживание: 12 * (60 - место).
    SELECT match_id INTO bad_id FROM demo_stats GROUP BY match_id, placement_score
    HAVING count(*) <> 1 OR placement_score NOT BETWEEN 0 AND 708 OR placement_score % 12 <> 0
       OR bool_or((result_id = 1) <> (placement_score = 708))
       OR bool_or(kills + assists > placement_score / 12)
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверное место или статистика выбывания в матче %', bad_id; END IF;

    SELECT s.player_id INTO bad_id
    FROM demo_stats s LEFT JOIN demo_players p ON p.id = s.player_id AND p.region_id = s.region_id
    WHERE p.id IS NULL OR p.created_at > s.started_at OR p.deleted_at <= s.finished_at
       OR EXISTS (SELECT FROM bans b WHERE b.player_id = s.player_id AND b.created_at < s.finished_at)
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Участник % недоступен для этого матча', bad_id; END IF;

    SELECT id INTO bad_id FROM (
        SELECT id, started_at,
               max(finished_at) OVER (PARTITION BY server_id ORDER BY started_at, id
                   ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS previous_finish
        FROM demo_matches
    ) schedule WHERE started_at < previous_finish LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Конфликт расписания сервера в матче %', bad_id; END IF;

    SELECT match_id INTO bad_id FROM (
        SELECT match_id, started_at,
               max(finished_at) OVER (PARTITION BY player_id ORDER BY started_at, match_id
                   ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS previous_finish
        FROM demo_stats
    ) schedule WHERE started_at < previous_finish LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Конфликт расписания участника в матче %', bad_id; END IF;

    IF (SELECT array_agg(status_count ORDER BY status_id) FROM (
            SELECT status_id, count(*) AS status_count FROM demo_reports GROUP BY status_id
        ) statuses) IS DISTINCT FROM expected_status_counts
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
       OR reporter.id IS NULL OR accused.id IS NULL
    LIMIT 1;
    IF FOUND THEN RAISE EXCEPTION 'Неверные участники, назначение, статус или время жалобы %', bad_id; END IF;

    IF EXISTS (SELECT FROM regions r LEFT JOIN demo_players p ON p.region_id = r.id
               LEFT JOIN bans b ON b.player_id = p.id GROUP BY r.id HAVING count(b.player_id) <> 27)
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
