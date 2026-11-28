#!/usr/bin/env bash
# Uso (desde la raiz del repo): bash script/ejecutar_oro.sh
# Requiere: plata ya ejecutada (bash script/ejecutar_plata.sh), que incluye plata.cat_clues
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL="$DIR/oro_acv_2026.sql"
[ -f "$SQL" ] || { echo "Falta $SQL"; exit 1; }
docker start postgres-acv >/dev/null 2>&1 || true
docker cp "$SQL" postgres-acv:/tmp/oro_acv_2026.sql
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/oro_acv_2026.sql
