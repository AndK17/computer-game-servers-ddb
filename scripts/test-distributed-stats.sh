#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

sql() {
  local node=$1
  shift
  docker compose exec -T "postgres-$node" sh -c '
    exec psql -X -w -v ON_ERROR_STOP=1 -P pager=off -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"
  ' sh "$@"
}

stats() {
  local node=$1 source=$2
  shift 2
  sql "$node" -v source="$source" "$@" <<'SQL'
SELECT r.code AS region, count(DISTINCT m.id) AS matches, count(DISTINCT p.id) AS players,
       count(*) AS entries, count(*) FILTER (WHERE s.result_id = 1) AS wins,
       sum(s.kills) AS kills, sum(s.deaths) AS deaths, sum(s.assists) AS assists
FROM :"source".player_match_stats s
JOIN :"source".matches m ON (m.id, m.region_id) = (s.match_id, s.region_id)
JOIN public.players p ON p.id = s.player_id
JOIN public.regions r ON r.id = s.region_id
GROUP BY r.id, r.code ORDER BY r.id;
SQL
}

regions=(eu as us)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT

echo 'Статистика матчей по регионам'
stats central global
for region in "${regions[@]}"; do
  stats "$region" public -At >> "$scratch/local-stats"
done
stats central global -At > "$scratch/global-stats"
diff -u "$scratch/local-stats" "$scratch/global-stats"

# Сравниваем по именам полей: порядок столбцов в таблице и представлении различается.
for table in matches player_match_stats; do
  for region in "${regions[@]}"; do
    sql "$region" -Atc "SELECT to_jsonb(t) FROM public.$table t ORDER BY t.id" >> "$scratch/$table"
  done
  for reader in central "${regions[@]}"; do
    sql "$reader" -Atc "SELECT to_jsonb(t) FROM global.$table t ORDER BY t.region_id, t.id" > "$scratch/rows"
    diff -q "$scratch/$table" "$scratch/rows" || { echo "Расхождение в global.$table на $reader" >&2; exit 1; }
  done
  echo "global.$table: все $(wc -l < "$scratch/$table") строк совпали на четырёх узлах"
done

sql central <<'SQL'
\echo 'Проверка баланса убийств и смертей, результатов победителей'
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM global.player_match_stats
        HAVING sum(kills) > sum(deaths)
    ) THEN
        RAISE EXCEPTION 'Total kills exceed total deaths';
    END IF;
    IF EXISTS (
        SELECT 1 FROM global.player_match_stats
        GROUP BY region_id, match_id
        HAVING sum(kills) > sum(deaths)
    ) THEN
        RAISE EXCEPTION 'Match kills exceed match deaths';
    END IF;
    IF EXISTS (
        SELECT 1 FROM global.player_match_stats
        WHERE result_id = 1 AND deaths <> 0
    ) THEN
        RAISE EXCEPTION 'A winner has deaths in their match';
    END IF;
END
$$;
SELECT sum(kills) AS kills, sum(deaths) AS deaths,
       sum(kills) <= sum(deaths) AS kills_within_deaths,
       count(*) FILTER (WHERE result_id = 1) AS winners,
       count(*) FILTER (WHERE result_id = 1 AND deaths <> 0) AS winners_with_deaths
FROM global.player_match_stats;

\echo 'Сводка по стенду'
SELECT (SELECT count(*) FROM public.players) AS players,
       (SELECT count(*) FROM global.matches) AS matches,
       (SELECT count(*) FROM global.player_match_stats) AS entries,
       (SELECT count(*) FROM public.reports) AS reports,
       (SELECT count(*) FROM public.bans) AS bans;

\echo 'История одного демо-игрока из каждого региона'
WITH histories AS MATERIALIZED (
    SELECT p.id, p.nickname, public.player_history(p.id) AS history
    FROM public.players p WHERE p.id IN (19000001, 29000001, 39000001)
)
SELECT id, nickname, jsonb_array_length(history->'matches') AS matches,
       history->'unavailable_regions' AS unavailable_regions,
       ARRAY(SELECT (entry->>'match_id')::bigint
             FROM jsonb_array_elements(history->'matches') AS entry ORDER BY 1) AS match_ids
FROM histories ORDER BY id;

\echo 'План чтения статистики EU'
EXPLAIN (VERBOSE, COSTS OFF)
SELECT * FROM global.player_match_stats WHERE region_id = 1;
SQL
