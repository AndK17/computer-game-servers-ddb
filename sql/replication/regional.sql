\getenv repl_password REPL_PASSWORD
-- Кавычки вокруг пароля сохраняют пробелы в строке подключения.
-- Внутри пароля экранируем сначала обратную косую черту, затем кавычку.
-- В SQL-строках между $$ эти символы можно писать буквально.
SELECT format(
    $$host=postgres-central port=5432 dbname=game_platform user=game_replicator password='%s'$$,
    replace(replace(:'repl_password', $$\$$, $$\\$$), $$'$$, $$\'$$)
) AS repl_conninfo
\gset

CREATE SUBSCRIPTION :"subscription_name"
    CONNECTION :'repl_conninfo'
    PUBLICATION central_to_regions
    WITH (copy_data = false);
