#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
for node in central eu as us; do
  case "$node" in
    central) role=central; region_id=0 ;;
    eu) role=regional; region_id=1 ;;
    as) role=regional; region_id=2 ;;
    us) role=regional; region_id=3 ;;
  esac
  echo "Checking postgres-$node"
  cat tests/sql/common.sql "tests/sql/$role.sql" |
    docker compose -f compose.db.yaml exec -T "postgres-$node" sh -c '
      exec psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
        -v region_id="$1" -v server_id_start="$2" -v big_id_start="$3"
    ' sh "$region_id" "$((region_id * 10000000 + 1))" "$((region_id * 1000000000000000 + 1))"
done
