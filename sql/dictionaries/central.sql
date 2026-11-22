\getenv reader_password DICT_PASSWORD
SELECT NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'game_dictionary_reader') AS new_role \gset
\if :new_role
CREATE ROLE game_dictionary_reader LOGIN;
\endif
ALTER ROLE game_dictionary_reader PASSWORD :'reader_password';
GRANT CONNECT ON DATABASE game_platform TO game_dictionary_reader;
GRANT USAGE ON SCHEMA public TO game_dictionary_reader;
GRANT SELECT ON public.regions, public.server_statuses, public.match_statuses,
    public.player_match_results, public.report_statuses, public.report_reasons,
    public.worker_statuses TO game_dictionary_reader;
