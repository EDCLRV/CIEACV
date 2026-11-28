-- =====================================================================
-- CAPA ORO - Modelo estrella ACV 2026   (plata -> gold)
-- Base: acv_sql | Usuario: estudiante | Contenedor: postgres-acv
-- Ejecucion: bash script/ejecutar_oro.sh
-- Requiere: plata.egresos_acv_2026, plata.afec_acv_2026, plata.proced_acv_2026
--           y plata.cat_entidad (la crea el script de plata).
-- Cada ejecucion DESTRUYE y recrea el esquema gold.
--
-- Decisiones de negocio (revisar):
--  D1. Diagnostico del hecho = AFECPRIN (afeccion principal).
--  D2. subtipo_acv: I60-I62 Hemorragico | I63 Isquemico | I64 No especificado
--      | I65-I69 y cualquier otro codigo -> 'Otro cerebrovascular' (no estaba en el modelo).
--  D3. Hipertension = alguna afeccion secundaria I10-I13 o I15; diabetes = E10-E14.
--  D4. total_comorbilidades = afecciones secundarias DISTINTAS, sin contar I60-I69.
--  D5. edad en anios cumplidos segun CVEEDAD (5 anios; 4 meses/12; 3 dias y 2 horas = 0;
--      9 no especificado = NULL). edad 999 ya viene NULL desde plata.
--  D6. sexo: 1 HOMBRE, 2 MUJER, 3 INTERSEXUAL, 0 NO ESPECIFICADO, 9 SE IGNORA (CATSEXO).
--  D7. es_defuncion = MOTEGRE 5 (Defuncion). es_estancia_prolongada = dias_estancia > 7.
--  D8. dia_semana = ISODOW (1 lunes ... 7 domingo); fin de semana = sabado y domingo.
--  D9. Unidad: institucion = codigo de 3 letras del CLUES (posiciones 3-5);
--      entidad = estado de la unidad segun el prefijo de 2 letras del CLUES;
--      municipio = 'n/a' hasta contar con CATCLUES.
-- =====================================================================

DO $$
BEGIN
  IF to_regclass('plata.egresos_acv_2026') IS NULL
  OR to_regclass('plata.afec_acv_2026') IS NULL
  OR to_regclass('plata.proced_acv_2026') IS NULL
  OR to_regclass('plata.cat_entidad') IS NULL THEN
    RAISE EXCEPTION 'Faltan tablas de plata; ejecuta primero ejecutar_plata.sh';
  END IF;
END $$;

BEGIN;

DROP SCHEMA IF EXISTS gold CASCADE;
CREATE SCHEMA gold;

-- 1. Dimension Tipo de ACV
CREATE TABLE gold.dim_diagnostico_acv (
    sk_diagnostico SERIAL PRIMARY KEY,
    codigo_cie10 VARCHAR(10) UNIQUE,
    descripcion VARCHAR(255),
    subtipo_acv VARCHAR(50)
);

-- 2. Dimension Tiempo
CREATE TABLE gold.dim_tiempo (
    sk_tiempo INTEGER PRIMARY KEY,
    fecha DATE,
    anio INT,
    mes INT,
    dia_semana INT,
    es_fin_semana BOOLEAN
);

-- 3. Dimension Unidad Medica
CREATE TABLE gold.dim_unidad_medica (
    sk_unidad SERIAL PRIMARY KEY,
    clues VARCHAR(20) UNIQUE,
    institucion VARCHAR(100),
    entidad VARCHAR(100),
    municipio VARCHAR(100)
);

-- 4. Tabla de Hechos Central
CREATE TABLE gold.fact_hospitalizacion_acv (
    id_hecho SERIAL PRIMARY KEY,
    id_egreso_origen VARCHAR(50),
    sk_diagnostico INT REFERENCES gold.dim_diagnostico_acv(sk_diagnostico),
    sk_tiempo_ingreso INT REFERENCES gold.dim_tiempo(sk_tiempo),
    sk_unidad INT REFERENCES gold.dim_unidad_medica(sk_unidad),
    edad INT,
    sexo VARCHAR(20),
    tiene_hipertension INT,
    tiene_diabetes INT,
    total_comorbilidades INT,
    total_procedimientos INT,
    dias_estancia INT,
    es_estancia_prolongada INT,
    es_defuncion INT
);

