-- Перед записью центральной копии жалобы берёт блокировку по обвиняемому.
-- Защищает исходные данные и итоговые статусы; точный повтор итоговой записи допустим.
CREATE OR REPLACE FUNCTION central_reports_before_write() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM pg_advisory_xact_lock(7241, NEW.reported_player_id);
        RETURN NEW;
    END IF;
    PERFORM pg_advisory_xact_lock(7241, OLD.reported_player_id);
    IF TG_OP = 'DELETE' THEN
        IF OLD.status_id NOT IN (1, 2) THEN
            RAISE EXCEPTION 'Удалять можно только копии открытых жалоб' USING ERRCODE = '23514';
        END IF;
        RETURN OLD;
    END IF;
    IF (NEW.id, NEW.region_id, NEW.reporter_id, NEW.reported_player_id, NEW.created_at)
       IS DISTINCT FROM (OLD.id, OLD.region_id, OLD.reporter_id, OLD.reported_player_id, OLD.created_at) THEN
        RAISE EXCEPTION 'Идентичность жалобы при консолидации неизменяема' USING ERRCODE = '23514';
    END IF;
    -- Консолидация может пропустить промежуточные состояния, но не должна
    -- возвращать закрытую жалобу к обработке. Точный повтор доставки допустим.
    IF OLD.status_id IN (3, 5, 6) AND NEW IS DISTINCT FROM OLD THEN
        RAISE EXCEPTION 'Итоговая жалоба неизменяема' USING ERRCODE = '23514';
    END IF;
    IF OLD.status_id = 4 AND NEW.status_id NOT IN (4, 6) THEN
        RAISE EXCEPTION 'BANNED допускает только отмену UNBANNED' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

-- После вставки жалобы со статусом BANNED или перехода в этот статус
-- создаёт бан на обвиняемого. Повтор BANNED и уже существующий бан не дублирует.
CREATE OR REPLACE FUNCTION central_reports_create_ban() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.status_id <> 4 THEN RETURN NULL; END IF;
    IF TG_OP = 'UPDATE' THEN
        IF OLD.status_id = 4 THEN RETURN NULL; END IF;
    END IF;
    INSERT INTO bans (player_id, report_id, reason)
    SELECT NEW.reported_player_id, NEW.id, description
    FROM report_reasons WHERE id = NEW.reason_id
    ON CONFLICT (player_id) DO NOTHING;
    RETURN NULL;
END;
$$;

-- Перед изменением BANS блокирует игрока. При вставке проверяет, что бан создаёт
-- триггер жалобы и что основание — BANNED на того же игрока. Обновление запрещает,
-- удаление разрешает только служебной роли; удалённые решения не проверяет.
CREATE OR REPLACE FUNCTION central_bans_before_write() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE accused integer; report_status smallint;
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM pg_advisory_xact_lock(7241, NEW.player_id);
        IF pg_trigger_depth() < 2 THEN
            RAISE EXCEPTION 'Блокировку создаёт только триггер REPORTS' USING ERRCODE = '42501';
        END IF;
        SELECT reported_player_id, status_id INTO accused, report_status
        FROM reports WHERE id = NEW.report_id;
        IF NOT FOUND OR accused <> NEW.player_id OR report_status <> 4 THEN
            RAISE EXCEPTION 'Основание бана должно быть BANNED-жалобой на этого игрока'
                USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
    END IF;
    PERFORM pg_advisory_xact_lock(7241, OLD.player_id);
    IF TG_OP = 'UPDATE' THEN
        RAISE EXCEPTION 'Блокировка неизменяема; допускается только снятие'
            USING ERRCODE = '23514';
    END IF;
    IF NOT pg_has_role(current_user, 'game_unban_operator', 'MEMBER') THEN
        RAISE EXCEPTION 'Снять блокировку может только game_unban_operator'
            USING ERRCODE = '42501';
    END IF;
    -- ВАЖНО: локальный триггер не подтверждает отмену решений в удалённых БД.
    -- Удаление допускается служебному оператору только после успешной отмены
    -- всех известных BANNED в регионах. Межузловой обмен ещё не настроен.
    RETURN OLD;
END;
$$;

-- Блокировка на весь запрос (FOR EACH STATEMENT): до обработки строк.
DROP TRIGGER IF EXISTS reports_00_gate ON reports;
CREATE TRIGGER reports_00_gate BEFORE INSERT OR UPDATE OR DELETE ON reports
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();
DROP TRIGGER IF EXISTS bans_00_gate ON bans;
CREATE TRIGGER bans_00_gate BEFORE INSERT OR UPDATE OR DELETE ON bans
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();
DROP TRIGGER IF EXISTS workers_00_gate ON workers;
CREATE TRIGGER workers_00_gate BEFORE INSERT OR UPDATE OR DELETE ON workers
FOR EACH STATEMENT EXECUTE FUNCTION moderation_statement_lock();

-- Логика модерации по строкам (FOR EACH ROW): BEFORE проверяет или правит строку, AFTER выполняет связанные действия.
DROP TRIGGER IF EXISTS reports_10_validate ON reports;
CREATE TRIGGER reports_10_validate BEFORE INSERT OR UPDATE OR DELETE ON reports
FOR EACH ROW EXECUTE FUNCTION central_reports_before_write();
DROP TRIGGER IF EXISTS reports_20_ban ON reports;
CREATE TRIGGER reports_20_ban AFTER INSERT OR UPDATE ON reports
FOR EACH ROW EXECUTE FUNCTION central_reports_create_ban();
DROP TRIGGER IF EXISTS bans_10_validate ON bans;
CREATE TRIGGER bans_10_validate BEFORE INSERT OR UPDATE OR DELETE ON bans
FOR EACH ROW EXECUTE FUNCTION central_bans_before_write();

-- Запрет TRUNCATE: отдельный блок, потому что очистка таблицы не вызывает DELETE-триггеры.
DROP TRIGGER IF EXISTS reports_no_truncate ON reports;
CREATE TRIGGER reports_no_truncate BEFORE TRUNCATE ON reports
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();
DROP TRIGGER IF EXISTS bans_no_truncate ON bans;
CREATE TRIGGER bans_no_truncate BEFORE TRUNCATE ON bans
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();
DROP TRIGGER IF EXISTS workers_no_truncate ON workers;
CREATE TRIGGER workers_no_truncate BEFORE TRUNCATE ON workers
FOR EACH STATEMENT EXECUTE FUNCTION moderation_reject_truncate();
