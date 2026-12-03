-- =============================================================================
-- SANA / DB_SANA — 25 Asignaciones de Consultantes/Dependientes para Psicólogo 25
-- =============================================================================
-- Archivo: DataBase/seeds/seed-psy25-assignments.sql
-- Compatible 100% con:
--   - DataBase/init-scripts/01-schema.sql
--   - Neon PostgreSQL (SQL Editor web o psql) y Docker Compose (PostgreSQL 18)
--
-- PROPÓSITO Y GARANTÍAS:
--   1. Crea exactamente 25 asignaciones (app_state = 'asignada', 40 min) para
--      el psicólogo con psy_id = 25 (person.per_id = 25).
--   2. Las 25 asignaciones corresponden a 25 PERSONAS COMPLETAMENTE DIFERENTES:
--        - 15 consultantes adultos (app_patient_person_id distinto en cada una)
--        - 10 dependientes menores (app_patient_dependent_id distinto en cada
--          una, cada menor además con su propio acudiente distinto = 25 req_id
--          distintos y 25 pacientes distintos).
--   3. CERO colisiones de IDs y CERO solapamiento de horarios:
--        - Sincroniza secuencias antes de insertar y usa identidades automáticas
--          (no choca con ningún per_id, dep_id ni app_id ya existente).
--        - Analiza dinámicamente la agenda actual de psy_id = 25 (schedule y
--          schedule_recurring_blocks) y filtra en tiempo real CUALQUIER cita
--          activa/realizada o bloqueo en schedule_occupancy ya existente para
--          psy_id = 25, eligiendo únicamente 25 franjas exactas de 40 minutos
--          100 % libres y distribuidas en las próximas 2 semanas.
--        - Si psy_id = 25 tiene menos de 25 franjas libres en las próximas
--          2 semanas, agrega automáticamente bloques puntuales (schedule) sin
--          cruzar con sus bloques existentes para garantizar disponibilidad.
--   4. Es 100 % idempotente: puede ejecutarse varias veces sin duplicar
--      personas, dependientes, citas, ocupaciones ni aceptaciones.
--   5. NO modifica ni inserta contenido CMS ni documentos en policy_documents.
--
-- REQUISITO PREVIO:
--   - Debe existir el psicólogo psy_id = 25 en public.psychologist (y person).
--   - Catálogos rol (rol_id = 3) y relationship (1..4) cargados.
-- =============================================================================

BEGIN;

-- =============================================================================
-- 0. VALIDACIÓN PREVIA DE psy_id = 25 Y ANCLA TEMPORAL (America/Bogota)
-- =============================================================================

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.person WHERE per_id = 25) THEN
        RAISE EXCEPTION 'No existe ninguna persona con per_id = 25 en public.person.';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.psychologist WHERE psy_id = 25) THEN
        RAISE EXCEPTION 'La persona con per_id = 25 existe, pero no está registrada en public.psychologist (psy_id = 25).';
    END IF;
END
$$;

CREATE TEMP TABLE _p25_anchor ON COMMIT DROP AS
WITH cfg AS (
    SELECT NULLIF(current_setting('sana.seed_ref_date', true), '')::date AS override_date
),
base AS (
    SELECT
        CASE
            WHEN cfg.override_date IS NOT NULL
                THEN (cfg.override_date::timestamp + TIME '12:00:00') AT TIME ZONE 'America/Bogota'
            ELSE now()
        END AS ref_now,
        COALESCE(cfg.override_date, (now() AT TIME ZONE 'America/Bogota')::date) AS ref_date
    FROM cfg
)
SELECT ref_now, ref_date FROM base;

CREATE OR REPLACE FUNCTION pg_temp.p25_now() RETURNS timestamptz
LANGUAGE sql STABLE AS $$ SELECT ref_now FROM pg_temp._p25_anchor LIMIT 1 $$;

CREATE OR REPLACE FUNCTION pg_temp.p25_date() RETURNS date
LANGUAGE sql STABLE AS $$ SELECT ref_date FROM pg_temp._p25_anchor LIMIT 1 $$;

CREATE OR REPLACE FUNCTION pg_temp.p25_age(p_years integer, p_days integer DEFAULT 0) RETURNS date
LANGUAGE sql STABLE AS $$
    SELECT (ref_date - make_interval(years => p_years, days => p_days))::date
    FROM pg_temp._p25_anchor
    LIMIT 1
$$;

