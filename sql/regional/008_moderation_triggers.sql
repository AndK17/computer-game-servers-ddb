-- REPORT_STATUSES: NEW=1, IN_REVIEW=2, REJECTED=3, BANNED=4,
-- AUTO_CLOSED=5, UNBANNED=6. WORKER_STATUSES: ACTIVE=1, DISABLED=2.

-- Возвращает ID активного модератора или NULL. p_player — обвиняемый,
-- p_exclude — жалоба, которую не нужно учитывать при подсчёте нагрузки.
CREATE OR REPLACE FUNCTION report_worker(p_player integer, p_exclude bigint) RETURNS integer
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE chosen integer;
BEGIN
    -- Сначала сохранить общего активного исполнителя жалоб на этого игрока.
    SELECT r.worker_id INTO chosen
    FROM reports r JOIN workers w ON w.id = r.worker_id
    WHERE r.reported_player_id = p_player AND r.id <> p_exclude
      AND r.status_id IN (1, 2) AND w.status_id = 1
    ORDER BY r.created_at, r.id LIMIT 1;
    IF chosen IS NOT NULL THEN RETURN chosen; END IF;

    SELECT w.id INTO chosen FROM workers w
    LEFT JOIN reports r ON r.worker_id = w.id AND r.status_id IN (1, 2)
                         AND r.id <> p_exclude
    WHERE w.status_id = 1
    GROUP BY w.id ORDER BY count(r.id), w.id LIMIT 1;
    RETURN chosen;
END;
$$;

