-- Сценарий начинается с пустой очереди исполнителей. ROLLBACK в конце
-- восстановит и модераторов стенда, и назначения затронутых жалоб.
UPDATE workers SET status_id = 2 WHERE status_id = 1;

INSERT INTO servers (id, status_id, name, host, port)
VALUES (:server_id_start, 1, '__schema_test', '__schema_test', 27015);
INSERT INTO matches (id, status_id, server_id)
VALUES (:big_id_start, 1, :server_id_start);
INSERT INTO player_match_stats
    (id, match_id, player_id, result_id, kills, deaths, assists, score)
VALUES (:big_id_start, :big_id_start, -1001, 1, 1, 0, 0, 100),
       (:big_id_start + 1, :big_id_start, -1002, 2, 0, 1, 0, 0),
       (:big_id_start + 2, :big_id_start, -1003, 1, 0, 0, 1, 10);

-- Нет исполнителей: жалоба сохраняется в очереди.
INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
VALUES (:big_id_start, :big_id_start, -1001, -1002, 1, 'test');
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports WHERE comment = 'test' AND status_id = 1 AND worker_id IS NULL) THEN
        RAISE EXCEPTION 'Жалоба без модератора должна ждать';
    END IF;
END $$;

-- Активация модератора назначает ожидающие жалобы.
INSERT INTO workers (id, status_id, host, port, model_name, model_version)
VALUES (:server_id_start, 1, '__schema_test', 8080, 'test', '1');
INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
VALUES (:big_id_start + 1, :big_id_start, -1003, -1002, 1, 'test_other');
DO $$ BEGIN
    IF (SELECT count(DISTINCT worker_id) FROM reports WHERE reported_player_id = -1002) <> 1
       OR EXISTS (SELECT FROM reports WHERE reported_player_id = -1002 AND worker_id IS NULL) THEN
        RAISE EXCEPTION 'Жалобы одного игрока должны получить одного исполнителя';
    END IF;
END $$;

-- Нельзя пожаловаться без участия в матче.
SELECT pg_temp.expect_constraint_error(
    format('INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
            VALUES (%s, %s, -1004, -1002, 1, %L)', :big_id_start + 2, :big_id_start, 'missing'), '23514');
SELECT pg_temp.expect_constraint_error(
    $$DELETE FROM player_match_stats WHERE player_id = -1001$$, '23514');
SELECT pg_temp.expect_constraint_error(
    $$UPDATE player_match_stats SET player_id = -1004 WHERE player_id = -1001$$, '23514');
SELECT pg_temp.expect_constraint_error(
    $$UPDATE reports SET status_id = 4 WHERE comment = 'test'$$, '23514');

UPDATE reports SET status_id = 2 WHERE reported_player_id = -1002;
-- Отключение возвращает в NEW и очищает исполнителя, если других нет.
UPDATE workers SET status_id = 2 WHERE host = '__schema_test';
DO $$ BEGIN
    IF EXISTS (SELECT FROM reports WHERE reported_player_id = -1002
               AND (worker_id IS NOT NULL OR status_id <> 1)) THEN
        RAISE EXCEPTION 'Отключённый модератор не должен оставаться исполнителем';
    END IF;
END $$;
INSERT INTO workers (id, status_id, host, port, model_name, model_version)
VALUES (:server_id_start + 1, 1, '__schema_test_2', 8080, 'test', '2');
UPDATE reports SET status_id = 2 WHERE reported_player_id = -1002;
-- Новый игрок направляется на наименее загруженного модератора.
INSERT INTO workers (id, status_id, host, port, model_name, model_version)
VALUES (:server_id_start + 2, 1, '__schema_test_3', 8080, 'test', '3');
INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
VALUES (:big_id_start + 10, :big_id_start, -1002, -1001, 1, 'test_rejected');
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports r JOIN workers w ON w.id = r.worker_id
                   WHERE r.comment = 'test_rejected' AND w.host = '__schema_test_3') THEN
        RAISE EXCEPTION 'Не выбран наименее загруженный модератор';
    END IF;
END $$;
UPDATE reports SET status_id = 2 WHERE comment = 'test_rejected';
UPDATE reports SET status_id = 3 WHERE comment = 'test_rejected';
SELECT pg_temp.expect_constraint_error(
    $$UPDATE reports SET status_id = 1 WHERE comment = 'test_rejected'$$, '23514');
INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
VALUES (:big_id_start + 11, :big_id_start, -1003, -1001, 1, 'test_reassign');
UPDATE reports SET status_id = 2 WHERE comment = 'test_reassign';
UPDATE workers SET status_id = 2 WHERE host = '__schema_test_3';
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports r JOIN workers w ON w.id = r.worker_id
                   WHERE r.comment = 'test_reassign' AND r.status_id = 1
                         AND w.host = '__schema_test_2') THEN
        RAISE EXCEPTION 'Жалоба не передана другому активному модератору';
    END IF;
