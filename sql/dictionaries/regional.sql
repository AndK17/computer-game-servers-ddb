\getenv reader_password DICT_PASSWORD
CREATE EXTENSION IF NOT EXISTS postgres_fdw;
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE SCHEMA IF NOT EXISTS central_dict;
CREATE SERVER IF NOT EXISTS dictionary_source FOREIGN DATA WRAPPER postgres_fdw
    OPTIONS (host 'postgres-central', dbname 'game_platform', connect_timeout '5');
DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER dictionary_source;
CREATE USER MAPPING FOR CURRENT_USER SERVER dictionary_source
    OPTIONS (user 'game_dictionary_reader', password :'reader_password');

-- Только описания удалённых таблиц. Данные по-прежнему находятся в ЦО.
DO $$
DECLARE tbl text;
BEGIN
    FOREACH tbl IN ARRAY ARRAY['regions','server_statuses','match_statuses','player_match_results',
                               'report_statuses','report_reasons','worker_statuses'] LOOP
        IF to_regclass(format('central_dict.%I', tbl)) IS NULL THEN
            EXECUTE format('IMPORT FOREIGN SCHEMA public LIMIT TO (%I) FROM SERVER dictionary_source INTO central_dict', tbl);
        END IF;
    END LOOP;
END $$;

CREATE OR REPLACE FUNCTION public.refresh_dictionaries() RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE tbl text;
BEGIN
    -- Ручной и плановый запуски не должны перезаписывать результаты друг друга.
    PERFORM pg_advisory_xact_lock(7242, 0);
    INSERT INTO public.regions (id, code, name, created_at, deleted_at)
    SELECT id, code, name, created_at, deleted_at FROM central_dict.regions
    ON CONFLICT (id) DO UPDATE SET code = excluded.code, name = excluded.name,
        created_at = excluded.created_at, deleted_at = excluded.deleted_at;

    FOREACH tbl IN ARRAY ARRAY['server_statuses','match_statuses','player_match_results',
                               'report_statuses','report_reasons','worker_statuses'] LOOP
        EXECUTE format('INSERT INTO public.%1$I (id, name, description, created_at, deleted_at)
            SELECT id, name, description, created_at, deleted_at FROM central_dict.%1$I
            ON CONFLICT (id) DO UPDATE SET name = excluded.name, description = excluded.description,
            created_at = excluded.created_at, deleted_at = excluded.deleted_at', tbl);
    END LOOP;
END $$;
REVOKE ALL ON FUNCTION public.refresh_dictionaries() FROM PUBLIC;
SELECT public.refresh_dictionaries();
SELECT cron.schedule('daily-dictionary-snapshot', '0 3 * * *', 'SELECT public.refresh_dictionaries()');