-- Проверяет строку жалобы перед INSERT, UPDATE или DELETE под блокировкой игрока.
-- При вставке проверяет участие и назначает исполнителя либо закрывает жалобу.
-- При изменении проверяет переход статуса и выставляет resolved_at.
-- Возвращает NEW для записи или OLD для удаления; при нарушении выдаёт ошибку.
CREATE OR REPLACE FUNCTION reports_before_write() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE match_region smallint; participants integer;
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM pg_advisory_xact_lock(7241, NEW.reported_player_id);
        IF NEW.status_id <> 1 THEN
            RAISE EXCEPTION 'Новая жалоба должна иметь статус NEW' USING ERRCODE = '23514';
        END IF;
        IF NEW.reporter_id = NEW.reported_player_id THEN
            RAISE EXCEPTION 'Жалоба на себя запрещена' USING ERRCODE = '23514';
        END IF;
        SELECT region_id INTO match_region FROM matches WHERE id = NEW.match_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Матч не найден' USING ERRCODE = '23503';
        END IF;
        NEW.region_id := match_region;
        -- FOR KEY SHARE запрещает параллельное удаление/смену ключа участия.
        PERFORM id FROM player_match_stats
        WHERE match_id = NEW.match_id
          AND player_id IN (NEW.reporter_id, NEW.reported_player_id)
        ORDER BY player_id FOR KEY SHARE;
        GET DIAGNOSTICS participants = ROW_COUNT;
        IF participants <> 2 THEN
            RAISE EXCEPTION 'Оба игрока должны участвовать в матче' USING ERRCODE = '23514';
        END IF;
        NEW.resolved_at := NULL;
        NEW.worker_id := NULL;
        IF EXISTS (SELECT FROM bans WHERE player_id = NEW.reported_player_id)
           OR EXISTS (SELECT FROM reports WHERE reported_player_id = NEW.reported_player_id
                      AND status_id = 4) THEN
            NEW.status_id := 5;
            NEW.resolved_at := greatest(clock_timestamp(), NEW.created_at);
        ELSE
            NEW.worker_id := report_worker(NEW.reported_player_id, NEW.id);
        END IF;
        RETURN NEW;
    END IF;

    PERFORM pg_advisory_xact_lock(7241, OLD.reported_player_id);
    IF TG_OP = 'DELETE' THEN
        IF OLD.status_id NOT IN (1, 2) THEN
            RAISE EXCEPTION 'Удалять можно только открытые жалобы' USING ERRCODE = '23514';
        END IF;
        RETURN OLD;
    END IF;
    IF (NEW.id, NEW.match_id, NEW.region_id, NEW.reporter_id, NEW.reported_player_id, NEW.created_at)
       IS DISTINCT FROM
       (OLD.id, OLD.match_id, OLD.region_id, OLD.reporter_id, OLD.reported_player_id, OLD.created_at) THEN
        RAISE EXCEPTION 'ID, матч, регион, участники и время подачи жалобы неизменяемы'
            USING ERRCODE = '23514';
    END IF;
    IF OLD.status_id IN (3, 5, 6) THEN
        RAISE EXCEPTION 'Итоговая жалоба неизменяема' USING ERRCODE = '23514';
    END IF;
    IF OLD.status_id = 4 THEN
        IF NEW.status_id <> 6 OR NOT pg_has_role(current_user, 'game_unban_operator', 'MEMBER') THEN
            RAISE EXCEPTION 'Отменить BANNED может только game_unban_operator'
                USING ERRCODE = '42501';
        END IF;
        IF (NEW.worker_id, NEW.reason_id, NEW.comment, NEW.resolved_at)
           IS DISTINCT FROM (OLD.worker_id, OLD.reason_id, OLD.comment, OLD.resolved_at) THEN
            RAISE EXCEPTION 'При отмене решения меняется только статус' USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
    END IF;

    -- Назначение и сброс IN_REVIEW -> NEW доступны только вложенному триггеру
    -- WORKERS. Обычный DML не может подменить исполнителя ответа модели.
    IF NEW.worker_id IS DISTINCT FROM OLD.worker_id AND pg_trigger_depth() = 1 THEN
        RAISE EXCEPTION 'Исполнитель назначается триггером' USING ERRCODE = '23514';
    END IF;
    IF NEW.status_id = 1 AND pg_trigger_depth() > 1 THEN
        NEW.worker_id := report_worker(NEW.reported_player_id, NEW.id);
    ELSIF NOT (NEW.status_id = OLD.status_id
               OR (OLD.status_id = 1 AND NEW.status_id = 2)
               OR (OLD.status_id = 2 AND NEW.status_id IN (3, 4))
               OR (NEW.status_id = 5 AND pg_trigger_depth() > 1)) THEN
        RAISE EXCEPTION 'Недопустимый переход статуса жалобы: % -> %', OLD.status_id, NEW.status_id
            USING ERRCODE = '23514';
    END IF;

    -- Перечитать текущее состояние после получения блокировок.
    IF EXISTS (SELECT FROM bans WHERE player_id = NEW.reported_player_id)
       OR EXISTS (SELECT FROM reports WHERE reported_player_id = NEW.reported_player_id
                  AND status_id = 4 AND id <> NEW.id) THEN
        NEW.status_id := 5;
    ELSIF NEW.status_id IN (2, 3, 4) THEN
        IF NEW.worker_id IS NULL OR NOT EXISTS (
            SELECT FROM workers WHERE id = NEW.worker_id AND status_id = 1
        ) THEN
            RAISE EXCEPTION 'Исполнитель отсутствует или отключён' USING ERRCODE = '23514';
        END IF;
    END IF;
    IF NEW.status_id IN (3, 4, 5) THEN
        NEW.resolved_at := greatest(clock_timestamp(), NEW.created_at);
    ELSE
        NEW.resolved_at := NULL;
    END IF;
    RETURN NEW;
END;
$$;

-- После перехода жалобы в BANNED закрывает другие открытые жалобы на игрока
-- в той же транзакции. Запись в BANS не создаёт.
CREATE OR REPLACE FUNCTION reports_close_others() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.status_id = 4 AND OLD.status_id <> 4 THEN
        UPDATE reports SET status_id = 5
        WHERE reported_player_id = NEW.reported_player_id
          AND id <> NEW.id AND status_id IN (1, 2);
    END IF;
    RETURN NULL;
