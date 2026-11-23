-- Только региональные исходные таблицы. На ЦО игровых матчей нет.
\getenv reader_password SHARD_PASSWORD
SELECT NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'game_shard_reader') AS new_role \gset
\if :new_role
CREATE ROLE game_shard_reader LOGIN;
\endif
ALTER ROLE game_shard_reader PASSWORD :'reader_password';
GRANT CONNECT ON DATABASE game_platform TO game_shard_reader;
GRANT USAGE ON SCHEMA public TO game_shard_reader;
GRANT SELECT ON public.matches, public.player_match_stats TO game_shard_reader;
