-- =====================================================================
-- CATALOGO CLUES -> plata.cat_clues   (fuente: dataset/catalogo/CATCLUES.csv)
-- Formato: separador '|', codificacion LATIN1, 23 columnas, fin de linea CRLF.
-- Se carga tal cual (todo texto); la deduplicacion se hace al construir gold.
-- Ejecucion: la dispara script/ejecutar_oro.sh (tambien se puede correr sola).
-- =====================================================================
CREATE SCHEMA IF NOT EXISTS plata;

DROP TABLE IF EXISTS plata.cat_clues;
CREATE TABLE plata.cat_clues (
    clues                    VARCHAR(11),
    nombre_unidad            TEXT,
    clave_entidad            VARCHAR(2),
    nombre_entidad           TEXT,
    clave_municipio          VARCHAR(3),
    nombre_municipio         TEXT,
    clave_localidad          VARCHAR(4),
    nombre_localidad         TEXT,
    clave_jurisdiccion       TEXT,
    nombre_jurisdiccion      TEXT,
    clave_institucion        TEXT,
    nombre_institucion       TEXT,
    clave_tipo_establecim    TEXT,
    nombre_tipo_establecim   TEXT,
    clave_tipologia          TEXT,
    nombre_tipologia         TEXT,
    clave_ins_adm            TEXT,
    nombre_ins_adm           TEXT,
    clave_nivel_atencion     TEXT,
    nivel_atencion           TEXT,
    clave_estatus_operacion  TEXT,
    nombre_estatus_operacion TEXT,
    clues_anterior           TEXT
);

\copy plata.cat_clues FROM '/tmp/catalogo/CATCLUES.csv' WITH (FORMAT csv, HEADER true, DELIMITER '|', QUOTE E'\x01', ENCODING 'LATIN1')

CREATE INDEX ix_cat_clues_clues ON plata.cat_clues (clues);

SELECT COUNT(*) AS unidades_catalogo,
       COUNT(DISTINCT clues) AS clues_distintos,
       COUNT(*) - COUNT(DISTINCT clues) AS filas_repetidas
FROM plata.cat_clues;
