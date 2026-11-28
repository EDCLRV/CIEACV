-- =====================================================================
-- ETL PLATA - Proyecto ACV 2026   (bronce -> plata)
-- Base: acv_sql | Usuario: estudiante | Contenedor: postgres-acv
-- Ejecucion:
--   docker exec -i postgres-acv psql -U estudiante -d acv_sql -v ON_ERROR_STOP=1 -f /tmp/plata_etl_acv_2026.sql
-- Reglas aplicadas (todas dentro del INSERT ... SELECT, sin UPDATE posterior):
--   1. BTRIM en todo texto; vacio -> n/a (texto), 0 (conteos), NULL (DATE/TIME/medidas)
--   2. Tipos de dato correctos (INTEGER, SMALLINT, NUMERIC, DATE, TIME, VARCHAR)
--   3. Claves de catalogo con ceros a la izquierda (LPAD): entidad 2, munic 3, loc 4, lengua_indigena 4, promed 4
--   4. Centinelas: entidad 00/88/99, munic 999, loc 9999, lengua 8888/9999, causaext 8888,
--      derhab 99/G -> 'n/a' ; edad/peso/talla 999 -> NULL ; tiempo_quirofano 99:99 -> NULL
--   5. Codigos en MAYUSCULAS (afec, tipo, clues, diag_ini, afecprin, causaext, derhab)
-- Pendiente de decision (solo diagnostico, no modifica datos): duplicados en afec, ids huerfanos,
--   consistencia de fechas, formato CIE-10/CLUES, centinelas 8/88/-1 en columnas categoricas, loc 9998.
-- =====================================================================

-- 0. Esquema y funciones --------------------------------------------------
CREATE SCHEMA IF NOT EXISTS plata;

CREATE OR REPLACE FUNCTION plata.f_fecha(t TEXT) RETURNS DATE LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN BTRIM(t) ~ '^\d{4}-\d{2}-\d{2}$' THEN BTRIM(t)::date
    WHEN BTRIM(t) ~ '^\d{2}/\d{2}/\d{4}$' THEN to_date(BTRIM(t),'DD/MM/YYYY')
  END $$;

CREATE OR REPLACE FUNCTION plata.f_hora(t TEXT) RETURNS TIME LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN BTRIM(t) ~ '^([01]\d|2[0-3]):[0-5]\d$' THEN BTRIM(t)::time END $$;

-- Bitacora (se conserva entre ejecuciones)
CREATE TABLE IF NOT EXISTS plata.log_etl (
    ejecucion  TIMESTAMPTZ DEFAULT now(),
    tabla      TEXT,
    regla      TEXT,
    filas      BIGINT
);

BEGIN;

-- 1. Verificar que bronce tiene datos --------------------------------------
DO $$
BEGIN
  IF (SELECT COUNT(*) FROM bronce.afec_acv_2026) = 0
  OR (SELECT COUNT(*) FROM bronce.proced_acv_2026) = 0
  OR (SELECT COUNT(*) FROM bronce.egresos_acv_2026) = 0 THEN
    RAISE EXCEPTION 'Alguna tabla de bronce esta vacia; carga bronce antes de ejecutar plata';
  END IF;
END $$;

-- 2. Tablas de plata con tipos finales --------------------------------------
DROP TABLE IF EXISTS plata.afec_acv_2026;
CREATE TABLE plata.afec_acv_2026 (
    id            INTEGER    NOT NULL,
    afec          VARCHAR(4) NOT NULL,
    numafec       SMALLINT   NOT NULL,
    archivo_base  TEXT,
    fecha_carga   TIMESTAMPTZ
);

DROP TABLE IF EXISTS plata.proced_acv_2026;
CREATE TABLE plata.proced_acv_2026 (
    id               INTEGER    NOT NULL,
    numpromed        SMALLINT   NOT NULL,
    promed           VARCHAR(4) NOT NULL,
    tipo             CHAR(1),
    anest            SMALLINT,
    quirof           SMALLINT,
    tiempo_quirofano TIME,
    archivo_base     TEXT,
    fecha_carga      TIMESTAMPTZ
);

