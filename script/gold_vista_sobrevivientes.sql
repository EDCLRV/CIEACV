CREATE SCHEMA IF NOT EXISTS gold;
DROP VIEW IF EXISTS gold.vista_sobrevivientes_acv;

CREATE VIEW gold.vista_sobrevivientes_acv AS
WITH base AS (
  SELECT e.id, e.clues,
         CASE WHEN e.afecprin ~ '^I6[0-2]' THEN 'HEMORRAGICO' ELSE 'ISQUEMICO' END AS subtipo_acv,
         CASE WHEN e.cveedad = 4 THEN e.edad ELSE 0 END AS edad,
         e.sexo, e.dias_esta, e.derhab, e.indigena, e.habla_lengua,
         e.estado_conyugal_key, e.tipserv, e.servicioingre, e.entidad, e.vez, e.infec
  FROM plata.egresos_acv_2026 e
  WHERE e.afecprin ~ '^I6[0-3]' AND e.motegre <> 5
),
uni AS (
  SELECT DISTINCT ON (clues)
         clues,
         COALESCE(NULLIF(clave_institucion,''),'NA')      AS institucion,
         COALESCE(NULLIF(nivel_atencion,''),'NA')         AS nivel_atencion,
         COALESCE(NULLIF(nombre_tipo_establecim,''),'NA') AS tipo_establecimiento
  FROM plata.cat_clues
  ORDER BY clues, (clave_estatus_operacion = '1') DESC
),
com AS (
  SELECT id,
    bool_or(afec ~ '^I1[0-5]') AS hipertension,
    bool_or(afec ~ '^E1[0-4]') AS diabetes,
    bool_or(afec ~ '^E78')     AS dislipidemia,
    bool_or(afec ~ '^I48')     AS fib_auricular,
    bool_or(afec ~ '^I2[0-5]') AS cardiopatia_isq,
    bool_or(afec ~ '^N1[7-9]') AS enf_renal,
    bool_or(afec ~ '^E66')     AS obesidad,
    bool_or(afec ~ '^J1[2-8]') AS neumonia,
    COUNT(DISTINCT afec)       AS n_afecciones
  FROM plata.afec_acv_2026 GROUP BY id
),
pro AS (
  SELECT id,
    bool_or(promed IN ('8703','8704','8838'))        AS tomografia,
    bool_or(promed IN ('8891','8897'))               AS resonancia,
    bool_or(promed IN ('8841','8871','8873'))        AS angio_eco,
    bool_or(promed = '9910')                         AS trombolisis,
    bool_or(promed ~ '^0[12]')                       AS neurocirugia,
    bool_or(promed IN ('9604','9670','9671','9672')) AS soporte_vent,
    COUNT(*)                                         AS n_procedimientos
  FROM plata.proced_acv_2026 GROUP BY id
)
SELECT b.id, b.subtipo_acv, b.edad, b.sexo, b.dias_esta, b.derhab, b.indigena, b.habla_lengua,
       b.estado_conyugal_key, b.tipserv, b.servicioingre, b.entidad, b.vez, b.infec,
       COALESCE(u.institucion,'NA')           AS institucion,
       COALESCE(u.nivel_atencion,'NA')        AS nivel_atencion,
       COALESCE(u.tipo_establecimiento,'NA')  AS tipo_establecimiento,
       COALESCE(c.hipertension,false)::int    AS hipertension,
       COALESCE(c.diabetes,false)::int        AS diabetes,
       COALESCE(c.dislipidemia,false)::int    AS dislipidemia,
       COALESCE(c.fib_auricular,false)::int   AS fib_auricular,
       COALESCE(c.cardiopatia_isq,false)::int AS cardiopatia_isq,
       COALESCE(c.enf_renal,false)::int       AS enf_renal,
       COALESCE(c.obesidad,false)::int        AS obesidad,
       COALESCE(c.neumonia,false)::int        AS neumonia,
       COALESCE(c.n_afecciones,0)             AS n_afecciones,
       COALESCE(p.tomografia,false)::int      AS tomografia,
       COALESCE(p.resonancia,false)::int      AS resonancia,
       COALESCE(p.angio_eco,false)::int       AS angio_eco,
       COALESCE(p.trombolisis,false)::int     AS trombolisis,
       COALESCE(p.neurocirugia,false)::int    AS neurocirugia,
       COALESCE(p.soporte_vent,false)::int    AS soporte_vent,
       COALESCE(p.n_procedimientos,0)         AS n_procedimientos
FROM base b
LEFT JOIN uni u ON u.clues = b.clues
LEFT JOIN com c ON c.id = b.id
LEFT JOIN pro p ON p.id = b.id;