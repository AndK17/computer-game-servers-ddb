CREATE EXTENSION IF NOT EXISTS postgres_fdw;
CREATE EXTENSION IF NOT EXISTS pg_cron;

CREATE OR REPLACE FUNCTION public.consolidate_region(p_region integer) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
    source text := CASE p_region WHEN 1 THEN 'source_eu' WHEN 2 THEN 'source_as' WHEN 3 THEN 'source_us' END;
    source_ids bigint[];  -- Все ID жалоб в снимке региона, в том числе итоговых.
    wanted bigint[];      -- Только ID жалоб, для которых нужны остальные поля.
BEGIN
    IF source IS NULL THEN RAISE EXCEPTION 'Неизвестный регион: %', p_region; END IF;
    -- Ручной и часовой проходы по одному региону не должны обгонять друг друга.
    PERFORM pg_advisory_xact_lock(7243, p_region);
    -- Все чтения региона через postgres_fdw видят один снимок, даже если во время
    -- прохода модератор изменит жалобу. Сверяем все ID: транзакция с меньшим ID
    -- может зафиксироваться позже, и поиск только по id > last_id пропустил бы её.
    EXECUTE format('SELECT ARRAY(SELECT id FROM %I.reports WHERE region_id = $1)', source)
        INTO source_ids USING p_region;

    -- Сначала переносим исполнителей: на них ссылается REPORTS.worker_id.
    -- Имя схемы подставляем через %I, значение region_id передаём через USING ($1).
    -- При конфликте по id сравниваем строку ЦО (w) с входящей строкой (excluded).
    -- IS DISTINCT FROM пропускает обновление, если совпадают все поля, включая NULL.
    EXECUTE format('INSERT INTO public.workers AS w
        SELECT * FROM %I.workers WHERE region_id = $1
        ON CONFLICT (id) DO UPDATE SET status_id = excluded.status_id, host = excluded.host,
            port = excluded.port, model_name = excluded.model_name, model_version = excluded.model_version
        WHERE w IS DISTINCT FROM excluded', source) USING p_region;

    -- LEFT JOIN сопоставляет ID из региона с центральной копией. Если r.id IS NULL,
    -- жалоба новая для ЦО. Иначе решение о перечитывании зависит от статуса в ЦО:
    -- 1 = NEW и 2 = IN_REVIEW ещё открыты, а 4 = BANNED может перейти в UNBANNED.
    -- Остальные статусы итоговые: содержимое таких жалоб повторно не запрашиваем.
    SELECT ARRAY(SELECT s.id FROM unnest(source_ids) AS s(id)
        LEFT JOIN public.reports r ON r.id = s.id
        WHERE r.id IS NULL OR r.status_id IN (1, 2, 4)) INTO wanted;
    -- $2 содержит массив wanted. Внешняя таблица описана без регионального match_id.
    -- При новом BANNED блокировку создаст триггер ЦО, а не сама функция консолидации.
    IF cardinality(wanted) > 0 THEN
        EXECUTE format('INSERT INTO public.reports AS r
            SELECT * FROM %I.reports WHERE region_id = $1 AND id = ANY ($2)
            ON CONFLICT (id) DO UPDATE SET status_id = excluded.status_id, worker_id = excluded.worker_id,
                reason_id = excluded.reason_id, resolved_at = excluded.resolved_at, comment = excluded.comment
            WHERE r IS DISTINCT FROM excluded', source) USING p_region, wanted;
    END IF;
    -- Удаляем только открытые копии (1 = NEW, 2 = IN_REVIEW) данного региона.
    -- Сверяем с полным source_ids, а не с wanted: это список существующих жалоб.
    -- Ошибка связи прерывает транзакцию, а не превращается в пустой снимок.
    DELETE FROM public.reports WHERE region_id = p_region AND status_id IN (1, 2)
        AND NOT (id = ANY(source_ids));
END $$;
REVOKE ALL ON FUNCTION public.consolidate_region(integer) FROM PUBLIC;