DROP TABLE IF EXISTS plata.egresos_acv_2026;
CREATE TABLE plata.egresos_acv_2026 (
    id                  INTEGER,
    clues               VARCHAR(11),
    egreso              DATE,
    ingre               DATE,
    dias_esta           SMALLINT,
    tuhpsiq             SMALLINT,
    servhc              SMALLINT,
    servhp              SMALLINT,
    cveedad             SMALLINT,
    edad                SMALLINT,
    nacioen             SMALLINT,
    sexo                SMALLINT,
    peso                NUMERIC(7,3),
    talla               SMALLINT,
    derhab              VARCHAR(3),
    entidad             VARCHAR(3),
    munic               VARCHAR(3),
    loc                 VARCHAR(4),
    indigena            SMALLINT,
    habla_lengua        SMALLINT,
    lengua_indigena     VARCHAR(4),
    tipserv             SMALLINT,
    servicioingre       SMALLINT,
    servicio02          SMALLINT,
    servicio03          SMALLINT,
    servicioegre        SMALLINT,
    proced              SMALLINT,
    cluesproced         VARCHAR(11),
    motegre             SMALLINT,
    cluesreferido       VARCHAR(11),
    diag_ini            VARCHAR(4),
    afecprin            VARCHAR(4),
    vez                 SMALLINT,
    infec               SMALLINT,
    causaext            VARCHAR(4),
    mes_estadistico     SMALLINT,
    estado_conyugal_key SMALLINT,
    mp                  SMALLINT,
    gestas              SMALLINT,
    partos              SMALLINT,
    abortos             SMALLINT,
    hayprod             SMALLINT,
    tipaten             SMALLINT,
    gestac              SMALLINT,
    producto            SMALLINT,
    tipnaci             SMALLINT,
    planfam             SMALLINT,
    cesareas            SMALLINT,
    total_productos     SMALLINT,
    fecha_corte         DATE,
    archivo_base        TEXT,
    fecha_carga         TIMESTAMPTZ
);

-- 3. Carga afec_acv_2026 ----------------------------------------------------
INSERT INTO plata.afec_acv_2026
SELECT BTRIM(id)::integer, UPPER(BTRIM(afec)), BTRIM(numafec)::smallint, archivo_base, fecha_carga
FROM bronce.afec_acv_2026;

-- 4. Carga proced_acv_2026 --------------------------------------------------
INSERT INTO plata.proced_acv_2026
SELECT BTRIM(id)::integer,
       BTRIM(numpromed)::smallint,
       LPAD(BTRIM(promed),4,'0'),
       UPPER(NULLIF(BTRIM(tipo),'')),
       COALESCE(NULLIF(BTRIM(anest),'')::smallint,0),
       COALESCE(NULLIF(BTRIM(quirof),'')::smallint,0),
       plata.f_hora(tiempo_quirofano),
       archivo_base, fecha_carga
FROM bronce.proced_acv_2026;

-- 5. Carga egresos_acv_2026 -------------------------------------------------
INSERT INTO plata.egresos_acv_2026
SELECT
    BTRIM(id)::integer,
    COALESCE(UPPER(NULLIF(BTRIM(clues),'')),'n/a'),
    plata.f_fecha(egreso),
    plata.f_fecha(ingre),
    NULLIF(BTRIM(dias_esta),'')::smallint,
    NULLIF(BTRIM(tuhpsiq),'')::smallint,
    NULLIF(BTRIM(servhc),'')::smallint,
    NULLIF(BTRIM(servhp),'')::smallint,
    NULLIF(BTRIM(cveedad),'')::smallint,
    NULLIF(NULLIF(BTRIM(edad),'')::smallint,999),
    NULLIF(BTRIM(nacioen),'')::smallint,
    NULLIF(BTRIM(sexo),'')::smallint,
    NULLIF(NULLIF(BTRIM(peso),'')::numeric(7,3),999),
    NULLIF(NULLIF(BTRIM(talla),'')::smallint,999),
    CASE WHEN derhab_p IS NULL OR derhab_p IN ('99','G') THEN 'n/a' ELSE derhab_p END,
    CASE WHEN entidad_p IS NULL OR entidad_p IN ('00','88','99') THEN 'n/a' ELSE entidad_p END,
    CASE WHEN munic_p IS NULL OR munic_p IN ('999') THEN 'n/a' ELSE munic_p END,
    CASE WHEN loc_p IS NULL OR loc_p IN ('9999') THEN 'n/a' ELSE loc_p END,
    NULLIF(BTRIM(indigena),'')::smallint,
    NULLIF(BTRIM(habla_lengua),'')::smallint,
    CASE WHEN lengua_indigena_p IS NULL OR lengua_indigena_p IN ('8888','9999') THEN 'n/a' ELSE lengua_indigena_p END,
    NULLIF(BTRIM(tipserv),'')::smallint,
    NULLIF(BTRIM(servicioingre),'')::smallint,
    NULLIF(BTRIM(servicio02),'')::smallint,
    NULLIF(BTRIM(servicio03),'')::smallint,
    NULLIF(BTRIM(servicioegre),'')::smallint,
    NULLIF(BTRIM(proced),'')::smallint,
    COALESCE(UPPER(NULLIF(BTRIM(cluesproced),'')),'n/a'),
    NULLIF(BTRIM(motegre),'')::smallint,
    COALESCE(UPPER(NULLIF(BTRIM(cluesreferido),'')),'n/a'),
    COALESCE(UPPER(NULLIF(BTRIM(diag_ini),'')),'n/a'),
    COALESCE(UPPER(NULLIF(BTRIM(afecprin),'')),'n/a'),
    NULLIF(BTRIM(vez),'')::smallint,
    NULLIF(BTRIM(infec),'')::smallint,
    CASE WHEN causaext_p IS NULL OR causaext_p IN ('8888') THEN 'n/a' ELSE causaext_p END,
    NULLIF(BTRIM(mes_estadistico),'')::smallint,
    NULLIF(BTRIM(estado_conyugal_key),'')::smallint,
    NULLIF(BTRIM(mp),'')::smallint,
    COALESCE(NULLIF(BTRIM(gestas),'')::smallint,0),
    COALESCE(NULLIF(BTRIM(partos),'')::smallint,0),
    COALESCE(NULLIF(BTRIM(abortos),'')::smallint,0),
    NULLIF(BTRIM(hayprod),'')::smallint,
    NULLIF(BTRIM(tipaten),'')::smallint,
    NULLIF(BTRIM(gestac),'')::smallint,
    NULLIF(BTRIM(producto),'')::smallint,
    NULLIF(BTRIM(tipnaci),'')::smallint,
    NULLIF(BTRIM(planfam),'')::smallint,
    COALESCE(NULLIF(BTRIM(cesareas),'')::smallint,0),
    NULLIF(BTRIM(total_productos),'')::smallint,
    plata.f_fecha(fecha_corte),
    archivo_base,
    fecha_carga
