-- Выполняется в ЦО по разу для EU, AS и US. Здесь нет учётных записей игроков:
-- SERVER хранит адрес региональной БД, USER MAPPING задаёт логин для входа в неё.
\getenv rpc_password UNBAN_PASSWORD
-- Например, имя unban_eu указывает на контейнер postgres-eu. На подключение
-- даём 5 секунд, на удалённый запрос 30 секунд. READ COMMITTED обязателен для
-- триггеров модерации. Обратная косая черта сохраняет пробел в значении параметра.
CREATE SERVER IF NOT EXISTS :"server" FOREIGN DATA WRAPPER dblink_fdw
    OPTIONS (host :'host', dbname 'game_platform', connect_timeout '5', options '-c statement_timeout=30s -c default_transaction_isolation=read\ committed');
-- CURRENT_USER при установке — владелец центральной процедуры. Когда оператор
-- вызывает её, SECURITY DEFINER использует эту привязку. Заменяем привязку,
-- чтобы повторная установка применила новый пароль и в ЦО, и в регионе.
DROP USER MAPPING IF EXISTS FOR CURRENT_USER SERVER :"server";
CREATE USER MAPPING FOR CURRENT_USER SERVER :"server"
    OPTIONS (user 'game_unban_rpc', password :'rpc_password');
