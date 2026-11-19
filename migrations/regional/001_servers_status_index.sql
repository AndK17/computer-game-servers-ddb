-- Пример ручной миграции для существующей региональной БД.
-- Применять только к регионам, не к ЦО.
BEGIN;
CREATE INDEX IF NOT EXISTS servers_status_id_idx ON servers (status_id);
COMMIT;
