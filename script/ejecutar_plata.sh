#!/usr/bin/env bash
# Uso (desde la raiz del repo): bash script/ejecutar_plata.sh
# Requiere: bronce cargado y catalogos en dataset/catalogo/ (se convierten a UTF-8 automaticamente)
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAT="$DIR/../dataset/catalogo"
SQL="$DIR/plata_etl_acv_2026.sql"
for f in "$CAT/CATENTIDADRES.csv" "$CAT/CATCLUES.csv" "$SQL"; do
  [ -f "$f" ] || { echo "Falta $f"; exit 1; }
done
python3 "$DIR/preparar_catalogos.py" || { echo "Fallo la conversion de catalogos"; exit 1; }
docker start postgres-acv >/dev/null 2>&1 || true
docker exec postgres-acv rm -rf /tmp/catalogo
docker exec postgres-acv mkdir -p /tmp/catalogo
docker cp "$CAT/." postgres-acv:/tmp/catalogo/
docker cp "$SQL" postgres-acv:/tmp/plata_etl_acv_2026.sql
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/plata_etl_acv_2026.sql