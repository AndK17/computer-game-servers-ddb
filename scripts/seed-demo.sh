#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

sql() {
  local node=$1
  shift
  docker compose exec -T "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"
  ' sh "$@"
}

regions=(eu as us)
player_ids='id BETWEEN 19000001 AND 19003340
         OR id BETWEEN 29000001 AND 29003330
         OR id BETWEEN 39000001 AND 39003330'

wait_for_replication() {
  local description=$1 query=$2 region ready
  local deadline=$((SECONDS + 60))
  local pending=("${regions[@]}") retry=()
  while (( ${#pending[@]} )); do
    retry=()
    for region in "${pending[@]}"; do
      ready=$(sql "$region" -Atc "$query")
      [[ "$ready" == t ]] || retry+=("$region")
    done
    pending=(${retry[@]+"${retry[@]}"})
    if (( ${#pending[@]} == 0 )); then
      return
    fi
    if (( SECONDS >= deadline )); then
      echo "Timed out waiting for $description on: ${pending[*]}" >&2
      return 1
    fi
    sleep 1
  done
}

# Check the existing topology before creating any demo data.
region_id=0
for region in "${regions[@]}"; do
  region_id=$((region_id + 1))
  configured=$(sql "$region" -Atc "
    SELECT EXISTS (
      SELECT FROM pg_subscription
      WHERE subdbid = (SELECT oid FROM pg_database WHERE datname = current_database())
        AND subname = 'central_to_$region'
        AND subenabled AND subpublications = ARRAY['central_to_regions']
    )")
  if [[ "$configured" != t ]]; then
    echo "Missing or disabled subscription central_to_$region; run scripts/setup-replication.sh first." >&2
    exit 1
  fi
  legacy=$(sql "$region" -Atc "
    SELECT EXISTS (
      SELECT FROM public.player_match_stats
      WHERE match_id = $((region_id * 1000000000000000 + 900000000000001))
      HAVING count(*) > 0 AND max(player_id) <= $((region_id * 10000000 + 9000120))
    )")
  if [[ "$legacy" == t ]]; then
    echo "Previous demo dataset detected on postgres-$region. Use a separate Compose project with fresh volumes." >&2
    exit 1
  fi
done

configured=$(sql central -Atc "
  SELECT to_regprocedure('public.consolidate_region(integer)') IS NOT NULL
     AND NOT EXISTS (
      SELECT FROM (VALUES ('eu'), ('as'), ('us')) AS r(region)
      WHERE to_regclass('source_' || region || '.workers') IS NULL
         OR to_regclass('source_' || region || '.reports') IS NULL
  )")
if [[ "$configured" != t ]]; then
  echo 'Missing consolidation configuration; run scripts/setup-consolidation.sh first.' >&2
  exit 1
fi

anchor=$(sql central -Atc "
  SELECT COALESCE(
    (SELECT created_at AT TIME ZONE 'UTC' + interval '730 days'
     FROM public.players WHERE id = 19000001),
    date_trunc('day', now() AT TIME ZONE 'UTC') - interval '8 days'
  )::text || '+00:00'")
echo 'Loading players on postgres-central'
python3 scripts/generate-demo.py central --anchor "$anchor" | sql central -q -f -
wait_for_replication 'demo players' "
  SELECT count(*) = 10000 FROM public.players
  WHERE ($player_ids) AND email LIKE '%@%.arena.example'"

for region in "${regions[@]}"; do
  echo "Loading matches and moderation on postgres-$region"
  python3 scripts/generate-demo.py "$region" --anchor "$anchor" | sql "$region" -q -f -
done

region_id=0
report_counts=(278 278 277)
for region in "${regions[@]}"; do
  report_count=${report_counts[region_id]}
  region_id=$((region_id + 1))
  echo "Consolidating postgres-$region"
  sql central -q -f - <<SQL
BEGIN;
DO \$\$
BEGIN
    IF EXISTS (
        SELECT FROM public.workers c JOIN source_$region.workers s USING (id)
        WHERE s.host LIKE 'mod-__.$region.arena.example' AND ROW(c.*) IS DISTINCT FROM ROW(s.*)
    ) THEN
        RAISE EXCEPTION 'Conflicting demo worker on postgres-central';
    END IF;
    IF EXISTS (
        SELECT FROM public.reports c JOIN source_$region.reports s USING (id)
        WHERE s.id BETWEEN $((region_id * 1000000000000000 + 900000000000001))
                       AND $((region_id * 1000000000000000 + 900000000000000 + report_count))
          AND (c.region_id, c.reporter_id, c.reported_player_id, c.created_at)
              IS DISTINCT FROM (s.region_id, s.reporter_id, s.reported_player_id, s.created_at)
    ) THEN
        RAISE EXCEPTION 'Conflicting demo report on postgres-central';
    END IF;
END
\$\$;
SELECT public.consolidate_region($region_id);
COMMIT;
SQL
done

wait_for_replication 'demo bans' "
  SELECT count(*) = 81 FROM public.bans
  WHERE ${player_ids//id/player_id}"

for region in "${regions[@]}"; do
  echo "Checking demo data on postgres-$region"
  sql "$region" -f - < tests/sql/demo-regional.sql
done
echo 'Checking demo data on postgres-central'
sql central -f - < tests/sql/demo-central.sql