END;
$$;

-- Перед удалением или сменой ключа участия проверяет, нет ли жалобы
-- от этого игрока или на него в том же матче. Изменять показатели можно.
CREATE OR REPLACE FUNCTION stats_protect_participation() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'DELETE' OR (NEW.match_id, NEW.player_id, NEW.region_id)
                          IS DISTINCT FROM (OLD.match_id, OLD.player_id, OLD.region_id) THEN
        IF EXISTS (SELECT FROM reports WHERE match_id = OLD.match_id
                   AND (reporter_id = OLD.player_id OR reported_player_id = OLD.player_id)) THEN
            RAISE EXCEPTION 'Участие связано с жалобой: удаление/смена участника запрещены'
                USING ERRCODE = '23514';
        END IF;
    END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END;
$$;

-- После отключения модератора возвращает его открытые жалобы в NEW.
-- При появлении активного модератора обновляет ожидающие жалобы без исполнителя.
-- Нового исполнителя выбирает вложенный обработчик REPORTS.
CREATE OR REPLACE FUNCTION workers_reassign_reports() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF NEW.status_id = OLD.status_id THEN RETURN NULL; END IF;
    END IF;
    IF NEW.status_id = 2 THEN
        -- Этот UPDATE вызывает reports_10_validate (BEFORE UPDATE на reports).
        -- Его обработчик reports_before_write() подбирает активного исполнителя;
        -- если активных модераторов нет, worker_id остаётся NULL.
        UPDATE reports SET status_id = 1, worker_id = NULL
        WHERE worker_id = NEW.id AND status_id IN (1, 2);
    ELSIF NEW.status_id = 1 THEN
        UPDATE reports SET status_id = 1, worker_id = NULL
        WHERE worker_id IS NULL AND status_id IN (1, 2);
    END IF;
    RETURN NULL;
END;
$$;

-- Перед изменением BANS берёт блокировку по игроку. При вставке проверяет,
-- что игрок уже есть в локальной PLAYERS; при обновлении запрещает менять player_id.
CREATE OR REPLACE FUNCTION regional_bans_before_write() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM pg_advisory_xact_lock(7241, NEW.player_id);
        -- В replica-режиме обычные FK-триггеры отключены: явно проверяем,
        -- что игрок уже доставлен, до применения региональной блокировки.
        PERFORM id FROM players WHERE id = NEW.player_id FOR KEY SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Сначала нужно доставить игрока, затем его бан' USING ERRCODE = '23503';
        END IF;
        RETURN NEW;
    END IF;
    PERFORM pg_advisory_xact_lock(7241, OLD.player_id);
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    IF NEW.player_id <> OLD.player_id THEN
        RAISE EXCEPTION 'ID игрока блокировки неизменяем' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

-- После вставки или обновления локального бана закрывает открытые жалобы на игрока.
-- Удаление бана эту функцию не вызывает и не открывает закрытые жалобы.
CREATE OR REPLACE FUNCTION regional_bans_close_reports() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    UPDATE reports SET status_id = 5
    WHERE reported_player_id = NEW.player_id AND status_id IN (1, 2);
    RETURN NULL;
END;
$$;

-- Блокировка на весь запрос (FOR EACH STATEMENT): до обработки строк.
DROP TRIGGER IF EXISTS reports_00_gate ON reports;
CREATE TRIGGER reports_00_gate BEFORE INSERT OR UPDATE OR DELETE ON reports
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();
DROP TRIGGER IF EXISTS workers_00_gate ON workers;
CREATE TRIGGER workers_00_gate BEFORE INSERT OR UPDATE OR DELETE ON workers
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();
DROP TRIGGER IF EXISTS stats_00_gate ON player_match_stats;
CREATE TRIGGER stats_00_gate BEFORE INSERT OR UPDATE OR DELETE ON player_match_stats
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();
DROP TRIGGER IF EXISTS bans_00_gate ON bans;
CREATE TRIGGER bans_00_gate BEFORE INSERT OR UPDATE OR DELETE ON bans
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();

