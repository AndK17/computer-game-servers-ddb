#!/usr/bin/env bash
set -euo pipefail

case "${NODE_ROLE:?NODE_ROLE is required}" in
  central) region_id=0 ;;
  regional)
    case "${REGION_ID:-}" in
      1|2|3) region_id="$REGION_ID" ;;
      *) echo 'REGION_ID must be 1, 2 or 3' >&2; exit 1 ;;
    esac
    ;;
  *) echo 'NODE_ROLE must be central or regional' >&2; exit 1 ;;
esac

# Единая транзакция: ошибка в любом файле откатывает весь набор SQL.
# Порядок каталогов задан явно; файлы внутри каталога сортируются по имени.
files=()
for directory in common seeds "$NODE_ROLE"; do
  for file in /sql/"$directory"/*.sql; do
    [[ -f "$file" ]] && files+=(-f "$file")
  done
done
psql -X --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  --set=ON_ERROR_STOP=1 --single-transaction \
  --set=region_id="$region_id" \
  --set=big_id_start="$((region_id * 1000000000000000 + 1))" \
  --set=big_id_end="$((region_id * 1000000000000000 + 999999999999999))" \
  --set=server_id_start="$((region_id * 10000000 + 1))" \
  --set=server_id_end="$((region_id * 10000000 + 9999999))" \
  "${files[@]}"
