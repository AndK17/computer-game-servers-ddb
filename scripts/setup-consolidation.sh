#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
CONSOLIDATION_PASSWORD=$(docker compose -f compose.db.yaml config --environment | sed -n 's/^CONSOLIDATION_PASSWORD=//p')
: "${CONSOLIDATION_PASSWORD:?Set CONSOLIDATION_PASSWORD in .env}"
export CONSOLIDATION_PASSWORD

sql() {
  local node=$1; shift
  docker compose -f compose.db.yaml exec -T -e CONSOLIDATION_PASSWORD "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@" -f -
  ' sh "$@"
}

sql central < sql/consolidation/central.sql
region_id=0
for region in eu as us; do
  region_id=$((region_id + 1))
  sql "$region" < sql/consolidation/regional.sql
  sql central -v "source=source_$region" -v "host=postgres-$region" \
    -v "region=$region" -v "region_id=$region_id" < sql/consolidation/source.sql
done
