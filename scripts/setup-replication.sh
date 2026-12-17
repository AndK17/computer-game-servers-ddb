#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# Читаем .env средствами Compose, не выполняя его как Bash-скрипт.
REPL_PASSWORD=$(docker compose -f compose.db.yaml config --environment | sed -n 's/^REPL_PASSWORD=//p')
: "${REPL_PASSWORD:?Set REPL_PASSWORD in .env}"
export REPL_PASSWORD

run_psql() {
  local node=$1
  shift
  docker compose -f compose.db.yaml exec -T -e REPL_PASSWORD "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"
  ' sh "$@"
}

# Отсутствующие подписки создаём, существующие не меняем.
missing=()
for region in eu as us; do
  # Ожидаем включённую подписку, одноимённый слот и одну публикацию ЦО.
  # Если подписки нет, запрос не вернёт ни одной строки.
  state=$(run_psql "$region" -Atc "
    SELECT CASE
      WHEN NOT subenabled OR subslotname IS DISTINCT FROM subname::text
        OR subpublications <> ARRAY['central_to_regions'] THEN 'invalid'
      ELSE 'configured'
    END
    FROM pg_subscription
    WHERE subdbid = (SELECT oid FROM pg_database WHERE datname = current_database())
      AND subname = 'central_to_$region'")
  case "$state" in
    '') missing+=("$region") ;;
    configured) ;;
    *) echo "Unexpected configuration for central_to_$region" >&2; exit 1 ;;
  esac
done

if (( ${#missing[@]} > 0 )); then
  # copy_data=false не переносит существующие строки. Проверяем обе таблицы.
  for node in central "${missing[@]}"; do
    # Приведение к text даёт true или false вместо вывода psql в виде t или f.
    empty=$(run_psql "$node" -Atc 'SELECT (NOT EXISTS (SELECT FROM public.players)
                                    AND NOT EXISTS (SELECT FROM public.bans))::text')
    if [[ "$empty" != true ]]; then
      echo "Cannot add subscriptions without a snapshot: PLAYERS or BANS is not empty on postgres-$node" >&2
      exit 1
    fi
  done
fi

run_psql central --single-transaction -f - < sql/replication/central.sql
for region in "${missing[@]}"; do
  # CREATE SUBSCRIPTION создаёт слот в ЦО и требует запуска вне блока транзакции.
  run_psql "$region" -v "subscription_name=central_to_$region" -f - < sql/replication/regional.sql
done

echo 'Logical replication subscriptions are configured for EU, AS and US.'
