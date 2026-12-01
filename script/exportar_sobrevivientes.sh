#!/usr/bin/env bash
# Uso (desde la raiz del repo): bash script/exportar_sobrevivientes.sh
# Requiere: oro ya ejecutado (bash script/ejecutar_oro_vista.sh), que crea gold.vista_sobrevivientes_acv
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SALIDA="$DIR/../dataset/dataset_sobrevivientes_acv.csv"

docker start postgres-acv >/dev/null 2>&1 || true

HAY_VISTA=$(docker exec -i postgres-acv psql -U estudiante -d acv_sql -tAc \
  "SELECT to_regclass('gold.vista_sobrevivientes_acv') IS NOT NULL")
[ "$HAY_VISTA" = "t" ] || { echo "Falta gold.vista_sobrevivientes_acv: ejecuta primero bash script/ejecutar_oro_vista.sh"; exit 1; }

docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -c \
  "\copy (SELECT * FROM gold.vista_sobrevivientes_acv ORDER BY id) TO '/tmp/dataset_sobrevivientes_acv.csv' CSV HEADER"
docker cp postgres-acv:/tmp/dataset_sobrevivientes_acv.csv "$SALIDA"

FILAS=$(( $(wc -l < "$SALIDA") - 1 ))
ESPERADAS=$(docker exec -i postgres-acv psql -U estudiante -d acv_sql -tAc \
  "SELECT COUNT(*) FROM gold.vista_sobrevivientes_acv")
[ "$FILAS" -eq "$ESPERADAS" ] || { echo "CSV con $FILAS filas, la vista tiene $ESPERADAS"; exit 1; }
echo "OK: $SALIDA ($FILAS filas)"