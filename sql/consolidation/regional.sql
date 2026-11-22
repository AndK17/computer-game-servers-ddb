\getenv reader_password CONSOLIDATION_PASSWORD
SELECT NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'game_consolidation_reader') AS new_role \gset
\if :new_role
CREATE ROLE game_consolidation_reader LOGIN;
\endif
ALTER ROLE game_consolidation_reader PASSWORD :'reader_password';
GRANT CONNECT ON DATABASE game_platform TO game_consolidation_reader;
GRANT USAGE ON SCHEMA public TO game_consolidation_reader;
GRANT SELECT ON public.workers TO game_consolidation_reader;
GRANT SELECT (id, region_id, reporter_id, reported_player_id, status_id, worker_id,
              reason_id, created_at, resolved_at, comment) ON public.reports TO game_consolidation_reader;
