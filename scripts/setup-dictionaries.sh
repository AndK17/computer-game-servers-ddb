#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
DICT_PASSWORD=$(docker compose -f compose.db.yaml config --environment | sed -n 's/^DICT_PASSWORD=//p')
: "${DICT_PASSWORD:?Set DICT_PASSWORD in .env}"
export DICT_PASSWORD
for node in central eu as us; do
  role=regional
  if [[ $node == central ]]; then role=central; fi
  docker compose -f compose.db.yaml exec -T -e DICT_PASSWORD "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f -
  ' < "sql/dictionaries/$role.sql"
done
