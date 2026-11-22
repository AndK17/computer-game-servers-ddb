-- Один внешний сервер и одна схема на регион. Имена передаёт установочный скрипт.
\getenv reader_password CONSOLIDATION_PASSWORD
CREATE SCHEMA IF NOT EXISTS :"source";
CREATE SERVER IF NOT EXISTS :"source" FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host :'host', dbname 'game_platform', connect_timeout '5');
DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER :"source";
CREATE USER MAPPING FOR CURRENT_USER SERVER :"source"
    OPTIONS (user 'game_consolidation_reader', password :'reader_password');
-- Структура проекций в точности совпадает с центральными таблицами, без match_id.
CREATE FOREIGN TABLE IF NOT EXISTS :"source".workers (
    id integer, region_id smallint, status_id smallint, host varchar(256), port integer,
    model_name varchar(128), model_version varchar(32))
    SERVER :"source" OPTIONS (schema_name 'public', table_name 'workers');
CREATE FOREIGN TABLE IF NOT EXISTS :"source".reports (
    id bigint, region_id smallint, reporter_id integer, reported_player_id integer,
    status_id smallint, worker_id integer, reason_id smallint, created_at timestamptz,
    resolved_at timestamptz, comment text)
    SERVER :"source" OPTIONS (schema_name 'public', table_name 'reports');
SELECT cron.schedule('consolidate-' || :'region', '0 * * * *',
                     format('SELECT public.consolidate_region(%s)', :'region_id'));
