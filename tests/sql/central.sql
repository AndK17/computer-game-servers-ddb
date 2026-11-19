INSERT INTO workers (id, region_id, status_id, host, port, model_name, model_version)
VALUES (10000001, 1, 1, '__schema_test', 8080, 'test', '1');
INSERT INTO reports
    (id, region_id, reporter_id, reported_player_id, status_id, worker_id,
     reason_id, resolved_at, comment)
VALUES (1000000000000001, 1, -1001, -1002, 4, 10000001, 1, now(), 'test');
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM bans WHERE player_id = -1002 AND report_id = 1000000000000001) THEN
        RAISE EXCEPTION 'Центральный триггер не создал бан';
    END IF;
END $$;
-- Ещё одно региональное решение не создаёт второй бан.
INSERT INTO reports
    (id, region_id, reporter_id, reported_player_id, status_id, worker_id,
     reason_id, resolved_at, comment)
VALUES (1000000000000002, 1, -1003, -1002, 4, 10000001, 1, now(), 'test_second');
SELECT pg_temp.expect_constraint_error(
    $$INSERT INTO bans (player_id, report_id, reason)
      VALUES (-1001, 1000000000000002, 'manual')$$, '42501');
SELECT pg_temp.expect_constraint_error(
    $$UPDATE bans SET player_id = -1001 WHERE player_id = -1002$$, '23514');
SELECT pg_temp.expect_constraint_error(
    $$UPDATE reports SET resolved_at = NULL WHERE comment = 'test'$$, '23514');
-- У обычной роли нет права снимать бан/отменять решение.
CREATE ROLE game_schema_test_actor NOLOGIN;
GRANT USAGE ON SCHEMA public TO game_schema_test_actor;
GRANT SELECT, DELETE ON bans TO game_schema_test_actor;
SET LOCAL ROLE game_schema_test_actor;
DO $$ BEGIN
    BEGIN
        DELETE FROM bans WHERE player_id = -1002;
        RAISE EXCEPTION 'Обычная роль смогла отменить блокировку';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END $$;
RESET ROLE;

-- Оператор уже отменил решения в регионах (сама сеть тестом не реализуется).
-- В ЦО до следующей консолидации копии ещё имеют BANNED.
DELETE FROM bans WHERE player_id = -1002;
UPDATE reports SET status_id = 4 WHERE reported_player_id = -1002;
DO $$ BEGIN
    IF EXISTS (SELECT FROM bans WHERE player_id = -1002) THEN
        RAISE EXCEPTION 'Повторная доставка BANNED заново создала снятый бан';
    END IF;
END $$;
-- Затем консолидация приносит отменённые решения; повтор тоже допустим.
UPDATE reports SET status_id = 6 WHERE reported_player_id = -1002;
UPDATE reports SET status_id = 6 WHERE reported_player_id = -1002;
DO $$ BEGIN
    IF EXISTS (SELECT FROM bans WHERE player_id = -1002) THEN
        RAISE EXCEPTION 'Повтор доставки отменённого решения создал бан';
    END IF;
END $$;
-- Ранее неизвестное решение после снятия действительно создаёт новый бан.
INSERT INTO reports
    (id, region_id, reporter_id, reported_player_id, status_id, worker_id,
     reason_id, resolved_at, comment)
VALUES (1000000000000003, 1, -1004, -1002, 4, 10000001, 1, now(), 'test_late');
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM bans WHERE player_id = -1002 AND report_id = 1000000000000003) THEN
        RAISE EXCEPTION 'Новое решение после снятия должно создать бан';
    END IF;
    IF EXISTS (SELECT FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'reports' AND column_name = 'match_id')
       OR to_regclass('public.matches') IS NOT NULL THEN
        RAISE EXCEPTION 'В ЦО не должно быть MATCHES и REPORTS.match_id';
    END IF;
    IF NOT EXISTS (SELECT FROM information_schema.columns
                   WHERE table_schema = 'public' AND table_name = 'players'
                         AND column_name = 'id' AND is_identity = 'YES') THEN
        RAISE EXCEPTION 'В ЦО должен быть генератор ID игроков';
    END IF;
END $$;
ROLLBACK;
