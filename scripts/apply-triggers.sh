#!/usr/bin/env bash
# Установка/обновление триггеров на уже созданной полной схеме таблиц.
set -euo pipefail
cd "$(dirname "$0")/.."
for node in central eu as us; do
  role=regional
  [[ "$node" == central ]] && role=central
  echo "Installing triggers on postgres-$node"
  cat sql/common/004_moderation_locks.sql "sql/$role/008_moderation_triggers.sql" |
    docker compose -f compose.db.yaml exec -T "postgres-$node" sh -c '
      exec psql -X -v ON_ERROR_STOP=1 --single-transaction -U "$POSTGRES_USER" -d "$POSTGRES_DB"
    '
done