-- ---------- Carga de dimensiones ----------
INSERT INTO gold.dim_diagnostico_acv (codigo_cie10, descripcion, subtipo_acv)
SELECT x.codigo,
       CASE LEFT(x.codigo,3)
         WHEN 'I60' THEN 'Hemorragia subaracnoidea'
         WHEN 'I61' THEN 'Hemorragia intraencefalica'
         WHEN 'I62' THEN 'Otras hemorragias intracraneales no traumaticas'
         WHEN 'I63' THEN 'Infarto cerebral'
         WHEN 'I64' THEN 'ACV agudo, no especificado como hemorragico o isquemico'
         WHEN 'I65' THEN 'Oclusion y estenosis de arterias precerebrales, sin infarto cerebral'
         WHEN 'I66' THEN 'Oclusion y estenosis de arterias cerebrales, sin infarto cerebral'
         WHEN 'I67' THEN 'Otras enfermedades cerebrovasculares'
         WHEN 'I68' THEN 'Trastornos cerebrovasculares en enfermedades clasificadas en otra parte'
         WHEN 'I69' THEN 'Secuelas de enfermedad cerebrovascular'
         ELSE 'Sin descripcion (categoria fuera de I60-I69)'
       END,
       CASE
         WHEN LEFT(x.codigo,3) IN ('I60','I61','I62') THEN 'Hemorragico'
         WHEN LEFT(x.codigo,3) = 'I63'                THEN 'Isquemico'
         WHEN LEFT(x.codigo,3) = 'I64'                THEN 'No especificado'
         ELSE 'Otro cerebrovascular'
       END
FROM (SELECT DISTINCT afecprin AS codigo FROM plata.egresos_acv_2026) x
ORDER BY x.codigo;

INSERT INTO gold.dim_tiempo (sk_tiempo, fecha, anio, mes, dia_semana, es_fin_semana)
SELECT TO_CHAR(d,'YYYYMMDD')::int,
       d,
       EXTRACT(YEAR FROM d)::int,
       EXTRACT(MONTH FROM d)::int,
       EXTRACT(ISODOW FROM d)::int,
       EXTRACT(ISODOW FROM d)::int >= 6
FROM (
  SELECT g.d::date AS d
  FROM generate_series(
         (SELECT MIN(ingre) FROM plata.egresos_acv_2026)::timestamp,
         (SELECT MAX(ingre) FROM plata.egresos_acv_2026)::timestamp,
         INTERVAL '1 day') AS g(d)
) s;

INSERT INTO gold.dim_unidad_medica (clues, institucion, entidad, municipio)
SELECT c.clues,
       SUBSTRING(c.clues FROM 3 FOR 3),
       COALESCE(en.descrip, 'n/a'),
       'n/a'
FROM (SELECT DISTINCT clues FROM plata.egresos_acv_2026) c
LEFT JOIN (VALUES
  ('AS','01'),('BC','02'),('BS','03'),('CC','04'),('CL','05'),('CM','06'),('CS','07'),('CH','08'),
  ('DF','09'),('DG','10'),('GT','11'),('GR','12'),('HG','13'),('JC','14'),('MC','15'),('MN','16'),
  ('MS','17'),('NT','18'),('NL','19'),('OC','20'),('PL','21'),('QT','22'),('QR','23'),('SP','24'),
  ('SL','25'),('SR','26'),('TC','27'),('TS','28'),('TL','29'),('VZ','30'),('YN','31'),('ZS','32')
) AS m(pref, edo) ON m.pref = LEFT(c.clues,2)
LEFT JOIN plata.cat_entidad en ON en.edo = m.edo
ORDER BY c.clues;

-- ---------- Carga de hechos ----------
INSERT INTO gold.fact_hospitalizacion_acv (
    id_egreso_origen, sk_diagnostico, sk_tiempo_ingreso, sk_unidad,
    edad, sexo, tiene_hipertension, tiene_diabetes, total_comorbilidades,
    total_procedimientos, dias_estancia, es_estancia_prolongada, es_defuncion)
SELECT e.id::text,
       d.sk_diagnostico,
       t.sk_tiempo,
       u.sk_unidad,
       CASE e.cveedad WHEN 5 THEN e.edad
                      WHEN 4 THEN e.edad / 12
                      WHEN 3 THEN 0
                      WHEN 2 THEN 0
                      ELSE NULL END,
       CASE e.sexo WHEN 1 THEN 'HOMBRE' WHEN 2 THEN 'MUJER' WHEN 3 THEN 'INTERSEXUAL'
                   WHEN 0 THEN 'NO ESPECIFICADO' WHEN 9 THEN 'SE IGNORA'
                   ELSE 'NO ESPECIFICADO' END,
       COALESCE(c.ht,0),
       COALESCE(c.dm,0),
       COALESCE(c.comorb,0),
       COALESCE(p.n_proc,0),
       e.dias_esta,
       CASE WHEN e.dias_esta > 7 THEN 1 ELSE 0 END,
       CASE WHEN e.motegre = 5 THEN 1 ELSE 0 END
