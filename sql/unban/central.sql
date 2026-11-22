-- Выполняется в ЦО. Пример вызова оператором: CALL public.unban_player(3).
-- dblink отправляет SQL в регион и возвращает ответ. Регион фиксирует свою
-- транзакцию независимо: ошибка следующего вызова не откатит предыдущий.
CREATE EXTENSION IF NOT EXISTS dblink WITH SCHEMA public;
CREATE OR REPLACE PROCEDURE public.unban_player(p_player integer)
-- SECURITY DEFINER: оператору достаточно права CALL. Удаляет строку владелец
-- процедуры. Таблицы названы со схемой, системные функции ищутся в pg_catalog.
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE
    basis bigint;        -- ID одной жалобы, указанной в BANS.report_id.
    known bigint[];      -- ID всех известных ЦО решений BANNED по этому игроку.
    region record;       -- Один результат GROUP BY: region_id и массив ids.
    endpoint text;       -- Имя подключения, созданного в ЦО файлом source.sql.
    confirmed boolean;   -- Ответ региональной функции, не число изменённых строк.
BEGIN
    -- В конце CALL понадобится увидеть изменения, зафиксированные в ЦО уже
    -- после начала процедуры. При READ COMMITTED новый запрос видит их.
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'Снятие блокировки требует READ COMMITTED';
    END IF;
    -- Сериализуем только вызовы снятия для одного игрока, а не всю модерацию ЦО.
    PERFORM pg_advisory_xact_lock(7244, p_player);
    -- 7244 обозначает группу блокировок снятия, второй ключ выбирает игрока.
    -- INTO сохраняет результат в basis. Если строки в BANS нет, снимать нечего:
    -- повторный CALL после успешного снятия не вызывает регионы заново.
    SELECT report_id INTO basis FROM public.bans WHERE player_id = p_player;
    IF NOT FOUND THEN RETURN; END IF;
    -- 4 = BANNED. Одного basis недостаточно: EU и AS могли независимо принять
    -- решение по одному игроку, но в BANS всё равно только одна строка.
    SELECT ARRAY(SELECT id FROM public.reports WHERE reported_player_id = p_player AND status_id = 4) INTO known;
    -- id = ANY(known) означает «ID входит в массив known». array_agg собирает
    -- ID одного региона в его собственный список: по одному вызову на регион.
    FOR region IN SELECT region_id, array_agg(id) AS ids FROM public.reports
                  WHERE id = ANY(known) GROUP BY region_id ORDER BY region_id LOOP
        endpoint := CASE region.region_id WHEN 1 THEN 'unban_eu' WHEN 2 THEN 'unban_as' WHEN 3 THEN 'unban_us' END;
        IF endpoint IS NULL THEN RAISE EXCEPTION 'Неизвестный регион: %', region.region_id; END IF;
        -- Не разрешаем подменить настроенный FOREIGN SERVER одноимённым соединением сессии.
        IF endpoint = ANY(public.dblink_get_connections()) THEN
            RAISE EXCEPTION 'Имя подключения % уже используется', endpoint;
        END IF;
        -- Одноразовое подключение. Успешный ответ означает COMMIT регионального запроса.
        -- format подставляет игрока и массив ID как SQL-литералы (%L).
        -- Например, EU получит SELECT public.revoke_player_decisions('3'::integer,
        -- '{101,102}'::bigint[]). AS reply(ok boolean) описывает тип ответа dblink.
        -- INTO STRICT ожидает ровно одну строку. При ошибке связи процедура
        -- прерывается здесь и до DELETE в ЦО не доходит.
        SELECT ok INTO STRICT confirmed FROM public.dblink(endpoint,
            format('SELECT public.revoke_player_decisions(%L::integer, %L::bigint[])', p_player, region.ids)) AS reply(ok boolean);
        IF confirmed IS NOT TRUE THEN RAISE EXCEPTION 'Регион % не подтвердил отмену', endpoint; END IF;
    END LOOP;

    -- Лишь теперь берём штатные блокировки ЦО. Под ними повторно проверяем
    -- основание и известные BANNED: за время сетевых вызовов могла пройти консолидация.
    PERFORM pg_advisory_xact_lock(7240, 0);
    PERFORM pg_advisory_xact_lock(7241, p_player);
    -- IS DISTINCT FROM заметит и замену основания, и исчезновение строки (NULL).
    -- EXISTS проверяет другой случай: бан тот же, но появилось новое решение,
    -- которого не было в known. Его отмену мы у региона ещё не подтверждали.
    IF (SELECT report_id FROM public.bans WHERE player_id = p_player) IS DISTINCT FROM basis OR EXISTS
        (SELECT FROM public.reports WHERE reported_player_id = p_player AND status_id = 4 AND NOT (id = ANY(known))) THEN
        RAISE EXCEPTION 'Основания блокировки изменились. Повторите снятие для игрока %', p_player;
    END IF;
    -- Удаляем именно исходный бан. После COMMIT репликация доставит DELETE
    -- регионам. Центральные REPORTS здесь не меняем: их обновит консолидация.
    DELETE FROM public.bans WHERE player_id = p_player AND report_id = basis;
END $$;
-- PUBLIC означает все роли. Право вызова выдаём только оператору снятия.
REVOKE ALL ON PROCEDURE public.unban_player(integer) FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE public.unban_player(integer) TO game_unban_operator;
