#!/usr/bin/env bash
# Uso (desde la raiz del repo): bash script/ejecutar_oro.sh
# Requiere: plata ya ejecutada (bash script/ejecutar_plata.sh), que incluye plata.cat_clues
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL="$DIR/oro_acv_2026.sql"
SQL_VISTA="$DIR/gold_vista_sobrevivientes.sql"

for f in "$SQL" "$SQL_VISTA"; do
  [ -f "$f" ] || { echo "Falta $f"; exit 1; }
done

docker start postgres-acv >/dev/null 2>&1 || true

# Verifica que plata.cat_clues exista antes de construir oro
docker exec -i postgres-acv psql -U estudiante -d acv_sql -tAc \
  "SELECT to_regclass('plata.cat_clues') IS NOT NULL" | grep -q t \
  || { echo "Falta plata.cat_clues: ejecuta primero bash script/ejecutar_plata.sh"; exit 1; }

docker cp "$SQL" postgres-acv:/tmp/oro_acv_2026.sql
docker cp "$SQL_VISTA" postgres-acv:/tmp/gold_vista_sobrevivientes.sql

# 1) Capa oro principal
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/oro_acv_2026.sql

# 2) Vista de sobrevivientes (debe ir despues, por si oro recrea el esquema gold)
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/gold_vista_sobrevivientes.sql

# 3) Validacion: la vista no debe duplicar ni perder egresos
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -c \
  "SELECT (SELECT COUNT(*) FROM gold.vista_sobrevivientes_acv) AS filas_vista,
          (SELECT COUNT(*) FROM plata.egresos_acv_2026
            WHERE afecprin ~ '^I6[0-3]' AND motegre <> 5) AS esperadas;"
