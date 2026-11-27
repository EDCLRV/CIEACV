#!/usr/bin/env bash
# Ejecutar desde /workspaces/CIEACV
set -e
git pull --ff-only origin main
docker start postgres-acv >/dev/null 2>&1 || true
docker exec postgres-acv mkdir -p /tmp/dataset
docker cp ./dataset/. postgres-acv:/tmp/dataset/
docker cp ./bronce_acv_2026.sql postgres-acv:/tmp/bronce_acv_2026.sql
docker exec postgres-acv ls -lah /tmp/dataset
docker exec -i postgres-acv psql -U estudiante -d acv_sql -f /tmp/bronce_acv_2026.sql
for f in afec egresos proced; do echo "$f: $(( $(wc -l < dataset/${f}_acv_2026.csv) - 1 )) filas en CSV"; done