END $$;

UPDATE reports SET status_id = 4 WHERE comment = 'test';
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports WHERE comment = 'test_other' AND status_id = 5 AND resolved_at IS NOT NULL) THEN
        RAISE EXCEPTION 'Решение BANNED должно закрыть остальные жалобы';
    END IF;
    IF EXISTS (SELECT FROM bans WHERE player_id = -1002) THEN
        RAISE EXCEPTION 'Региональный BANNED не должен создавать игровой бан';
    END IF;
END $$;
SELECT pg_temp.expect_constraint_error(
    $$DELETE FROM reports WHERE comment = 'test'$$, '23514');
SELECT pg_temp.expect_constraint_error(
    $$UPDATE reports SET comment = 'changed' WHERE comment = 'test_other'$$, '23514');

-- Новый автор после BANNED получает AUTO_CLOSED без исполнителя.
INSERT INTO player_match_stats
    (id, match_id, player_id, result_id, kills, deaths, assists, score)
VALUES (:big_id_start + 3, :big_id_start, -1004, 1, 0, 0, 0, 0);
INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
VALUES (:big_id_start + 2, :big_id_start, -1004, -1002, 1, 'test_late');
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports WHERE comment = 'test_late' AND status_id = 5 AND worker_id IS NULL) THEN
        RAISE EXCEPTION 'Жалоба после BANNED должна автоматически закрываться';
    END IF;
END $$;

-- У обычной роли нет права снимать бан/отменять решение.
CREATE ROLE game_schema_test_actor NOLOGIN;
GRANT USAGE ON SCHEMA public TO game_schema_test_actor;
GRANT SELECT ON reports, workers, bans TO game_schema_test_actor;
GRANT UPDATE ON reports TO game_schema_test_actor;
SET LOCAL ROLE game_schema_test_actor;
DO $$ BEGIN
    BEGIN
        UPDATE reports SET status_id = 6 WHERE comment = 'test';
        RAISE EXCEPTION 'Обычная роль смогла отменить блокировку';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END $$;
RESET ROLE;

-- Служебный оператор отменяет BANNED, не меняя время решения.
CREATE TEMP TABLE old_resolution AS SELECT resolved_at FROM reports WHERE comment = 'test';
UPDATE reports SET status_id = 6 WHERE comment = 'test';
DO $$ BEGIN
    IF (SELECT resolved_at FROM reports WHERE comment = 'test') IS DISTINCT FROM
       (SELECT resolved_at FROM old_resolution) THEN
        RAISE EXCEPTION 'Отмена не должна менять время первоначального решения';
    END IF;
END $$;

-- Доставка бана в replica-режиме тоже закрывает жалобу.
INSERT INTO reports (id, match_id, reporter_id, reported_player_id, reason_id, comment)
VALUES (:big_id_start + 3, :big_id_start, -1001, -1003, 1, 'test_delivery');
SET LOCAL session_replication_role = replica;
SELECT pg_temp.expect_constraint_error(
    $$INSERT INTO bans (player_id, reason) VALUES (-1999, 'missing player')$$, '23503');
INSERT INTO bans (player_id, reason) VALUES (-1003, 'test');
SET LOCAL session_replication_role = origin;
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports WHERE comment = 'test_delivery' AND status_id = 5) THEN
        RAISE EXCEPTION 'Доставка BANS должна закрывать жалобы даже в replica-режиме';
    END IF;
END $$;
DELETE FROM bans WHERE player_id = -1003;
DO $$ BEGIN
    IF NOT EXISTS (SELECT FROM reports WHERE comment = 'test_delivery' AND status_id = 5) THEN
        RAISE EXCEPTION 'Снятие бана не должно открывать AUTO_CLOSED';
    END IF;
END $$;
SELECT pg_temp.expect_constraint_error(
    $$TRUNCATE reports$$, '23514');
SELECT pg_temp.expect_constraint_error(
    format('UPDATE servers SET region_id = %s WHERE name = %L',
           CASE WHEN :region_id = 1 THEN 2 ELSE 1 END, '__schema_test'), '23514');
SELECT pg_temp.expect_constraint_error(
    $$UPDATE player_match_stats SET kills = -1 WHERE player_id = -1001$$, '23514');
DO $$ BEGIN
    IF EXISTS (SELECT FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'bans' AND column_name = 'report_id') THEN
        RAISE EXCEPTION 'В региональной BANS не должно быть report_id';
    END IF;
END $$;
ROLLBACK;
