#!/usr/bin/env bash
# Uso (desde la raiz del repo): bash script/ejecutar_oro.sh
# Requiere: plata ejecutada y catalogos en dataset/catalogo/ (CATENTIDADRES.csv y CATCLUES.csv)
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAT="$DIR/../dataset/catalogo"
for f in "$CAT/CATCLUES.csv" "$DIR/cat_clues_plata.sql" "$DIR/oro_acv_2026.sql"; do
  [ -f "$f" ] || { echo "Falta $f"; exit 1; }
done
docker start postgres-acv >/dev/null 2>&1 || true
docker exec postgres-acv rm -rf /tmp/catalogo
docker exec postgres-acv mkdir -p /tmp/catalogo
docker cp "$CAT/." postgres-acv:/tmp/catalogo/
docker cp "$DIR/cat_clues_plata.sql" postgres-acv:/tmp/cat_clues_plata.sql
docker cp "$DIR/oro_acv_2026.sql" postgres-acv:/tmp/oro_acv_2026.sql
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/cat_clues_plata.sql
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/oro_acv_2026.sql