-- Sincronización previa de secuencias para garantizar IDs libres >= 10
SELECT setval(
    pg_get_serial_sequence('public.person', 'per_id'),
    GREATEST(COALESCE((SELECT MAX(per_id) FROM public.person), 9), 9),
    true
);
SELECT setval(
    pg_get_serial_sequence('public.dependents', 'dep_id'),
    GREATEST(COALESCE((SELECT MAX(dep_id) FROM public.dependents), 9), 9),
    true
);
SELECT setval(
    pg_get_serial_sequence('public.schedule', 'sch_id'),
    GREATEST(COALESCE((SELECT MAX(sch_id) FROM public.schedule), 9), 9),
    true
);
SELECT setval(
    pg_get_serial_sequence('public.appointments', 'app_id'),
    GREATEST(COALESCE((SELECT MAX(app_id) FROM public.appointments), 9), 9),
    true
);
SELECT setval(
    pg_get_serial_sequence('public.appointment_assignment_history', 'aah_id'),
    GREATEST(COALESCE((SELECT MAX(aah_id) FROM public.appointment_assignment_history), 9), 9),
    true
);
SELECT setval(
    pg_get_serial_sequence('public.schedule_occupancy', 'occ_id'),
    GREATEST(COALESCE((SELECT MAX(occ_id) FROM public.schedule_occupancy), 9), 9),
    true
);
SELECT setval(
    pg_get_serial_sequence('public.policy_acceptance', 'pa_id'),
    GREATEST(COALESCE((SELECT MAX(pa_id) FROM public.policy_acceptance), 9), 9),
    true
);

-- =============================================================================
-- 1. DEFINICIÓN DE LOS 25 CONSULTANTES Y 10 DEPENDIENTES (25 PACIENTES ÚNICOS)
-- =============================================================================
-- Slots 1..15:  15 consultantes adultos (paciente = el propio consultante)
-- Slots 16..25: 10 acudientes distintos con 10 menores distintos (paciente = menor)
-- Regla de modalidad: residentes de Huila -> presencial; otras regiones -> virtual.

CREATE TEMP TABLE _p25_catalog (
    slot_num        integer PRIMARY KEY,
    req_email       varchar(100) NOT NULL,
    req_doc         bigint NOT NULL,
    req_name        varchar(100) NOT NULL,
    req_phone       bigint NOT NULL,
    req_birth       date NOT NULL,
    req_gender      char(1) NOT NULL,
    req_card_type   varchar(20) NOT NULL,
    req_muni        varchar(100) NOT NULL,
    req_dept        varchar(100) NOT NULL,
    req_zone        varchar(255) NOT NULL,
    req_vuln        varchar(75)[],
    is_dependent    boolean NOT NULL,
    dep_doc         bigint,
    dep_name        varchar(100),
    dep_birth       date,
    dep_gender      char(1),
    rel_id          integer,
    app_type        varchar(15) NOT NULL,
    app_reason      text NOT NULL
) ON COMMIT DROP;