FROM (
  SELECT b.*,
         LPAD(NULLIF(BTRIM(entidad),''),2,'0') AS entidad_p,
         LPAD(NULLIF(BTRIM(munic),''),3,'0') AS munic_p,
         LPAD(NULLIF(BTRIM(loc),''),4,'0') AS loc_p,
         LPAD(NULLIF(BTRIM(lengua_indigena),''),4,'0') AS lengua_indigena_p,
         UPPER(NULLIF(BTRIM(derhab),'')) AS derhab_p,
         UPPER(NULLIF(BTRIM(causaext),'')) AS causaext_p
  FROM bronce.egresos_acv_2026 b
) b;

-- 6. Validar conteos bronce = plata (si no coinciden, se revierte todo) -------
DO $$
BEGIN
  IF (SELECT COUNT(*) FROM bronce.afec_acv_2026)    <> (SELECT COUNT(*) FROM plata.afec_acv_2026)
  OR (SELECT COUNT(*) FROM bronce.proced_acv_2026)  <> (SELECT COUNT(*) FROM plata.proced_acv_2026)
  OR (SELECT COUNT(*) FROM bronce.egresos_acv_2026) <> (SELECT COUNT(*) FROM plata.egresos_acv_2026) THEN
    RAISE EXCEPTION 'Los conteos de bronce y plata no coinciden';
  END IF;
END $$;

