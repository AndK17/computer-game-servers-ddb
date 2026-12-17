#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
SHARD_PASSWORD=$(docker compose -f compose.db.yaml config --environment | sed -n 's/^SHARD_PASSWORD=//p')
: "${SHARD_PASSWORD:?Set SHARD_PASSWORD in .env}"
export SHARD_PASSWORD
sql() {
  local node=$1; shift
  docker compose -f compose.db.yaml exec -T -e SHARD_PASSWORD "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@" -f -
  ' sh "$@"
}
for region in eu as us; do sql "$region" < sql/shards/reader.sql; done
for node in central eu as us; do
  schemas=()
  for region in eu as us; do
    if [[ $region == "$node" ]]; then
      schemas+=(-v "$region=public")
    else
      sql "$node" -v "source=shard_$region" -v "host=postgres-$region" < sql/shards/source.sql
      schemas+=(-v "$region=shard_$region")
    fi
  done
  sql "$node" "${schemas[@]}" < sql/shards/views.sql
done
