-- Эти роли пока не имеют LOGIN и не заменяют будущую матрицу доступа.
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'game_unban_operator') THEN
        CREATE ROLE game_unban_operator NOLOGIN;
    END IF;
END;
$$;

-- BEFORE ROW выполняется уже после захвата изменяемой строки. Одного advisory
-- lock в нём недостаточно: конкурентный UPDATE мог бы держать строку и ждать
-- advisory lock, пока первый триггер ждёт эту строку. Поэтому BEFORE STATEMENT
-- берёт общий для узла шлюз ДО любых строковых блокировок, включая массовый DML.
-- Цена trigger-only варианта: короткие транзакции модерации разных игроков
-- тоже сериализованы. Анализ модели нельзя выполнять внутри такой транзакции.
-- Вызывается один раз перед обработкой строк запроса. Требует READ COMMITTED
-- и удерживает общий advisory lock узла до конца транзакции.
CREATE OR REPLACE FUNCTION moderation_statement_lock() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF current_setting('transaction_isolation') <> 'read committed' THEN
        RAISE EXCEPTION 'Операции модерации требуют READ COMMITTED'
            USING ERRCODE = '25000';
    END IF;
    PERFORM pg_advisory_xact_lock(7240, 0);
    RETURN NULL;
END;
$$;

-- Прерывает TRUNCATE с ошибкой, чтобы массовая очистка не обходила
-- построчные проверки DELETE. Имя таблицы берёт из TG_TABLE_NAME.
CREATE OR REPLACE FUNCTION moderation_reject_truncate() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'TRUNCATE % запрещён: он обходит построчные проверки', TG_TABLE_NAME
        USING ERRCODE = '23514';
END;
$$;
