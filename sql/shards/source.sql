-- Один удалённый регион. Для собственного региона этот файл не запускается.
\getenv reader_password SHARD_PASSWORD
CREATE EXTENSION IF NOT EXISTS postgres_fdw;
CREATE SCHEMA IF NOT EXISTS :"source";
CREATE SERVER IF NOT EXISTS :"source" FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host :'host', dbname 'game_platform', connect_timeout '3', updatable 'false', truncatable 'false');
DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER :"source";
CREATE USER MAPPING FOR CURRENT_USER SERVER :"source"
    OPTIONS (user 'game_shard_reader', password :'reader_password');
-- unnest даёт по строке на имя таблицы, t(tbl) называет столбец tbl.
-- to_regclass проверяет наличие описания на текущем узле. Для каждого
-- отсутствующего описания format собирает команду IMPORT (%I — имя объекта).
-- Команда psql \gexec выполняет каждую полученную строку как отдельный SQL.
-- Импортируются описания таблиц, а не их данные.
SELECT format('IMPORT FOREIGN SCHEMA public LIMIT TO (%I) FROM SERVER %I INTO %I', tbl, :'source', :'source')
FROM unnest(ARRAY['matches','player_match_stats']) AS t(tbl)
WHERE to_regclass(format('%I.%I', :'source', tbl)) IS NULL \gexec
