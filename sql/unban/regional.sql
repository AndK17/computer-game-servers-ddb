-- Выполняется в каждой региональной БД. ЦО подключается сюда как game_unban_rpc.
-- Команда psql \getenv берёт пароль из окружения, а \gset ниже записывает
-- результат SELECT в переменную new_role, чтобы не создавать роль повторно.
\getenv rpc_password UNBAN_PASSWORD
SELECT NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'game_unban_rpc') AS new_role \gset
\if :new_role
CREATE ROLE game_unban_rpc LOGIN;
\endif
-- Пароль обновляем и при повторной установке. CONNECT и USAGE разрешают войти
-- в базу и обратиться к объектам схемы, но сами по себе не разрешают UPDATE.
ALTER ROLE game_unban_rpc PASSWORD :'rpc_password';
GRANT CONNECT ON DATABASE game_platform TO game_unban_rpc;
GRANT USAGE ON SCHEMA public TO game_unban_rpc;

-- RPC-логин может только вызвать функцию. Таблицы меняет владелец функции.
CREATE OR REPLACE FUNCTION public.revoke_player_decisions(p_player integer, p_expected bigint[])
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
    -- Сначала общий шлюз, затем игрок. После ожидания читаем свежие строки.
    PERFORM pg_advisory_xact_lock(7240, 0);
    PERFORM pg_advisory_xact_lock(7241, p_player);
    -- 7240 — общий ключ модерации на этом узле, 7241 — группа ключей игроков.
    -- 4 = BANNED, 6 = UNBANNED. Отменяем ВСЕ решения региона по игроку,
    -- не только перечисленные в p_expected: центр мог ещё не узнать о части из них.
    -- Меняем только статус. resolved_at остаётся временем исходного решения.
    UPDATE public.reports SET status_id = 6
    WHERE reported_player_id = p_player AND status_id = 4;
    -- Из ожидаемых ЦО ID вычитаем ID уже отменённых жалоб этого игрока.
    -- Если хотя бы один ID остался, подтверждение неполное: откатываем UPDATE.
    -- При повторе ранее отменённые жалобы тоже засчитываются.
    IF EXISTS (
        SELECT unnest(p_expected)
        EXCEPT
        SELECT id FROM public.reports
        WHERE reported_player_id = p_player AND status_id = 6
    ) THEN
        RAISE EXCEPTION 'Регион не подтвердил отмену всех решений по игроку %', p_player;
    END IF;
    RETURN true;
END $$;
REVOKE ALL ON FUNCTION public.revoke_player_decisions(integer, bigint[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.revoke_player_decisions(integer, bigint[]) TO game_unban_rpc;
