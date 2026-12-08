#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Это только установка. Сам CALL и сетевые запросы после неё выполняются в БД.
# Compose читает .env. В контейнер передаём значение через окружение, не через SQL-файл.
UNBAN_PASSWORD=$(docker compose -f compose.db.yaml config --environment | sed -n 's/^UNBAN_PASSWORD=//p')
: "${UNBAN_PASSWORD:?Set UNBAN_PASSWORD in .env}"
export UNBAN_PASSWORD
# Первый аргумент выбирает контейнер, остальные передаются в psql (например, -v host=...).
# -f - читает SQL со стандартного ввода. -1 выполняет файл одной транзакцией,
# ON_ERROR_STOP прекращает установку при первой ошибке. Это не транзакция между узлами.
sql() {
  local node=$1; shift
  docker compose -f compose.db.yaml exec -T -e UNBAN_PASSWORD "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@" -f -
  ' sh "$@"
}
sql central < sql/unban/central.sql
# Для каждого направления сначала готовим принимающую сторону (роль и функцию),
# затем записываем в ЦО адрес региона и привязку учётных данных.
for region in eu as us; do
  sql "$region" < sql/unban/regional.sql
  sql central -v "server=unban_$region" -v "host=postgres-$region" < sql/unban/source.sql
done