-- Логика модерации по строкам (FOR EACH ROW): BEFORE проверяет или правит строку, AFTER выполняет связанные действия.
DROP TRIGGER IF EXISTS reports_10_validate ON reports;
CREATE TRIGGER reports_10_validate BEFORE INSERT OR UPDATE OR DELETE ON reports
FOR EACH ROW EXECUTE FUNCTION reports_before_write();
DROP TRIGGER IF EXISTS reports_20_close ON reports;
CREATE TRIGGER reports_20_close AFTER UPDATE ON reports
FOR EACH ROW EXECUTE FUNCTION reports_close_others();
DROP TRIGGER IF EXISTS stats_10_protect ON player_match_stats;
CREATE TRIGGER stats_10_protect BEFORE UPDATE OR DELETE ON player_match_stats
FOR EACH ROW EXECUTE FUNCTION stats_protect_participation();
DROP TRIGGER IF EXISTS workers_20_reassign ON workers;
CREATE TRIGGER workers_20_reassign AFTER INSERT OR UPDATE ON workers
FOR EACH ROW EXECUTE FUNCTION workers_reassign_reports();
DROP TRIGGER IF EXISTS bans_10_lock ON bans;
CREATE TRIGGER bans_10_lock BEFORE INSERT OR UPDATE OR DELETE ON bans
FOR EACH ROW EXECUTE FUNCTION regional_bans_before_write();
DROP TRIGGER IF EXISTS bans_20_close ON bans;
CREATE TRIGGER bans_20_close AFTER INSERT OR UPDATE ON bans
FOR EACH ROW EXECUTE FUNCTION regional_bans_close_reports();

-- Режим репликации: настройки уже созданных триггеров, а не новый блок CREATE TRIGGER.
-- Применение логической репликации работает с session_replication_role=replica.
-- Для BANS явно включены шлюз, блокировка и автозакрытие. Вложенный DML REPORTS
-- тоже должен проходить проверки, даже когда вызывается репликационным процессом.
ALTER TABLE bans ENABLE ALWAYS TRIGGER bans_00_gate;
ALTER TABLE bans ENABLE ALWAYS TRIGGER bans_10_lock;
ALTER TABLE bans ENABLE ALWAYS TRIGGER bans_20_close;
ALTER TABLE reports ENABLE ALWAYS TRIGGER reports_00_gate;
ALTER TABLE reports ENABLE ALWAYS TRIGGER reports_10_validate;
ALTER TABLE reports ENABLE ALWAYS TRIGGER reports_20_close;

-- Запрет TRUNCATE: отдельный блок, потому что очистка таблицы не вызывает DELETE-триггеры.
DROP TRIGGER IF EXISTS reports_no_truncate ON reports;
CREATE TRIGGER reports_no_truncate BEFORE TRUNCATE ON reports
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();
DROP TRIGGER IF EXISTS workers_no_truncate ON workers;
CREATE TRIGGER workers_no_truncate BEFORE TRUNCATE ON workers
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();
DROP TRIGGER IF EXISTS bans_no_truncate ON bans;
CREATE TRIGGER bans_no_truncate BEFORE TRUNCATE ON bans
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();
DROP TRIGGER IF EXISTS stats_no_truncate ON player_match_stats;
CREATE TRIGGER stats_no_truncate BEFORE TRUNCATE ON player_match_stats
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();

-- Защита BANS и REPORTS от TRUNCATE действует и в режиме replica.
ALTER TABLE bans ENABLE ALWAYS TRIGGER bans_no_truncate;
ALTER TABLE reports ENABLE ALWAYS TRIGGER reports_no_truncate;
