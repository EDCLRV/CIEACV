#!/usr/bin/env bash
# Uso: bash script/ejecutar_plata.sh   (bronce ya cargado; CATENTIDADRES.csv en dataset/)
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATASET="$DIR/../dataset"
docker start postgres-acv >/dev/null 2>&1 || true
docker exec postgres-acv mkdir -p /tmp/dataset
docker cp "$DATASET/CATENTIDADRES.csv" postgres-acv:/tmp/dataset/CATENTIDADRES.csv
docker cp "$DIR/plata_etl_acv_2026.sql" postgres-acv:/tmp/plata_etl_acv_2026.sql
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/plata_etl_acv_2026.sql
