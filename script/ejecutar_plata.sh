#!/usr/bin/env bash
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
docker start postgres-acv >/dev/null 2>&1 || true
docker cp "$DIR/plata_etl_acv_2026.sql" postgres-acv:/tmp/plata_etl_acv_2026.sql
docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/plata_etl_acv_2026.sql
