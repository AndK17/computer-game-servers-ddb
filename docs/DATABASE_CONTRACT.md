# Контракт приложения с БД

Приложение использует SQL-схему из `sql/`. Подготовка БД — отдельное действие оператора.
Приложение не выполняет миграции, не отключает триггеры и не копирует записи между узлами.

| Узел | Объекты |
| --- | --- |
| Все | regions, players, шесть справочников |
| Регион | servers, matches, player_match_stats, workers, reports с match_id, bans без report_id |
| ЦО | workers и reports как консолидированные копии; reports без match_id; bans с report_id |

Региональные таблицы и диапазоны ID определяются `scripts/init-db.sh`. ID региона
не принимается в теле CRUD-запроса, узел выбирается только из серверного списка.

Необходимые механизмы:

1. `sql/common`, `sql/seeds`, `sql/central` или `sql/regional` — схема и триггеры
2. `scripts/setup-replication.sh` — доставка игроков и банов из ЦО
3. `scripts/setup-dictionaries.sh` — региональные снимки и `public.refresh_dictionaries()`
4. `scripts/setup-consolidation.sh` — `public.consolidate_region(integer)` на ЦО
5. `scripts/setup-shards.sh` — `public.player_history(integer)` на узлах, где читается история
6. `scripts/setup-unban.sh` — центральная процедура `public.unban_player(integer)` и региональные функции отмены

Учётные данные подключения должны иметь права чтения соответствующих таблиц,
изменения центральных players и справочников или региональных servers, matches,
player_match_stats, workers, reports, а также права на последовательности.
Для функций нужны EXECUTE и необходимые права FDW; для снятия бана — право CALL
процедуры (`game_unban_operator`). Прямые DML блокировок не используются.
В `.env.example` приведены учебные учётные данные стенда; реальные параметры задаются оператором.

Значения состояний из `sql/seeds/002_dictionaries.sql`:

- server_statuses: 1 ACTIVE, 2 MAINTENANCE, 3 DISABLED
- worker_statuses: 1 ACTIVE, 2 DISABLED
- match_statuses: 1 CREATED, 2 IN_PROGRESS, 3 FINISHED, 4 ABORTED
- player_match_results: 1 WIN, 2 LOSE, 3 DRAW
- report_statuses: 1 NEW, 2 IN_REVIEW, 3 REJECTED, 4 BANNED, 5 AUTO_CLOSED, 6 UNBANNED

Изменение названий не меняет смысл ID. Добавлять можно только причины жалоб.
`active` API отображается в `deleted_at IS NULL`; физическое удаление справочников отсутствует.

Чтение списков (строки и total), справочников и отчётов выполняется в локальном
`REPEATABLE READ READ ONLY`. Запись — в `READ COMMITTED`, как требуют триггеры
модерации. Перед блокировкой строк модерации приложение получает тот же advisory lock
7240/0, что и statement-триггеры, чтобы сохранять порядок блокировок.
Имитация матча сохраняет матч и все участия в одной транзакции.
Межузловой обмен фиксирует отдельную транзакцию для каждого региона.

История использует JSON-контракт функции: `matches`, `unavailable_regions`.
SQL-функция обрабатывает сетевой отказ удалённых узлов; приложение сохраняет этот
признак и пагинирует доступные строки. Ошибка самой функции не превращается в пустую историю.
Таймаут приложения ограничивает весь SQL-вызов; сетевые таймауты FDW/dblink дополнительно
настраиваются средствами стенда. Увеличение пула не устраняет ошибки межузловой настройки.
