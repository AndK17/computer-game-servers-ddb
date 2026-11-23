CREATE SCHEMA IF NOT EXISTS global;
-- На региональном узле одно из имён схем ниже равно public (прямое локальное чтение).
-- region_id в результате — константа ветви. Планировщик исключает чужие ветви
-- при фильтре по региону. UNION ALL не убирает строки непересекающихся фрагментов.
CREATE OR REPLACE VIEW global.matches AS
SELECT id, status_id, server_id, 1::smallint AS region_id, started_at, finished_at FROM :"eu".matches
UNION ALL SELECT id, status_id, server_id, 2::smallint, started_at, finished_at FROM :"as".matches
UNION ALL SELECT id, status_id, server_id, 3::smallint, started_at, finished_at FROM :"us".matches;

CREATE OR REPLACE VIEW global.player_match_stats AS
SELECT id, match_id, player_id, 1::smallint AS region_id, result_id, kills, deaths, assists, score FROM :"eu".player_match_stats
UNION ALL SELECT id, match_id, player_id, 2::smallint, result_id, kills, deaths, assists, score FROM :"as".player_match_stats
UNION ALL SELECT id, match_id, player_id, 3::smallint, result_id, kills, deaths, assists, score FROM :"us".player_match_stats;

-- В отличие от обычного SELECT по всем шардам, возвращает доступные матчи
-- и список недоступных регионов. Даже пустая история содержит признак полноты.
CREATE OR REPLACE FUNCTION public.player_history(p_player integer) RETURNS jsonb
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    shard smallint;
    rows_here jsonb;
    history jsonb := '[]';
    unavailable smallint[] := '{}';
BEGIN
    FOR shard IN 1..3 LOOP
        BEGIN
            -- Подставляем номер шарда как константу для исключения двух других ветвей.
            -- ID игрока передаём параметром. Матч и участие всегда в одном регионе.
            EXECUTE format('SELECT coalesce(jsonb_agg(to_jsonb(h) ORDER BY h.match_id), ''[]''::jsonb)
                FROM (SELECT s.*, m.server_id, m.status_id AS match_status_id, m.started_at, m.finished_at
                      FROM global.player_match_stats s JOIN global.matches m ON m.id = s.match_id
                      WHERE s.region_id = %1$s AND m.region_id = %1$s AND s.player_id = $1) h', shard)
                INTO rows_here USING p_player;
            history := history || rows_here;
        -- connection_exception: класс 08, ошибки соединения.
        -- HV00N (fdw_unable_to_establish_connection): FDW не установил соединение.
        -- 57P01 (admin_shutdown): сервер завершил соединение при административной остановке.
        EXCEPTION WHEN connection_exception OR SQLSTATE 'HV00N' OR SQLSTATE '57P01' THEN
            -- Ошибка связи с одним шардом не уничтожает данные предыдущих шардов.
            -- Остальные ошибки (например, отсутствие таблицы) не скрываем.
            unavailable := array_append(unavailable, shard);
        END;
    END LOOP;
    RETURN jsonb_build_object('matches', history, 'unavailable_regions', unavailable);
END $$;
REVOKE ALL ON FUNCTION public.player_history(integer) FROM PUBLIC;