FROM plata.egresos_acv_2026 e
JOIN gold.dim_diagnostico_acv d ON d.codigo_cie10 = e.afecprin
JOIN gold.dim_tiempo t          ON t.sk_tiempo = TO_CHAR(e.ingre,'YYYYMMDD')::int
JOIN gold.dim_unidad_medica u   ON u.clues = e.clues
LEFT JOIN (
    SELECT id,
           MAX(CASE WHEN LEFT(afec,3) IN ('I10','I11','I12','I13','I15') THEN 1 ELSE 0 END) AS ht,
           MAX(CASE WHEN LEFT(afec,3) IN ('E10','E11','E12','E13','E14') THEN 1 ELSE 0 END) AS dm,
           COUNT(DISTINCT CASE WHEN LEFT(afec,2) = 'I6' THEN NULL ELSE afec END) AS comorb
    FROM plata.afec_acv_2026
    GROUP BY id
) c ON c.id = e.id
LEFT JOIN (
    SELECT id, COUNT(*) AS n_proc FROM plata.proced_acv_2026 GROUP BY id
) p ON p.id = e.id
ORDER BY e.id;

-- Validacion: no se debe perder ningun egreso
DO $$
DECLARE n_plata BIGINT; n_gold BIGINT;
BEGIN
  SELECT COUNT(*) INTO n_plata FROM plata.egresos_acv_2026;
  SELECT COUNT(*) INTO n_gold  FROM gold.fact_hospitalizacion_acv;
  IF n_plata <> n_gold THEN
    RAISE EXCEPTION 'Egresos en plata (%) distinto de hechos en gold (%)', n_plata, n_gold;
  END IF;
END $$;

CREATE INDEX ix_fact_dx     ON gold.fact_hospitalizacion_acv (sk_diagnostico);
CREATE INDEX ix_fact_tiempo ON gold.fact_hospitalizacion_acv (sk_tiempo_ingreso);
CREATE INDEX ix_fact_unidad ON gold.fact_hospitalizacion_acv (sk_unidad);

-- 5. Vista materializada de integracion para Python
CREATE MATERIALIZED VIEW gold.dataset_integrado_acv AS
SELECT 
    f.id_hecho,
    d.codigo_cie10,
    d.subtipo_acv,
    t.mes,
    t.dia_semana,
    t.es_fin_semana,
    u.institucion,
    u.entidad,
    f.edad,
    f.sexo,
    f.tiene_hipertension,
    f.tiene_diabetes,
    f.total_comorbilidades,
    f.total_procedimientos,
    f.dias_estancia,
    f.es_estancia_prolongada,
    f.es_defuncion
FROM gold.fact_hospitalizacion_acv f
JOIN gold.dim_diagnostico_acv d ON f.sk_diagnostico = d.sk_diagnostico
JOIN gold.dim_tiempo t ON f.sk_tiempo_ingreso = t.sk_tiempo
JOIN gold.dim_unidad_medica u ON f.sk_unidad = u.sk_unidad;

CREATE UNIQUE INDEX ux_dataset_integrado_acv ON gold.dataset_integrado_acv (id_hecho);

COMMIT;

-- ---------- Resumen de verificacion ----------
SELECT 'dim_diagnostico_acv' AS tabla, COUNT(*) AS filas FROM gold.dim_diagnostico_acv
UNION ALL SELECT 'dim_tiempo',            COUNT(*) FROM gold.dim_tiempo
UNION ALL SELECT 'dim_unidad_medica',     COUNT(*) FROM gold.dim_unidad_medica
UNION ALL SELECT 'fact_hospitalizacion',  COUNT(*) FROM gold.fact_hospitalizacion_acv
UNION ALL SELECT 'dataset_integrado_acv', COUNT(*) FROM gold.dataset_integrado_acv;

SELECT subtipo_acv, COUNT(*) AS egresos,
       ROUND(100.0*AVG(es_defuncion),1)           AS pct_defuncion,
       ROUND(100.0*AVG(es_estancia_prolongada),1) AS pct_estancia_prolongada,
       ROUND(AVG(dias_estancia),1)                AS dias_prom
FROM gold.dataset_integrado_acv
GROUP BY subtipo_acv ORDER BY egresos DESC;

SELECT SUM(es_defuncion) AS defunciones,
       SUM(es_estancia_prolongada) AS estancias_prolongadas,
       SUM(tiene_hipertension) AS con_hta,
       SUM(tiene_diabetes) AS con_dm,
       COUNT(*) FILTER (WHERE edad IS NULL) AS sin_edad
FROM gold.fact_hospitalizacion_acv;