-- 7. Bitacora: filas tocadas por cada regla ---------------------------------
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'afec', 'filas cargadas (bronce)', COUNT(*) FROM bronce.afec_acv_2026 WHERE TRUE;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'afec', 'afec en minuscula -> mayuscula', COUNT(*) FROM bronce.afec_acv_2026 WHERE afec <> UPPER(afec);
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'proced', 'filas cargadas (bronce)', COUNT(*) FROM bronce.proced_acv_2026 WHERE TRUE;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'proced', 'tiempo_quirofano vacio -> NULL', COUNT(*) FROM bronce.proced_acv_2026 WHERE NULLIF(BTRIM(tiempo_quirofano),'') IS NULL;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'proced', 'tiempo_quirofano invalido (99:99) -> NULL', COUNT(*) FROM bronce.proced_acv_2026 WHERE NULLIF(BTRIM(tiempo_quirofano),'') IS NOT NULL AND plata.f_hora(tiempo_quirofano) IS NULL;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'proced', 'promed sin ceros a la izquierda -> LPAD 4', COUNT(*) FROM bronce.proced_acv_2026 WHERE LENGTH(BTRIM(promed)) < 4;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'proced', 'anest/quirof vacios -> 0', COUNT(*) FROM bronce.proced_acv_2026 WHERE NULLIF(BTRIM(anest),'') IS NULL OR NULLIF(BTRIM(quirof),'') IS NULL;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'filas cargadas (bronce)', COUNT(*) FROM bronce.egresos_acv_2026 WHERE TRUE;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'fecha no convertible -> NULL', COUNT(*) FROM bronce.egresos_acv_2026 WHERE (NULLIF(BTRIM(egreso),'') IS NOT NULL AND plata.f_fecha(egreso) IS NULL) OR (NULLIF(BTRIM(ingre),'') IS NOT NULL AND plata.f_fecha(ingre) IS NULL) OR (NULLIF(BTRIM(fecha_corte),'') IS NOT NULL AND plata.f_fecha(fecha_corte) IS NULL);
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'entidad/munic/loc/lengua con ceros restaurados (LPAD)', COUNT(*) FROM bronce.egresos_acv_2026 WHERE LENGTH(BTRIM(entidad))<2 OR LENGTH(BTRIM(munic))<3 OR LENGTH(BTRIM(loc))<4 OR LENGTH(BTRIM(lengua_indigena))<4;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'entidad 00/88/99 -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE LPAD(NULLIF(BTRIM(entidad),''),2,'0') IN ('00','88','99');
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'munic 999 -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE LPAD(NULLIF(BTRIM(munic),''),3,'0') = '999';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'loc 9999 -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE LPAD(NULLIF(BTRIM(loc),''),4,'0') = '9999';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'lengua_indigena 8888/9999 -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE LPAD(NULLIF(BTRIM(lengua_indigena),''),4,'0') IN ('8888','9999');
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'causaext 8888 -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE BTRIM(causaext) = '8888';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'derhab 99/G -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE UPPER(BTRIM(derhab)) IN ('99','G');
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'edad 999 -> NULL', COUNT(*) FROM bronce.egresos_acv_2026 WHERE BTRIM(edad) = '999';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'peso 999 -> NULL', COUNT(*) FROM bronce.egresos_acv_2026 WHERE NULLIF(BTRIM(peso),'')::numeric = 999;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'talla 999 -> NULL', COUNT(*) FROM bronce.egresos_acv_2026 WHERE BTRIM(talla) = '999';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'cluesproced vacio -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE NULLIF(BTRIM(cluesproced),'') IS NULL;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'cluesreferido vacio -> n/a', COUNT(*) FROM bronce.egresos_acv_2026 WHERE NULLIF(BTRIM(cluesreferido),'') IS NULL;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'gestas/partos/abortos/cesareas vacio -> 0', COUNT(*) FROM bronce.egresos_acv_2026 WHERE NULLIF(BTRIM(gestas),'') IS NULL OR NULLIF(BTRIM(partos),'') IS NULL OR NULLIF(BTRIM(abortos),'') IS NULL OR NULLIF(BTRIM(cesareas),'') IS NULL;

-- 8. Diagnosticos (no modifican datos) --------------------------------------
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'afec', 'DIAG duplicados (id,numafec) - filas sobrantes', COALESCE(SUM(n-1),0) FROM (SELECT id, numafec, COUNT(*) n FROM plata.afec_acv_2026 GROUP BY 1,2 HAVING COUNT(*)>1) d WHERE TRUE;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'afec', 'DIAG id sin registro en egresos', COUNT(*) FROM plata.afec_acv_2026 a WHERE NOT EXISTS (SELECT 1 FROM plata.egresos_acv_2026 e WHERE e.id=a.id);
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'proced', 'DIAG id sin registro en egresos', COUNT(*) FROM plata.proced_acv_2026 p WHERE NOT EXISTS (SELECT 1 FROM plata.egresos_acv_2026 e WHERE e.id=p.id);
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'DIAG egreso anterior a ingreso', COUNT(*) FROM plata.egresos_acv_2026 WHERE egreso < ingre;
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'DIAG clues con formato invalido', COUNT(*) FROM plata.egresos_acv_2026 WHERE clues !~ '^[A-Z]{5}[0-9]{6}$';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'egresos', 'DIAG diag_ini/afecprin fuera de formato CIE-10', COUNT(*) FROM plata.egresos_acv_2026 WHERE diag_ini !~ '^[A-Z][0-9]{2}[0-9X]$' OR afecprin !~ '^[A-Z][0-9]{2}[0-9X]$';
INSERT INTO plata.log_etl (tabla, regla, filas) SELECT 'afec', 'DIAG afec fuera de formato CIE-10', COUNT(*) FROM plata.afec_acv_2026 WHERE afec !~ '^[A-Z][0-9]{2}[0-9X]$';

COMMIT;

-- 9. Resultados ---------------------------------------------------------------
SELECT 'afec' AS tabla, (SELECT COUNT(*) FROM bronce.afec_acv_2026) AS bronce, (SELECT COUNT(*) FROM plata.afec_acv_2026) AS plata
UNION ALL SELECT 'proced',  (SELECT COUNT(*) FROM bronce.proced_acv_2026),  (SELECT COUNT(*) FROM plata.proced_acv_2026)
UNION ALL SELECT 'egresos', (SELECT COUNT(*) FROM bronce.egresos_acv_2026), (SELECT COUNT(*) FROM plata.egresos_acv_2026);

SELECT tabla, regla, filas
FROM plata.log_etl
WHERE ejecucion = (SELECT MAX(ejecucion) FROM plata.log_etl)
ORDER BY tabla, regla;
