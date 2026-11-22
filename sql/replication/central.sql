-- Пароль берём из окружения psql. При повторном запуске пароль роли не меняем.
\getenv repl_password REPL_PASSWORD
SELECT NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'game_replicator') AS create_role \gset
\if :create_role
CREATE ROLE game_replicator WITH LOGIN REPLICATION PASSWORD :'repl_password';
\endif

GRANT CONNECT ON DATABASE game_platform TO game_replicator;
GRANT USAGE ON SCHEMA public TO game_replicator;
GRANT SELECT ON public.players, public.bans TO game_replicator;

SELECT NOT EXISTS (SELECT FROM pg_publication WHERE pubname = 'central_to_regions') AS create_publication \gset
\if :create_publication
-- В региональной BANS нет report_id. Удаления передаём для снятия блокировки.
CREATE PUBLICATION central_to_regions
    FOR TABLE public.players,
                public.bans (player_id, created_at, reason)
    WITH (publish = 'insert, update, delete');
\endif