INSERT INTO _p25_catalog VALUES
    -- === 15 CONSULTANTES ADULTOS (slots 1..15) ===
    ( 1, 'p25.c01@asign25.sana.test', 1099250001, 'Adriana Lucía Perdomo Quintero',     3202500001, pg_temp.p25_age(29, 15), 'F', 'CC', 'Neiva',        'Huila',           'Neiva, Huila',                ARRAY['conflict_victim']::varchar(75)[], false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Ansiedad laboral persistente y dificultad para conciliar el sueño.'),
    ( 2, 'p25.c02@asign25.sana.test', 1099250002, 'Brayan Alexis Losada Tovar',         3202500002, pg_temp.p25_age(24, 60), 'M', 'CC', 'Campoalegre',  'Huila',           'Campoalegre, Huila',          ARRAY['none']::varchar(75)[],            false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Desmotivación académica y episodios frecuentes de frustración.'),
    ( 3, 'p25.c03@asign25.sana.test', 1099250003, 'Catalina Sofía Vargas Murcia',       3202500003, pg_temp.p25_age(35, 95), 'F', 'CC', 'Pitalito',     'Huila',           'Pitalito, Huila',             NULL,                                    false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Sobrecarga emocional por cuidado de familiar adulto mayor.'),
    ( 4, 'p25.c04@asign25.sana.test', 1099250004, 'David Fernando Rojas Bermeo',        3202500004, pg_temp.p25_age(31, 40), 'M', 'CE', 'Bogotá D.C.',  'Cundinamarca',    'Bogotá D.C., Cundinamarca',   ARRAY['migrant']::varchar(75)[],         false, NULL, NULL, NULL, NULL, NULL, 'virtual',    'Adaptación a cambio de ciudad y sensación persistente de soledad.'),
    ( 5, 'p25.c05@asign25.sana.test', 1099250005, 'Eliana Marcela Castro Fierro',       3202500005, pg_temp.p25_age(42, 20), 'F', 'CC', 'Garzón',       'Huila',           'Garzón, Huila',               ARRAY['disability']::varchar(75)[],      false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Acompañamiento emocional ante proceso de rehabilitación física.'),
    ( 6, 'p25.c06@asign25.sana.test', 1099250006, 'Fabián Andrés Polanía Trujillo',     3202500006, pg_temp.p25_age(27, 80), 'M', 'CC', 'Medellín',     'Antioquia',       'Medellín, Antioquia',         NULL,                                    false, NULL, NULL, NULL, NULL, NULL, 'virtual',    'Crisis de pánico ocasionales en espacios concurridos.'),
    ( 7, 'p25.c07@asign25.sana.test', 1099250007, 'Gina Paola Calderón Ortiz',          3202500007, pg_temp.p25_age(38, 12), 'F', 'CC', 'Rivera',       'Huila',           'Rivera, Huila',               ARRAY['afro_descendant']::varchar(75)[], false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Dificultades de comunicación en el hogar y desgaste emocional.'),
    ( 8, 'p25.c08@asign25.sana.test', 1099250008, 'Hernán Darío Cabrera Salas',         3202500008, pg_temp.p25_age(47, 50), 'M', 'CC', 'Palermo',      'Huila',           'Palermo, Huila',              ARRAY['indigenous']::varchar(75)[],      false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Duelo reciente y alteraciones en los hábitos alimentarios.'),
    ( 9, 'p25.c09@asign25.sana.test', 1099250009, 'Ingrid Lorena Cardozo Mejía',        3202500009, pg_temp.p25_age(33, 70), 'F', 'CC', 'Cali',         'Valle del Cauca', 'Cali, Valle del Cauca',       NULL,                                    false, NULL, NULL, NULL, NULL, NULL, 'virtual',    'Agotamiento laboral y dificultad para establecer límites personales.'),
    (10, 'p25.c10@asign25.sana.test', 1099250010, 'Jhonatan Stiven Gómez Chávarro',     3202500010, pg_temp.p25_age(26, 30), 'M', 'CC', 'Neiva',        'Huila',           'Neiva, Huila',                ARRAY['none']::varchar(75)[],            false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Quejas de concentración y desorganización en actividades laborales.'),
    (11, 'p25.c11@asign25.sana.test', 1099250011, 'Karen Dayana Bahamón Peña',          3202500011, pg_temp.p25_age(22, 45), 'F', 'CC', 'Campoalegre',  'Huila',           'Campoalegre, Huila',          NULL,                                    false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Ansiedad ante presentaciones universitarias e inseguridad personal.'),
    (12, 'p25.c12@asign25.sana.test', 1099250012, 'Leonardo Fabio Ramírez Cuéllar',     3202500012, pg_temp.p25_age(51, 85), 'M', 'CC', 'Algeciras',    'Huila',           'Algeciras, Huila',            ARRAY['conflict_victim']::varchar(75)[], false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Síntomas de irritabilidad y tensión muscular asociada a estrés crónico.'),
    (13, 'p25.c13@asign25.sana.test', 1099250013, 'Mónica Alejandra Salazar Lugo',      3202500013, pg_temp.p25_age(30, 55), 'O', 'CC', 'Bucaramanga',  'Santander',       'Bucaramanga, Santander',      NULL,                                    false, NULL, NULL, NULL, NULL, NULL, 'virtual',    'Búsqueda de herramientas para manejo de ansiedad anticipatoria.'),
    (14, 'p25.c14@asign25.sana.test', 1099250014, 'Nelson Javier Morales Paredes',      3202500014, pg_temp.p25_age(63, 25), 'M', 'CC', 'Neiva',        'Huila',           'Neiva, Huila',                ARRAY['elderly']::varchar(75)[],         false, NULL, NULL, NULL, NULL, NULL, 'presencial', 'Adaptación a la etapa de retiro laboral y manejo del estado de ánimo.'),
    (15, 'p25.c15@asign25.sana.test', 1099250015, 'Olga Patricia Muñoz Valderrama',     3202500015, pg_temp.p25_age(36, 10), 'F', 'CC', 'Pereira',      'Risaralda',       'Pereira, Risaralda',          NULL,                                    false, NULL, NULL, NULL, NULL, NULL, 'virtual',    'Fortalecimiento de autoestima tras ruptura de pareja reciente.'),

    -- === 10 DEPENDIENTES MENORES CON 10 ACUDIENTES DISTINTOS (slots 16..25) ===
    (16, 'p25.c16@asign25.sana.test', 1099250016, 'Patricia Elena Sánchez Rivera',      3202500016, pg_temp.p25_age(34, 30), 'F', 'CC', 'Campoalegre',  'Huila',           'Campoalegre, Huila',          NULL,                                    true, 1199250001, 'Santiago Andrés Rivera Sánchez',  pg_temp.p25_age(9, 20),  'M', 1, 'presencial', 'Dificultad de atención en clase y baja tolerancia a la frustración.'),
    (17, 'p25.c17@asign25.sana.test', 1099250017, 'Rafael Antonio Díaz Perdomo',        3202500017, pg_temp.p25_age(39, 75), 'M', 'CC', 'Neiva',        'Huila',           'Neiva, Huila',                ARRAY['none']::varchar(75)[],            true, 1199250002, 'Mariana Sofía Díaz Collazos',     pg_temp.p25_age(13, 45), 'F', 2, 'presencial', 'Retraimiento social adolescente y descenso en rendimiento académico.'),
    (18, 'p25.c18@asign25.sana.test', 1099250018, 'Sandra Yaneth Ortiz Trujillo',       3202500018, pg_temp.p25_age(41, 15), 'F', 'CC', 'Pitalito',     'Huila',           'Pitalito, Huila',             ARRAY['conflict_victim']::varchar(75)[], true, 1199250003, 'Mateo Nicolás Trujillo Ortiz',    pg_temp.p25_age(7, 90),  'M', 3, 'presencial', 'Temor nocturno recurrente y ansiedad al separarse de su acudiente.'),
    (19, 'p25.c19@asign25.sana.test', 1099250019, 'Teresa de Jesús Quintero Lugo',      3202500019, pg_temp.p25_age(65, 60), 'F', 'CC', 'Garzón',       'Huila',           'Garzón, Huila',               ARRAY['elderly']::varchar(75)[],         true, 1199250004, 'Luciana Valentina Quintero Ruiz', pg_temp.p25_age(11, 10), 'F', 4, 'presencial', 'Acompañamiento emocional infantil por cambio de colegio.'),
    (20, 'p25.c20@asign25.sana.test', 1099250020, 'Ulises Eduardo Charry Bautista',     3202500020, pg_temp.p25_age(37, 40), 'M', 'CC', 'Rivera',       'Huila',           'Rivera, Huila',               NULL,                                    true, 1199250005, 'Tomás Felipe Charry Gómez',       pg_temp.p25_age(15, 35), 'M', 2, 'presencial', 'Orientación juvenil por manejo de impulsividad y uso de pantallas.'),
    (21, 'p25.c21@asign25.sana.test', 1099250021, 'Viviana Marcela Fierro Polanía',     3202500021, pg_temp.p25_age(32, 85), 'F', 'CC', 'Neiva',        'Huila',           'Neiva, Huila',                ARRAY['disability']::varchar(75)[],      true, 1199250006, 'Salomé Camila Fierro Rojas',      pg_temp.p25_age(8, 55),  'F', 1, 'presencial', 'Evaluación neuropsicológica infantil de memoria y lectura.'),
    (22, 'p25.c22@asign25.sana.test', 1099250022, 'Wilson Javier Meneses Cardozo',      3202500022, pg_temp.p25_age(44, 25), 'M', 'CC', 'Ibagué',       'Tolima',          'Ibagué, Tolima',              NULL,                                    true, 1199250007, 'Jerónimo David Meneses Lara',     pg_temp.p25_age(14, 70), 'M', 2, 'virtual',    'Acompañamiento virtual adolescente para manejo de ansiedad escolar.'),
    (23, 'p25.c23@asign25.sana.test', 1099250023, 'Xiomara Andrea Castaño Vargas',      3202500023, pg_temp.p25_age(29, 95), 'F', 'CC', 'Campoalegre',  'Huila',           'Campoalegre, Huila',          ARRAY['afro_descendant']::varchar(75)[], true, 1199250008, 'Antonella Sofía Castaño Díaz',    pg_temp.p25_age(6, 110), 'F', 1, 'presencial', 'Valoración inicial de lenguaje emocional y adaptación a primaria.'),
    (24, 'p25.c24@asign25.sana.test', 1099250024, 'Yerson Fabián Cabrera Molina',       3202500024, pg_temp.p25_age(40, 50), 'M', 'CC', 'Palermo',      'Huila',           'Palermo, Huila',              ARRAY['indigenous']::varchar(75)[],      true, 1199250009, 'Samuel Esteban Cabrera Peña',     pg_temp.p25_age(12, 30), 'M', 3, 'presencial', 'Dificultades de convivencia entre pares y seguimiento conductual.'),
    (25, 'p25.c25@asign25.sana.test', 1099250025, 'Zulay Esperanza Ospina Calderón',    3202500025, pg_temp.p25_age(61, 15), 'F', 'CC', 'Neiva',        'Huila',           'Neiva, Huila',                ARRAY['elderly']::varchar(75)[],         true, 1199250010, 'Isabella Lucía Ospina Torres',    pg_temp.p25_age(16, 40), 'F', 4, 'presencial', 'Orientación vocacional juvenil y manejo de presión por pruebas Saber.');

-- =============================================================================
-- 2. INSERTAR LAS 25 PERSONAS, SUS ROLES Y LOS 10 DEPENDIENTES (SIN COLISIÓN)
-- =============================================================================

INSERT INTO public.person (
    per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_update_date, per_created_by, per_created_at,
    per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone, per_vulnerabilities
)
SELECT
    c.req_name, c.req_doc, c.req_email, c.req_phone,
    'activo', NULL, NULL, pg_temp.p25_now() - ((26 - c.slot_num) || ' hours')::interval,
    c.req_birth, c.req_gender, c.req_card_type,
    c.req_muni, c.req_dept, c.req_zone, c.req_vuln
FROM pg_temp._p25_catalog c
WHERE NOT EXISTS (
    SELECT 1 FROM public.person p
    WHERE lower(p.per_email) = lower(c.req_email)
       OR p.per_identity_document = c.req_doc
)
ORDER BY c.slot_num
ON CONFLICT DO NOTHING;

-- Rol 'consultante' (rol_id = 3) para las 25 personas
INSERT INTO public.person_rol (per_id, rol_id, pr_assigned_at, pr_active)
SELECT
    p.per_id,
    3,
    p.per_created_at,
    true
FROM pg_temp._p25_catalog c
JOIN public.person p ON lower(p.per_email) = lower(c.req_email)
WHERE EXISTS (SELECT 1 FROM public.rol r WHERE r.rol_id = 3)
ON CONFLICT (per_id, rol_id) DO NOTHING;

-- Insertar los 10 dependientes menores
INSERT INTO public.dependents (
    dep_identity_document, dep_name, dep_birthdate, dep_gender
)
SELECT
    c.dep_doc, c.dep_name, c.dep_birth, c.dep_gender
FROM pg_temp._p25_catalog c
WHERE c.is_dependent = true
  AND NOT EXISTS (
      SELECT 1 FROM public.dependents d
      WHERE d.dep_identity_document = c.dep_doc
  )
ORDER BY c.slot_num
ON CONFLICT DO NOTHING;

-- Vincular cada menor con su respectivo acudiente (10 vínculos únicos)
INSERT INTO public.requester_dependent (req_id, dep_id, rel_id, rd_assigned_at)
SELECT
    p.per_id,
    d.dep_id,
    c.rel_id,
    p.per_created_at
FROM pg_temp._p25_catalog c
JOIN public.person p ON lower(p.per_email) = lower(c.req_email)
JOIN public.dependents d ON d.dep_identity_document = c.dep_doc
WHERE c.is_dependent = true
  AND EXISTS (SELECT 1 FROM public.relationship r WHERE r.rel_id = c.rel_id)
ON CONFLICT (req_id, dep_id) DO NOTHING;

-- =============================================================================
-- 3. GARANTIZAR DISPONIBILIDAD DE psy_id = 25 EN LAS PRÓXIMAS 2 SEMANAS
-- =============================================================================
-- Si psy_id = 25 todavía no tiene bloques suficientes para cubrir 25 franjas
-- libres de 40 minutos en los próximos 14 días, se agregan bloques puntuales en
-- public.schedule únicamente en días/horas donde NO exista solapamiento con sus
-- bloques recurrentes ni puntuales actuales.

-- Asegura aceptación de schedule_terms para psy_id = 25 si existe la política
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    25, NULL, NULL, pd.pd_id, pg_temp.p25_now() - interval '1 day', '190.24.120.35', NULL, 'web', NULL
FROM (
    SELECT pd_id
    FROM public.policy_documents
    WHERE pd_type = 'schedule_terms'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd
ON CONFLICT (per_id, pd_id) WHERE (dep_id IS NULL AND cn_id IS NULL AND app_id IS NULL) DO NOTHING;

-- Agrega bloques puntuales L-V (08:00-12:00 y 14:00-18:00) en los próximos 14
-- días SOLO en franjas donde psy_id = 25 no tenga ya un bloque (ni recurrente ni puntual)
INSERT INTO public.schedule (psy_id, sch_date, sch_start_time, sch_end_time)
SELECT
    25,
    d.slot_date,
    b.start_time,
    b.end_time
FROM (
    SELECT gs::date AS slot_date
    FROM pg_temp._p25_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 14)::timestamp,
        interval '1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
) d
CROSS JOIN (
    VALUES
        (TIME '08:00:00', TIME '12:00:00'),
        (TIME '14:00:00', TIME '18:00:00')
) AS b(start_time, end_time)
WHERE NOT EXISTS (
    SELECT 1 FROM public.schedule s
    WHERE s.psy_id = 25
      AND s.sch_date = d.slot_date
      AND s.sch_start_time < b.end_time
      AND s.sch_end_time > b.start_time
)
  AND NOT EXISTS (
    SELECT 1 FROM public.schedule_recurring_blocks r
    WHERE r.psy_id = 25
      AND r.srb_active = true
      AND r.srb_day_of_week = EXTRACT(ISODOW FROM d.slot_date)
      AND r.srb_valid_from <= d.slot_date
      AND (r.srb_valid_until IS NULL OR r.srb_valid_until >= d.slot_date)
      AND r.srb_start_time < b.end_time
      AND r.srb_end_time > b.start_time
);

-- =============================================================================
-- 4. CÁLCULO DINÁMICO DE 25 FRANJAS 100 % LIBRES (40 MIN, SIN SOLAPAMIENTO)
-- =============================================================================
-- Usa la misma lógica de fraccionamiento de 40 min que ScheduleRepository.findAvailability,
-- descontando TODA ocupación existente en schedule_occupancy y TODA cita activa/realizada
-- en public.appointments para psy_id = 25. Distribuye las 25 citas de forma equilibrada
-- entre los días hábiles de las próximas 2 semanas (sin amontonarlas en un solo día).

CREATE TEMP TABLE _p25_pending_patients ON COMMIT DROP AS
SELECT
    ROW_NUMBER() OVER (ORDER BY c.slot_num) AS assign_idx,
    c.slot_num,
    p.per_id AS req_id,
    CASE WHEN c.is_dependent THEN NULL ELSE p.per_id END AS pat_per_id,
    CASE WHEN c.is_dependent THEN d.dep_id ELSE NULL END AS pat_dep_id,
    c.app_type,
    c.app_reason,
    p.per_created_at
FROM pg_temp._p25_catalog c
JOIN public.person p ON lower(p.per_email) = lower(c.req_email)
LEFT JOIN public.dependents d ON c.is_dependent AND d.dep_identity_document = c.dep_doc
WHERE NOT EXISTS (
    SELECT 1 FROM public.appointments a
    WHERE a.psy_id = 25
      AND a.req_id = p.per_id
      AND a.app_patient_person_id IS NOT DISTINCT FROM (CASE WHEN c.is_dependent THEN NULL ELSE p.per_id END)
      AND a.app_patient_dependent_id IS NOT DISTINCT FROM (CASE WHEN c.is_dependent THEN d.dep_id ELSE NULL END)
);

CREATE TEMP TABLE _p25_free_slots ON COMMIT DROP AS
WITH window_dates AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._p25_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 14)::timestamp,
        interval '1 day'
    ) AS gs
),
availability_blocks AS (
    SELECT
        b.sch_date AS slot_date,
        (b.sch_date + b.sch_start_time) AS block_start,
        (b.sch_date + b.sch_end_time) AS block_end
    FROM public.schedule b
    JOIN pg_temp._p25_anchor a
      ON b.sch_date BETWEEN (a.ref_date + 1) AND (a.ref_date + 14)
    WHERE b.psy_id = 25
      AND b.sch_end_time > b.sch_start_time
    UNION ALL
    SELECT
        d.slot_date,
        (d.slot_date + r.srb_start_time) AS block_start,
        (d.slot_date + r.srb_end_time) AS block_end
    FROM window_dates d
    JOIN public.schedule_recurring_blocks r
      ON r.psy_id = 25
     AND r.srb_active = true
     AND r.srb_day_of_week = EXTRACT(ISODOW FROM d.slot_date)
     AND r.srb_valid_from <= d.slot_date
     AND (r.srb_valid_until IS NULL OR r.srb_valid_until >= d.slot_date)
     AND r.srb_end_time > r.srb_start_time
    WHERE NOT EXISTS (
        SELECT 1 FROM public.schedule b
        WHERE b.psy_id = 25
          AND b.sch_date = d.slot_date
          AND b.sch_start_time < r.srb_end_time
          AND b.sch_end_time > r.srb_start_time
    )
),
candidate_slots AS (
    SELECT DISTINCT
        ab.slot_date,
        gs.local_start,
        gs.local_start + interval '40 minutes' AS local_end,
        (gs.local_start AT TIME ZONE 'America/Bogota') AS start_at,
        ((gs.local_start + interval '40 minutes') AT TIME ZONE 'America/Bogota') AS end_at
    FROM availability_blocks ab
    CROSS JOIN LATERAL generate_series(
        ab.block_start,
        ab.block_end - interval '40 minutes',
        interval '40 minutes'
    ) AS gs(local_start)
),
free_slots AS (
    SELECT
        cs.slot_date,
        cs.local_start::time AS start_time,
        cs.local_end::time AS end_time,
        cs.start_at,
        cs.end_at,
        ROW_NUMBER() OVER (PARTITION BY cs.slot_date ORDER BY cs.local_start) AS rank_in_day
    FROM candidate_slots cs
    WHERE cs.local_end::date = cs.slot_date
      AND cs.local_end > cs.local_start
      AND NOT EXISTS (
          SELECT 1 FROM public.schedule_occupancy o
          WHERE o.psy_id = 25
            AND o.occ_date = cs.slot_date
            AND (o.occ_date + o.occ_start_time) < cs.local_end
            AND (o.occ_date + o.occ_end_time) > cs.local_start
      )
      AND NOT EXISTS (
          SELECT 1 FROM public.appointments a
          WHERE a.psy_id = 25
            AND a.app_state IN ('asignada', 'confirmada', 'realizada')
            AND a.app_date IS NOT NULL
            AND a.app_duration IS NOT NULL
            AND a.app_date < cs.end_at
            AND a.app_date + (a.app_duration || ' minutes')::interval > cs.start_at
      )
)
SELECT
    ROW_NUMBER() OVER (ORDER BY rank_in_day ASC, slot_date ASC, start_time ASC) AS assign_idx,
    slot_date,
    start_time,
    end_time,
    start_at
FROM free_slots;

-- Verifica que haya suficientes franjas libres para los pacientes pendientes
DO $$
DECLARE
    v_needed integer;
    v_avail  integer;
BEGIN
    SELECT COUNT(*) INTO v_needed FROM pg_temp._p25_pending_patients;
    SELECT COUNT(*) INTO v_avail  FROM pg_temp._p25_free_slots;
    IF v_avail < v_needed THEN
        RAISE EXCEPTION 'Solo hay % franjas libres para psy_id = 25 en los próximos 14 días, se requieren %.', v_avail, v_needed;
    END IF;
END
$$;

-- =============================================================================
-- 5. INSERTAR LAS 25 CITAS ASIGNADAS + OCUPACIÓN + HISTORIAL + ACEPTACIONES
-- =============================================================================

CREATE TEMP TABLE _p25_sec ON COMMIT DROP AS
SELECT u.use_id AS sec_id
FROM public.users u
JOIN public.person_rol pr ON pr.per_id = u.use_id AND pr.rol_id = 1 AND pr.pr_active = true
JOIN public.person p ON p.per_id = u.use_id AND p.per_state = 'activo'
ORDER BY u.use_id ASC
LIMIT 1;

CREATE TEMP TABLE _p25_inserted_apps (
    app_id      integer PRIMARY KEY,
    req_id      integer NOT NULL,
    pat_dep_id  integer,
    app_date    timestamptz NOT NULL,
    created_at  timestamptz NOT NULL
) ON COMMIT DROP;

WITH ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_discard_reason,
        app_created_at, app_duration, cp_id, app_kind, app_calendar_event_id,
        app_referred_from_app_id, app_referred_to_psy_id, app_referral_reason
    )
    SELECT
        25,
        (SELECT sec_id FROM pg_temp._p25_sec LIMIT 1),
        pp.req_id,
        pp.pat_per_id,
        pp.pat_dep_id,
        fs.start_at,
        'asignada',
        pp.app_type,
        pp.app_reason,
        NULL,
        pp.per_created_at + interval '15 minutes',
        40,
        NULL,
        'valoracion',
        NULL,
        NULL,
        NULL,
        NULL
    FROM pg_temp._p25_pending_patients pp
    JOIN pg_temp._p25_free_slots fs ON fs.assign_idx = pp.assign_idx
    ORDER BY fs.start_at
    RETURNING app_id, req_id, app_patient_dependent_id, app_date, app_created_at
)
INSERT INTO pg_temp._p25_inserted_apps (app_id, req_id, pat_dep_id, app_date, created_at)
SELECT app_id, req_id, app_patient_dependent_id, app_date, app_created_at
FROM ins;

-- 5a. Ocupación de agenda (schedule_occupancy) para las 25 citas asignadas
INSERT INTO public.schedule_occupancy (
    psy_id, app_id, occ_date, occ_start_time, occ_end_time, source_type, created_at
)
SELECT
    25,
    ia.app_id,
    (ia.app_date AT TIME ZONE 'America/Bogota')::date,
    (ia.app_date AT TIME ZONE 'America/Bogota')::time,
    ((ia.app_date + interval '40 minutes') AT TIME ZONE 'America/Bogota')::time,
    'appointment',
    ia.created_at
FROM pg_temp._p25_inserted_apps ia
ON CONFLICT (app_id) DO NOTHING;

-- 5b. Historial de asignación (solo si existe un secretario activo en public.users)
INSERT INTO public.appointment_assignment_history (
    app_id, old_psy_id, new_psy_id, sec_id, aah_changed_at, aah_reason
)
SELECT
    ia.app_id,
    NULL,
    25,
    s.sec_id,
    ia.created_at + interval '10 minutes',
    'Asignación inicial de valoración para pruebas (lote psy_id=25)'
FROM pg_temp._p25_inserted_apps ia
CROSS JOIN pg_temp._p25_sec s
WHERE NOT EXISTS (
    SELECT 1 FROM public.appointment_assignment_history h
    WHERE h.app_id = ia.app_id AND h.new_psy_id = 25 AND h.old_psy_id IS NULL
);

-- 5c. Aceptaciones de política (data_treatment + privacy_policy) usando policy_documents existentes
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    ia.req_id,
    NULL,
    NULL,
    pd.pd_id,
    ia.created_at,
    '181.50.45.' || (10 + (ia.app_id % 200))::text,
    ia.app_id,
    'web',
    NULL
FROM pg_temp._p25_inserted_apps ia
JOIN (
    SELECT DISTINCT ON (pd_type) pd_id
    FROM public.policy_documents
    WHERE pd_type IN ('data_treatment', 'privacy_policy')
    ORDER BY pd_type, pd_effective_from DESC, pd_id DESC
) pd ON true
ON CONFLICT (app_id, pd_id) WHERE (app_id IS NOT NULL) DO NOTHING;

-- 5d. Consentimiento de menor (dependent_consent) para las 10 citas de dependientes
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    ia.req_id,
    ia.pat_dep_id,
    NULL,
    pd.pd_id,
    ia.created_at,
    '181.50.45.' || (10 + (ia.app_id % 200))::text,
    ia.app_id,
    'web',
    NULL
FROM pg_temp._p25_inserted_apps ia
JOIN (
    SELECT pd_id
    FROM public.policy_documents
    WHERE pd_type = 'dependent_consent'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
WHERE ia.pat_dep_id IS NOT NULL
ON CONFLICT (app_id, pd_id) WHERE (app_id IS NOT NULL) DO NOTHING;

-- =============================================================================
-- 6. SINCRONIZACIÓN FINAL DE SECUENCIAS
-- =============================================================================

SELECT setval(pg_get_serial_sequence('public.person', 'per_id'),
              GREATEST(COALESCE((SELECT MAX(per_id) FROM public.person), 1), 1),
              (SELECT MAX(per_id) IS NOT NULL FROM public.person));
SELECT setval(pg_get_serial_sequence('public.dependents', 'dep_id'),
              GREATEST(COALESCE((SELECT MAX(dep_id) FROM public.dependents), 1), 1),
              (SELECT MAX(dep_id) IS NOT NULL FROM public.dependents));
SELECT setval(pg_get_serial_sequence('public.schedule', 'sch_id'),
              GREATEST(COALESCE((SELECT MAX(sch_id) FROM public.schedule), 1), 1),
              (SELECT MAX(sch_id) IS NOT NULL FROM public.schedule));
SELECT setval(pg_get_serial_sequence('public.appointments', 'app_id'),
              GREATEST(COALESCE((SELECT MAX(app_id) FROM public.appointments), 1), 1),
              (SELECT MAX(app_id) IS NOT NULL FROM public.appointments));
SELECT setval(pg_get_serial_sequence('public.appointment_assignment_history', 'aah_id'),
              GREATEST(COALESCE((SELECT MAX(aah_id) FROM public.appointment_assignment_history), 1), 1),
              (SELECT MAX(aah_id) IS NOT NULL FROM public.appointment_assignment_history));
SELECT setval(pg_get_serial_sequence('public.schedule_occupancy', 'occ_id'),
              GREATEST(COALESCE((SELECT MAX(occ_id) FROM public.schedule_occupancy), 1), 1),
              (SELECT MAX(occ_id) IS NOT NULL FROM public.schedule_occupancy));
SELECT setval(pg_get_serial_sequence('public.policy_acceptance', 'pa_id'),
              GREATEST(COALESCE((SELECT MAX(pa_id) FROM public.policy_acceptance), 1), 1),
              (SELECT MAX(pa_id) IS NOT NULL FROM public.policy_acceptance));

COMMIT;
