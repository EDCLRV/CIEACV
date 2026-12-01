-- Vista de modelado ACV 2026: solo las 18 variables seleccionadas
-- Requiere gold.vista_sobrevivientes_acv (se crea con oro_acv_2026.sql)
CREATE SCHEMA IF NOT EXISTS gold;

DROP VIEW IF EXISTS gold.vista_modelo_acv;

CREATE VIEW gold.vista_modelo_acv AS
SELECT
    id,
    subtipo_acv,
    edad,
    sexo,
    dias_esta,
    estado_conyugal_key,
    servicioingre,
    entidad,
    vez,
    institucion,
    nivel_atencion,
    hipertension,
    diabetes,
    n_afecciones,
    tomografia,
    resonancia,
    neurocirugia,
    n_procedimientos
FROM gold.vista_sobrevivientes_acv;

-- Verificacion
SELECT COUNT(*) AS filas,
       COUNT(*) FILTER (WHERE subtipo_acv = 'HEMORRAGICO') AS hemorragicos,
       COUNT(*) FILTER (WHERE subtipo_acv = 'ISQUEMICO')   AS isquemicos
FROM gold.vista_modelo_acv;