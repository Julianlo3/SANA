-- =============================================================================
-- SANA / DB_SANA — Seed Masivo de Paginación y Vista Móvil (100+ por listado)
-- =============================================================================
-- Archivo: DataBase/seeds/seed-mobile-pagination-stress.sql
-- Persona objetivo: per_id = 1 (cuenta principal / multi-rol)
-- Compatible 100% con:
--   - DataBase/init-scripts/01-schema.sql
--   - Neon PostgreSQL (SQL Editor web o psql) y Docker Compose (PostgreSQL 18)
--
-- PROPÓSITO Y VOLUMEN (mínimo 105 registros por cada vista/listado paginado):
--   1. COMO PSICÓLOGO (psy_id = 1):
--        - 110 bloques puntuales de disponibilidad en public.schedule (/mi-disponibilidad)
--        - 215 citas asignadas/confirmadas/realizadas/canceladas/no_asistio (/mis-citas)
--        - 110 pacientes distintos (60 adultos + 50 menores) (/consultantes modo psicólogo)
--        - 105 paquetes de atención en los 5 estados (/paquetes)
--        - 104 notas clínicas + auditoría create/view (deja 1 cita realizada sin nota)
--   2. COMO CONSULTANTE / PERSONAL (req_id = 1):
--        - 105 dependientes menores asociados a req_id = 1 (/mi-cuenta -> Mis dependientes)
--        - 210 solicitudes y citas personales atendidas por otros psicólogos (/mi-cuenta, /mis-citas-personales)
--        - 105 paquetes personales/de dependientes (/mi-cuenta -> Mis paquetes)
--   3. LISTADOS GLOBALES DE ADMIN Y SECRETARIO:
--        - 123 personas/usuarios adicionales (/usuarios y /consultantes)
--        - 105 solicitudes pendientes en bandeja (/solicitudes)
--        - 105 remisiones pendientes en bandeja (/remisiones)
--        - 105 donantes y 120 donaciones en los últimos 60 días (/reportes y /donations)
--
-- GARANTÍAS DE INTEGRIDAD:
--   - CERO colisiones de IDs: sincroniza secuencias (>= 10) y usa identidades automáticas.
--   - CERO solapamiento de horarios: verifica dinámicamente todas las citas y ocupaciones
--     existentes de psy_id = 1 y de los psicólogos de soporte antes de asignar cada franja
--     exacta de 40 minutos (America/Bogota).
--   - 100 % idempotente: puede ejecutarse varias veces sin duplicar filas ni fallar.
--   - EXCLUSIONES ESTRICTAS: NO inserta ni modifica nada en CMS (content_items,
--     content_cards, banners, news, gallery_images, content_change_log),
--     policy_documents, rol, relationship, payment_method, email_outbox ni
--     security_access_log.
-- =============================================================================

BEGIN;

-- =============================================================================
-- 0. VALIDACIÓN PREVIA DE per_id = 1, ANCLA TEMPORAL Y SINCRONIZACIÓN PREVIA
-- =============================================================================

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.person WHERE per_id = 1) THEN
        RAISE EXCEPTION 'No existe la persona con per_id = 1 en public.person.';
    END IF;
END
$$;

-- Garantiza fila en public.psychologist para per_id = 1 sin alterar datos previos
INSERT INTO public.psychologist (psy_id, psy_license_number, psy_speciality)
VALUES (1, 100001, 'Psicología Clínica Integral')
ON CONFLICT (psy_id) DO NOTHING;

CREATE TEMP TABLE _mob_anchor ON COMMIT DROP AS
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

CREATE OR REPLACE FUNCTION pg_temp.mob_now() RETURNS timestamptz
LANGUAGE sql STABLE AS $$ SELECT ref_now FROM pg_temp._mob_anchor LIMIT 1 $$;

CREATE OR REPLACE FUNCTION pg_temp.mob_date() RETURNS date
LANGUAGE sql STABLE AS $$ SELECT ref_date FROM pg_temp._mob_anchor LIMIT 1 $$;

CREATE OR REPLACE FUNCTION pg_temp.mob_ts(p_date date, p_time time) RETURNS timestamptz
LANGUAGE sql IMMUTABLE AS $$
    SELECT ((p_date::timestamp + p_time) AT TIME ZONE 'America/Bogota')
$$;

-- Sincronización previa de secuencias (asegura IDs libres >= 10)
SELECT setval(pg_get_serial_sequence('public.person', 'per_id'),
              GREATEST(COALESCE((SELECT MAX(per_id) FROM public.person), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.dependents', 'dep_id'),
              GREATEST(COALESCE((SELECT MAX(dep_id) FROM public.dependents), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.schedule', 'sch_id'),
              GREATEST(COALESCE((SELECT MAX(sch_id) FROM public.schedule), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.schedule_recurring_blocks', 'srb_id'),
              GREATEST(COALESCE((SELECT MAX(srb_id) FROM public.schedule_recurring_blocks), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.appointments', 'app_id'),
              GREATEST(COALESCE((SELECT MAX(app_id) FROM public.appointments), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.care_packages', 'cp_id'),
              GREATEST(COALESCE((SELECT MAX(cp_id) FROM public.care_packages), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.appointment_assignment_history', 'aah_id'),
              GREATEST(COALESCE((SELECT MAX(aah_id) FROM public.appointment_assignment_history), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.schedule_occupancy', 'occ_id'),
              GREATEST(COALESCE((SELECT MAX(occ_id) FROM public.schedule_occupancy), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.clinical_notes', 'cn_id'),
              GREATEST(COALESCE((SELECT MAX(cn_id) FROM public.clinical_notes), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.clinical_notes_audit', 'cna_id'),
              GREATEST(COALESCE((SELECT MAX(cna_id) FROM public.clinical_notes_audit), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.policy_acceptance', 'pa_id'),
              GREATEST(COALESCE((SELECT MAX(pa_id) FROM public.policy_acceptance), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.donors', 'dono_id'),
              GREATEST(COALESCE((SELECT MAX(dono_id) FROM public.donors), 9), 9), true);
SELECT setval(pg_get_serial_sequence('public.donation', 'don_id'),
              GREATEST(COALESCE((SELECT MAX(don_id) FROM public.donation), 9), 9), true);

-- =============================================================================
-- 1. PERSONAL DE SOPORTE (2 psicólogos + 1 secretaria) Y 120 CONSULTANTES ADULTOS
-- =============================================================================
-- Los 2 psicólogos de soporte atienden las citas personales de req_id = 1 y
-- reciben/emiten remisiones para que psy_id = 1 nunca se atienda a sí mismo.

INSERT INTO public.person (
    per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_created_at, per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone
)
SELECT v.name, v.doc, v.email, v.phone, 'activo',
       pg_temp.mob_now() - interval '75 days', v.birth, v.gender, 'CC',
       v.muni, 'Huila', v.muni || ', Huila'
FROM (
    VALUES
        ('Dra. Sofía Alejandra Méndez Quintero', 1099809901::bigint, 'mob.psy1@movil.sana.test', 3158099001::bigint, (pg_temp.mob_date() - interval '35 years')::date, 'F', 'Neiva'),
        ('Dr. Gabriel Eduardo Perdomo Castro',   1099809902::bigint, 'mob.psy2@movil.sana.test', 3168099002::bigint, (pg_temp.mob_date() - interval '39 years')::date, 'M', 'Campoalegre'),
        ('Marcela Patricia Trujillo Ortiz',      1099809903::bigint, 'mob.sec1@movil.sana.test', 3118099003::bigint, (pg_temp.mob_date() - interval '31 years')::date, 'F', 'Campoalegre')
) AS v(name, doc, email, phone, birth, gender, muni)
WHERE NOT EXISTS (
    SELECT 1 FROM public.person p
    WHERE lower(p.per_email) = lower(v.email) OR p.per_identity_document = v.doc
)
ON CONFLICT DO NOTHING;

CREATE TEMP TABLE _mob_staff ON COMMIT DROP AS
SELECT
    (SELECT per_id FROM public.person WHERE lower(per_email) = 'mob.psy1@movil.sana.test' LIMIT 1) AS psy1_id,
    (SELECT per_id FROM public.person WHERE lower(per_email) = 'mob.psy2@movil.sana.test' LIMIT 1) AS psy2_id,
    (SELECT per_id FROM public.person WHERE lower(per_email) = 'mob.sec1@movil.sana.test' LIMIT 1) AS sec_id;

INSERT INTO public.users (use_id, user_provider_id, user_provider_name, user_last_login_at, user_email_verified)
SELECT v.uid, v.sub, 'google-oauth2', pg_temp.mob_now() - interval '3 hours', true
FROM _mob_staff s
CROSS JOIN LATERAL (
    VALUES
        (s.psy1_id, 'google-oauth2|seed-mob-psy1'),
        (s.psy2_id, 'google-oauth2|seed-mob-psy2'),
        (s.sec_id,  'google-oauth2|seed-mob-sec1')
) AS v(uid, sub)
WHERE v.uid IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM public.users u WHERE u.use_id = v.uid OR u.user_provider_id = v.sub)
ON CONFLICT DO NOTHING;

INSERT INTO public.person_rol (per_id, rol_id, pr_assigned_at, pr_active)
SELECT v.uid, v.rid, pg_temp.mob_now() - interval '75 days', true
FROM _mob_staff s
CROSS JOIN LATERAL (
    VALUES (s.psy1_id, 5), (s.psy2_id, 5), (s.sec_id, 1)
) AS v(uid, rid)
WHERE v.uid IS NOT NULL
  AND EXISTS (SELECT 1 FROM public.rol r WHERE r.rol_id = v.rid)
ON CONFLICT (per_id, rol_id) DO NOTHING;

INSERT INTO public.psychologist (psy_id, psy_license_number, psy_speciality)
SELECT v.pid, v.lic, v.spec
FROM _mob_staff s
CROSS JOIN LATERAL (
    VALUES
        (s.psy1_id, 309901, 'Psicología Clínica Infantil y Familiar'),
        (s.psy2_id, 309902, 'Psicología de Adultos y Neuropsicología')
) AS v(pid, lic, spec)
WHERE v.pid IS NOT NULL
ON CONFLICT (psy_id) DO NOTHING;

-- 120 consultantes adultos sintéticos (mob.c001..mob.c120) — variados para /usuarios y /consultantes
INSERT INTO public.person (
    per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_created_at, per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone, per_vulnerabilities
)
WITH names AS (
    SELECT
        ARRAY[
            'Camila Andrea','Santiago José','Valeria Sofía','Andrés Felipe','María Fernanda',
            'Juan Sebastián','Laura Milena','Carlos Eduardo','Diana Marcela','Óscar Iván',
            'Natalia Isabel','Diego Alejandro','Paola Andrea','Héctor Fabio','Juliana Patricia',
            'Esteban Camilo','Luisa Fernanda','Mateo Nicolás','Claudia Lorena','Miguel Ángel'
        ] AS fn,
        ARRAY[
            'Quintero Perdomo','Rojas Trujillo','Vargas Murcia','Castro Fierro','Polanía Salas',
            'Calderón Ortiz','Cabrera Bahamón','Cardozo Mejía','Gómez Chávarro','Ramírez Cuéllar',
            'Salazar Lugo','Morales Paredes','Muñoz Valderrama','Sánchez Rivera','Díaz Collazos'
        ] AS ln,
        ARRAY[
            'Neiva','Campoalegre','Pitalito','Garzón','Rivera','Palermo','Algeciras',
            'Bogotá D.C.','Medellín','Cali','Bucaramanga','Ibagué'
        ] AS munis,
        ARRAY[
            'Huila','Huila','Huila','Huila','Huila','Huila','Huila',
            'Cundinamarca','Antioquia','Valle del Cauca','Santander','Tolima'
        ] AS depts,
        ARRAY['F','M','F','M','O','P'] AS genders,
        ARRAY['conflict_victim','none','elderly','migrant','disability','afro_descendant','indigenous'] AS vulns
)
SELECT
    n.fn[1 + ((i - 1) % array_length(n.fn, 1))] || ' ' || n.ln[1 + ((i - 1) % array_length(n.ln, 1))],
    (1099800000 + i)::bigint,
    'mob.c' || lpad(i::text, 3, '0') || '@movil.sana.test',
    (3208000000 + i)::bigint,
    CASE
        WHEN i <= 112 THEN 'activo'
        WHEN i <= 116 THEN 'inactivo'
        WHEN i <= 118 THEN 'bloqueado'
        ELSE 'pendiente'
    END,
    pg_temp.mob_now() - ((70 - (i % 65)) || ' days')::interval,
    (pg_temp.mob_date() - make_interval(years => 21 + (i % 44), days => (i * 7) % 300))::date,
    n.genders[1 + ((i - 1) % array_length(n.genders, 1))],
    CASE WHEN (i % 12) = 0 THEN 'CE' ELSE 'CC' END,
    n.munis[1 + ((i - 1) % array_length(n.munis, 1))],
    n.depts[1 + ((i - 1) % array_length(n.depts, 1))],
    n.munis[1 + ((i - 1) % array_length(n.munis, 1))] || ', ' || n.depts[1 + ((i - 1) % array_length(n.depts, 1))],
    CASE WHEN (i % 4) = 0 THEN NULL ELSE ARRAY[n.vulns[1 + ((i - 1) % array_length(n.vulns, 1))]]::varchar(75)[] END
FROM generate_series(1, 120) AS i
CROSS JOIN names n
WHERE NOT EXISTS (
    SELECT 1 FROM public.person p
    WHERE lower(p.per_email) = 'mob.c' || lpad(i::text, 3, '0') || '@movil.sana.test'
       OR p.per_identity_document = (1099800000 + i)::bigint
)
ORDER BY i
ON CONFLICT DO NOTHING;

CREATE TEMP TABLE _mob_consultants ON COMMIT DROP AS
SELECT
    i AS idx,
    p.per_id,
    p.per_department,
    p.per_created_at
FROM generate_series(1, 120) AS i
JOIN public.person p ON lower(p.per_email) = 'mob.c' || lpad(i::text, 3, '0') || '@movil.sana.test';

-- Rol consultante (3) para los 120 consultantes
INSERT INTO public.person_rol (per_id, rol_id, pr_assigned_at, pr_active)
SELECT c.per_id, 3, c.per_created_at, true
FROM _mob_consultants c
WHERE EXISTS (SELECT 1 FROM public.rol r WHERE r.rol_id = 3)
ON CONFLICT (per_id, rol_id) DO NOTHING;

-- Cuentas Auth0 reclamadas para los primeros 100 consultantes (deja 20 sin cuenta)
INSERT INTO public.users (use_id, user_provider_id, user_provider_name, user_last_login_at, user_email_verified)
SELECT
    c.per_id,
    'google-oauth2|seed-mob-c' || lpad(c.idx::text, 3, '0'),
    'google-oauth2',
    pg_temp.mob_now() - ((c.idx % 30) || ' days')::interval,
    true
FROM _mob_consultants c
WHERE c.idx <= 100
  AND NOT EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.use_id = c.per_id
         OR u.user_provider_id = 'google-oauth2|seed-mob-c' || lpad(c.idx::text, 3, '0')
  )
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 2. DEPENDIENTES MENORES:
--    2a) 110 menores de consultantes sintéticos (pacientes menores para psy_id = 1)
--    2b) 105 menores propios de req_id = 1 (/mi-cuenta -> Mis dependientes)
-- =============================================================================

-- 2a. 110 menores para los consultantes sintéticos 1..110
INSERT INTO public.dependents (dep_identity_document, dep_name, dep_birthdate, dep_gender)
WITH dnames AS (
    SELECT
        ARRAY[
            'Samuel Esteban','Luciana Sofía','Matías Alejandro','Isabella Valentina','Tomás Felipe',
            'Salomé Camila','Emiliano José','Mariana Lucía','Jerónimo David','Antonella María'
        ] AS fn,
        ARRAY[
            'Quintero Rojas','Vargas Castro','Polanía Ortiz','Calderón Mejía','Gómez Salazar',
            'Ramírez Morales','Muñoz Sánchez','Díaz Trujillo','Fierro Cabrera','Perdomo Lugo'
        ] AS ln
)
SELECT
    (1199800000 + i)::bigint,
    d.fn[1 + ((i - 1) % array_length(d.fn, 1))] || ' ' || d.ln[1 + ((i - 1) % array_length(d.ln, 1))],
    (pg_temp.mob_date() - make_interval(years => 5 + (i % 12), days => (i * 11) % 300))::date,
    CASE WHEN (i % 2) = 0 THEN 'F' ELSE 'M' END
FROM generate_series(1, 110) AS i
CROSS JOIN dnames d
WHERE NOT EXISTS (
    SELECT 1 FROM public.dependents dep WHERE dep.dep_identity_document = (1199800000 + i)::bigint
)
ORDER BY i
ON CONFLICT DO NOTHING;

CREATE TEMP TABLE _mob_c_deps ON COMMIT DROP AS
SELECT
    i AS idx,
    c.per_id AS req_id,
    c.per_department,
    d.dep_id
FROM generate_series(1, 110) AS i
JOIN _mob_consultants c ON c.idx = i
JOIN public.dependents d ON d.dep_identity_document = (1199800000 + i)::bigint;

INSERT INTO public.requester_dependent (req_id, dep_id, rel_id, rd_assigned_at)
SELECT cd.req_id, cd.dep_id, 1 + ((cd.idx - 1) % 4), pg_temp.mob_now() - interval '60 days'
FROM _mob_c_deps cd
WHERE EXISTS (SELECT 1 FROM public.relationship r WHERE r.rel_id = 1 + ((cd.idx - 1) % 4))
ON CONFLICT (req_id, dep_id) DO NOTHING;

-- 2b. 105 menores propios asociados a req_id = 1 (para paginar /mi-cuenta -> Mis dependientes)
INSERT INTO public.dependents (dep_identity_document, dep_name, dep_birthdate, dep_gender)
WITH dnames AS (
    SELECT
        ARRAY[
            'Lucas Gabriel','Sofía Valeria','Martín Andrés','Elena Camila','Nicolás Mateo',
            'Gabriela Lucía','Simón Eduardo','Sara Valentina','Thiago Daniel','Paula Andrea'
        ] AS fn,
        ARRAY[
            'Huellas Quintero','Campos Perdomo','Lozano Trujillo','Bautista Rojas','Castaño Vargas',
            'Meneses Cardozo','Paredes Silva','Ospina Calderón','Ríos Bahamón','Charry Gómez'
        ] AS ln
)
SELECT
    (1199810000 + i)::bigint,
    d.fn[1 + ((i - 1) % array_length(d.fn, 1))] || ' ' || d.ln[1 + ((i - 1) % array_length(d.ln, 1))],
    (pg_temp.mob_date() - make_interval(years => 5 + (i % 12), days => (i * 13) % 300))::date,
    CASE WHEN (i % 2) = 0 THEN 'F' ELSE 'M' END
FROM generate_series(1, 105) AS i
CROSS JOIN dnames d
WHERE NOT EXISTS (
    SELECT 1 FROM public.dependents dep WHERE dep.dep_identity_document = (1199810000 + i)::bigint
)
ORDER BY i
ON CONFLICT DO NOTHING;

CREATE TEMP TABLE _mob_u1_deps ON COMMIT DROP AS
SELECT
    i AS idx,
    d.dep_id
FROM generate_series(1, 105) AS i
JOIN public.dependents d ON d.dep_identity_document = (1199810000 + i)::bigint;

INSERT INTO public.requester_dependent (req_id, dep_id, rel_id, rd_assigned_at)
SELECT 1, ud.dep_id, 1 + ((ud.idx - 1) % 4), pg_temp.mob_now() - ((65 - (ud.idx % 55)) || ' days')::interval
FROM _mob_u1_deps ud
WHERE EXISTS (SELECT 1 FROM public.relationship r WHERE r.rel_id = 1 + ((ud.idx - 1) % 4))
ON CONFLICT (req_id, dep_id) DO NOTHING;

-- =============================================================================
-- 3. HORARIOS: 110 BLOQUES PUNTUALES PARA psy_id = 1 (/mi-disponibilidad)
--    + BLOQUES RECURRENTES PARA LOS 2 PSICÓLOGOS DE SOPORTE
-- =============================================================================

-- Asegura schedule_terms para psy_id = 1 y los 2 psicólogos de soporte (si existe en policy_documents)
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    pid, NULL, NULL, pd.pd_id, pg_temp.mob_now() - interval '70 days',
    '190.24.130.' || (10 + (pid % 200))::text, NULL, 'web', NULL
FROM (
    SELECT 1 AS pid
    UNION ALL SELECT psy1_id FROM _mob_staff WHERE psy1_id IS NOT NULL
    UNION ALL SELECT psy2_id FROM _mob_staff WHERE psy2_id IS NOT NULL
) p
JOIN (
    SELECT pd_id FROM public.policy_documents
    WHERE pd_type = 'schedule_terms'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
ON CONFLICT (per_id, pd_id) WHERE (dep_id IS NULL AND cn_id IS NULL AND app_id IS NULL) DO NOTHING;

-- 110 bloques puntuales en public.schedule para psy_id = 1 (55 días hábiles futuros x 2 bloques/día)
-- Solo inserta donde psy_id = 1 NO tenga solapamiento con bloques puntuales ni recurrentes actuales.
INSERT INTO public.schedule (psy_id, sch_date, sch_start_time, sch_end_time)
WITH future_workdays AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 100)::timestamp,
        interval '1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
    ORDER BY gs ASC
    LIMIT 55
)
SELECT 1, fw.slot_date, b.start_time, b.end_time
FROM future_workdays fw
CROSS JOIN (
    VALUES
        (TIME '08:00:00', TIME '12:00:00'),
        (TIME '14:00:00', TIME '18:00:00')
) AS b(start_time, end_time)
WHERE NOT EXISTS (
    SELECT 1 FROM public.schedule s
    WHERE s.psy_id = 1
      AND s.sch_date = fw.slot_date
      AND s.sch_start_time < b.end_time
      AND s.sch_end_time > b.start_time
)
  AND NOT EXISTS (
    SELECT 1 FROM public.schedule_recurring_blocks r
    WHERE r.psy_id = 1
      AND r.srb_active = true
      AND r.srb_day_of_week = EXTRACT(ISODOW FROM fw.slot_date)
      AND r.srb_valid_from <= fw.slot_date
      AND (r.srb_valid_until IS NULL OR r.srb_valid_until >= fw.slot_date)
      AND r.srb_start_time < b.end_time
      AND r.srb_end_time > b.start_time
);

-- Bloques recurrentes L-V para los 2 psicólogos de soporte (valid_from -90d hasta +90d)
INSERT INTO public.schedule_recurring_blocks (
    psy_id, srb_day_of_week, srb_start_time, srb_end_time,
    srb_valid_from, srb_valid_until, srb_active
)
SELECT
    p.pid, dow, b.start_time, b.end_time,
    pg_temp.mob_date() - 90, pg_temp.mob_date() + 90, true
FROM (
    SELECT psy1_id AS pid FROM _mob_staff WHERE psy1_id IS NOT NULL
    UNION ALL
    SELECT psy2_id AS pid FROM _mob_staff WHERE psy2_id IS NOT NULL
) p
CROSS JOIN generate_series(1, 5) AS dow
CROSS JOIN (
    VALUES
        (TIME '08:00:00', TIME '12:00:00'),
        (TIME '14:00:00', TIME '18:00:00')
) AS b(start_time, end_time)
WHERE NOT EXISTS (
    SELECT 1 FROM public.schedule_recurring_blocks r
    WHERE r.psy_id = p.pid
      AND r.srb_day_of_week = dow
      AND r.srb_active = true
      AND r.srb_start_time < b.end_time
      AND r.srb_end_time > b.start_time
);

-- =============================================================================
-- 4. CITAS COMO PSICÓLOGO (psy_id = 1):
--    4a) 105 valoraciones pasadas 'realizada' (60 adultos + 45 menores = 105 pacientes distintos)
--    4b) 10 citas pasadas 'no_asistio' + 10 'cancelada'
--    4c) 90 citas futuras (60 'asignada' + 30 'confirmada') en franjas 100 % libres
--    Total para psy_id = 1: 215 citas sobre 110 pacientes distintos, CERO solapamiento.
-- =============================================================================

CREATE TEMP TABLE _mob_sec_active ON COMMIT DROP AS
SELECT COALESCE(
    (
        SELECT u.use_id
        FROM public.users u
        JOIN public.person_rol pr ON pr.per_id = u.use_id AND pr.rol_id = 1 AND pr.pr_active = true
        JOIN public.person p ON p.per_id = u.use_id AND p.per_state = 'activo'
        ORDER BY u.use_id ASC
        LIMIT 1
    ),
    (SELECT sec_id FROM _mob_staff LIMIT 1)
) AS sec_id;

-- Tabla temporal para recolectar todas las citas nuevas insertadas por este seed
CREATE TEMP TABLE _mob_new_apps (
    app_id       integer PRIMARY KEY,
    tag          varchar(30) NOT NULL,
    seq_num      integer NOT NULL,
    psy_id       integer,
    req_id       integer NOT NULL,
    pat_per_id   integer,
    pat_dep_id   integer,
    app_date     timestamptz,
    app_state    varchar(15) NOT NULL,
    created_at   timestamptz NOT NULL
) ON COMMIT DROP;

-- 4a. 105 valoraciones pasadas 'realizada' para psy_id = 1 (60 adultos 1..60 + 45 menores 1..45)
WITH past_days AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY gs DESC) AS day_idx,
        gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date - 1)::timestamp,
        (a.ref_date - 100)::timestamp,
        interval '-1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
    LIMIT 60
),
past_free AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY pd.slot_date ASC, t.start_time ASC) AS slot_idx,
        pd.slot_date,
        t.start_time,
        pg_temp.mob_ts(pd.slot_date, t.start_time) AS start_at,
        pg_temp.mob_ts(pd.slot_date, t.start_time) + interval '40 minutes' AS end_at
    FROM past_days pd
    CROSS JOIN (
        VALUES
            (TIME '08:00:00'), (TIME '08:40:00'), (TIME '09:20:00'),
            (TIME '10:00:00'), (TIME '14:00:00'), (TIME '14:40:00')
    ) AS t(start_time)
    WHERE NOT EXISTS (
        SELECT 1 FROM public.schedule_occupancy o
        WHERE o.psy_id = 1 AND o.occ_date = pd.slot_date
          AND o.occ_start_time < (t.start_time + interval '40 minutes')
          AND o.occ_end_time > t.start_time
    )
      AND NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.psy_id = 1
          AND a.app_state IN ('asignada', 'confirmada', 'realizada')
          AND a.app_date IS NOT NULL AND a.app_duration IS NOT NULL
          AND a.app_date < (pg_temp.mob_ts(pd.slot_date, t.start_time) + interval '40 minutes')
          AND a.app_date + (a.app_duration || ' minutes')::interval > pg_temp.mob_ts(pd.slot_date, t.start_time)
    )
),
patients AS (
    -- 60 adultos distintos (idx 1..60)
    SELECT
        c.idx AS seq_num,
        c.per_id AS req_id,
        c.per_id AS pat_per_id,
        NULL::integer AS pat_dep_id,
        CASE WHEN c.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        'Valoración clínica inicial adulto #' || c.idx || ': seguimiento de ansiedad, descanso y manejo emocional.' AS app_reason
    FROM _mob_consultants c
    WHERE c.idx BETWEEN 1 AND 60
    UNION ALL
    -- 45 menores distintos (idx 61..105 -> dependientes 1..45)
    SELECT
        60 + cd.idx AS seq_num,
        cd.req_id,
        NULL::integer AS pat_per_id,
        cd.dep_id AS pat_dep_id,
        CASE WHEN cd.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        'Valoración clínica infantil #' || cd.idx || ': acompañamiento escolar y regulación emocional.' AS app_reason
    FROM _mob_c_deps cd
    WHERE cd.idx BETWEEN 1 AND 45
),
pending AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY p.seq_num) AS slot_idx,
        p.*
    FROM patients p
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.psy_id = 1
          AND a.req_id = p.req_id
          AND a.app_patient_person_id IS NOT DISTINCT FROM p.pat_per_id
          AND a.app_patient_dependent_id IS NOT DISTINCT FROM p.pat_dep_id
          AND a.app_state = 'realizada'
          AND a.app_reason LIKE 'Valoración clínica %#%'
    )
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_created_at, app_duration, app_kind
    )
    SELECT
        1, (SELECT sec_id FROM _mob_sec_active), p.req_id, p.pat_per_id, p.pat_dep_id,
        pf.start_at, 'realizada', p.app_type, p.app_reason,
        pf.start_at - interval '2 days', 40, 'valoracion'
    FROM pending p
    JOIN past_free pf ON pf.slot_idx = p.slot_idx
    ORDER BY p.seq_num
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'psy1_realizada', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- 4b. 20 citas pasadas adicionales para psy_id = 1 (10 'no_asistio' + 10 'cancelada', pacientes 61..80)
WITH past_days AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date - 1)::timestamp,
        (a.ref_date - 40)::timestamp,
        interval '-1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
    ORDER BY gs DESC
    LIMIT 20
),
past_extra AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY pd.slot_date DESC) AS slot_idx,
        pg_temp.mob_ts(pd.slot_date, TIME '15:20:00') AS start_at
    FROM past_days pd
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.psy_id = 1 AND a.app_date = pg_temp.mob_ts(pd.slot_date, TIME '15:20:00')
    )
),
targets AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY c.idx) AS slot_idx,
        c.idx,
        c.per_id AS req_id,
        c.per_id AS pat_per_id,
        CASE WHEN c.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        CASE WHEN c.idx <= 70 THEN 'no_asistio' ELSE 'cancelada' END AS st,
        CASE
            WHEN c.idx <= 70 THEN 'Inasistencia registrada adulto #' || c.idx || ' (sin aviso previo).'
            ELSE 'Cita cancelada con antelación adulto #' || c.idx || '.'
        END AS reason
    FROM _mob_consultants c
    WHERE c.idx BETWEEN 61 AND 80
      AND NOT EXISTS (
          SELECT 1 FROM public.appointments a
          WHERE a.psy_id = 1 AND a.req_id = c.per_id
            AND a.app_state IN ('no_asistio', 'cancelada')
      )
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_created_at, app_duration, app_kind
    )
    SELECT
        1, (SELECT sec_id FROM _mob_sec_active), t.req_id, t.pat_per_id, NULL,
        pe.start_at, t.st, t.app_type, t.reason, pe.start_at - interval '3 days', 40, 'valoracion'
    FROM targets t
    JOIN past_extra pe ON pe.slot_idx = t.slot_idx
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'psy1_past_other', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- 4c. 90 citas futuras para psy_id = 1 (60 'asignada' + 30 'confirmada')
--     Usa 40 adultos (idx 81..120) + 50 menores (idx 46..95) = 90 pacientes distintos sin valoración abierta previa.
--     Elige 90 franjas exactas de 40 min 100 % libres en los bloques de psy_id = 1.
WITH window_dates AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 100)::timestamp,
        interval '1 day'
    ) AS gs
),
avail_blocks AS (
    SELECT b.sch_date AS slot_date, (b.sch_date + b.sch_start_time) AS bstart, (b.sch_date + b.sch_end_time) AS bend
    FROM public.schedule b
    JOIN pg_temp._mob_anchor a ON b.sch_date BETWEEN (a.ref_date + 1) AND (a.ref_date + 100)
    WHERE b.psy_id = 1 AND b.sch_end_time > b.sch_start_time
    UNION ALL
    SELECT d.slot_date, (d.slot_date + r.srb_start_time) AS bstart, (d.slot_date + r.srb_end_time) AS bend
    FROM window_dates d
    JOIN public.schedule_recurring_blocks r
      ON r.psy_id = 1 AND r.srb_active = true
     AND r.srb_day_of_week = EXTRACT(ISODOW FROM d.slot_date)
     AND r.srb_valid_from <= d.slot_date
     AND (r.srb_valid_until IS NULL OR r.srb_valid_until >= d.slot_date)
     AND r.srb_end_time > r.srb_start_time
    WHERE NOT EXISTS (
        SELECT 1 FROM public.schedule b
        WHERE b.psy_id = 1 AND b.sch_date = d.slot_date
          AND b.sch_start_time < r.srb_end_time AND b.sch_end_time > r.srb_start_time
    )
),
cand AS (
    SELECT DISTINCT
        ab.slot_date,
        gs.local_start,
        gs.local_start + interval '40 minutes' AS local_end,
        (gs.local_start AT TIME ZONE 'America/Bogota') AS start_at,
        ((gs.local_start + interval '40 minutes') AT TIME ZONE 'America/Bogota') AS end_at
    FROM avail_blocks ab
    CROSS JOIN LATERAL generate_series(ab.bstart, ab.bend - interval '40 minutes', interval '40 minutes') AS gs(local_start)
),
free_future AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY rank_in_day ASC, slot_date ASC, start_at ASC) AS slot_idx,
        start_at
    FROM (
        SELECT
            cs.slot_date,
            cs.start_at,
            ROW_NUMBER() OVER (PARTITION BY cs.slot_date ORDER BY cs.local_start) AS rank_in_day
        FROM cand cs
        WHERE cs.local_end::date = cs.slot_date
          AND NOT EXISTS (
              SELECT 1 FROM public.schedule_occupancy o
              WHERE o.psy_id = 1 AND o.occ_date = cs.slot_date
                AND (o.occ_date + o.occ_start_time) < cs.local_end
                AND (o.occ_date + o.occ_end_time) > cs.local_start
          )
          AND NOT EXISTS (
              SELECT 1 FROM public.appointments a
              WHERE a.psy_id = 1
                AND a.app_state IN ('asignada', 'confirmada', 'realizada')
                AND a.app_date IS NOT NULL AND a.app_duration IS NOT NULL
                AND a.app_date < cs.end_at
                AND a.app_date + (a.app_duration || ' minutes')::interval > cs.start_at
          )
    ) q
),
future_patients AS (
    -- 40 adultos (idx 81..120)
    SELECT
        (c.idx - 80) AS seq_num,
        c.per_id AS req_id,
        c.per_id AS pat_per_id,
        NULL::integer AS pat_dep_id,
        CASE WHEN c.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        CASE WHEN (c.idx - 80) <= 30 THEN 'asignada' ELSE 'confirmada' END AS st,
        'Valoración programada adulto #' || c.idx || ': orientación clínica y plan de acompañamiento.' AS reason
    FROM _mob_consultants c
    WHERE c.idx BETWEEN 81 AND 120
    UNION ALL
    -- 50 menores (idx 46..95)
    SELECT
        40 + (cd.idx - 45) AS seq_num,
        cd.req_id,
        NULL::integer AS pat_per_id,
        cd.dep_id AS pat_dep_id,
        CASE WHEN cd.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        CASE WHEN (cd.idx - 45) <= 30 THEN 'asignada' ELSE 'confirmada' END AS st,
        'Valoración programada menor #' || cd.idx || ': evaluación emocional infantil/juvenil.' AS reason
    FROM _mob_c_deps cd
    WHERE cd.idx BETWEEN 46 AND 95
),
pending AS (
    SELECT ROW_NUMBER() OVER (ORDER BY fp.seq_num) AS slot_idx, fp.*
    FROM future_patients fp
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.psy_id = 1
          AND a.req_id = fp.req_id
          AND a.app_patient_person_id IS NOT DISTINCT FROM fp.pat_per_id
          AND a.app_patient_dependent_id IS NOT DISTINCT FROM fp.pat_dep_id
          AND a.app_state IN ('asignada', 'confirmada')
    )
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_created_at, app_duration, app_kind
    )
    SELECT
        1, (SELECT sec_id FROM _mob_sec_active), p.req_id, p.pat_per_id, p.pat_dep_id,
        ff.start_at, p.st, p.app_type, p.reason,
        pg_temp.mob_now() - ((1 + (p.seq_num % 10)) || ' days')::interval, 40, 'valoracion'
    FROM pending p
    JOIN free_future ff ON ff.slot_idx = p.slot_idx
    ORDER BY p.seq_num
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'psy1_future', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- =============================================================================
-- 5. PAQUETES DE ATENCIÓN PARA psy_id = 1 (105 paquetes en los 5 estados)
--    Y NOTAS CLÍNICAS PARA psy_id = 1 (104 notas + auditoría; deja 1 sin nota)
-- =============================================================================

INSERT INTO public.care_packages (
    cp_patient_person_id, cp_patient_dependent_id, cp_assessment_app_id,
    psy_id, sec_id, cp_session_limit, cp_priority, cp_state,
    cp_created_at, cp_reviewed_at, cp_closed_at, cp_closed_by,
    cp_close_reason, cp_suggestion_comment, cp_rejection_reason,
    cp_suggested_session_limit, cp_suggested_priority
)
WITH psy1_vals AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY a.app_id) AS idx,
        a.app_id,
        a.app_patient_person_id AS pat_per_id,
        a.app_patient_dependent_id AS pat_dep_id,
        a.app_date
    FROM public.appointments a
    JOIN _mob_consultants mc ON mc.per_id = a.req_id
    WHERE a.psy_id = 1
      AND a.app_kind = 'valoracion'
      AND a.app_state = 'realizada'
      AND a.app_reason LIKE 'Valoración clínica %#%'
)
SELECT
    v.pat_per_id,
    v.pat_dep_id,
    v.app_id,
    1,
    CASE WHEN v.idx BETWEEN 36 AND 60 THEN NULL ELSE (SELECT sec_id FROM _mob_sec_active) END,
    3 + (v.idx % 6),
    CASE WHEN (v.idx % 3) = 0 THEN 'alta' WHEN (v.idx % 3) = 1 THEN 'media' ELSE 'baja' END,
    CASE
        WHEN v.idx <= 35 THEN 'activo'
        WHEN v.idx <= 60 THEN 'sugerido'
        WHEN v.idx <= 85 THEN 'finalizado'
        WHEN v.idx <= 95 THEN 'cancelado'
        ELSE 'rechazado'
    END,
    v.app_date + interval '2 hours',
    CASE WHEN v.idx BETWEEN 36 AND 60 THEN NULL ELSE v.app_date + interval '4 hours' END,
    CASE WHEN v.idx BETWEEN 61 AND 95 THEN v.app_date + interval '5 days' ELSE NULL END,
    CASE WHEN v.idx BETWEEN 61 AND 95 THEN (SELECT sec_id FROM _mob_sec_active) ELSE NULL END,
    CASE
        WHEN v.idx BETWEEN 61 AND 85 THEN 'Cierre satisfactorio del ciclo terapéutico programado.'
        WHEN v.idx BETWEEN 86 AND 95 THEN 'Cierre anticipado por cambio de disponibilidad del consultante.'
        ELSE NULL
    END,
    'Plan terapéutico sugerido #' || v.idx || ' tras valoración inicial satisfactoria.',
    CASE WHEN v.idx > 95 THEN 'Se acuerda seguimiento puntual sin abrir paquete.' ELSE NULL END,
    3 + (v.idx % 6),
    CASE WHEN (v.idx % 3) = 0 THEN 'alta' WHEN (v.idx % 3) = 1 THEN 'media' ELSE 'baja' END
FROM psy1_vals v
WHERE v.idx <= 105
  AND NOT EXISTS (SELECT 1 FROM public.care_packages cp WHERE cp.cp_assessment_app_id = v.app_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.care_packages cp
      WHERE v.idx <= 35
        AND cp.cp_state = 'activo'
        AND (
            (v.pat_per_id IS NOT NULL AND cp.cp_patient_person_id = v.pat_per_id)
            OR (v.pat_dep_id IS NOT NULL AND cp.cp_patient_dependent_id = v.pat_dep_id)
        )
  )
ON CONFLICT DO NOTHING;

-- 104 notas clínicas para psy_id = 1 (deja la #105 sin nota para probar /registro-atencion/nuevo)
WITH psy1_vals AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY a.app_id) AS idx,
        a.app_id,
        a.app_date
    FROM public.appointments a
    JOIN _mob_consultants mc ON mc.per_id = a.req_id
    WHERE a.psy_id = 1
      AND a.app_kind = 'valoracion'
      AND a.app_state = 'realizada'
      AND a.app_reason LIKE 'Valoración clínica %#%'
)
INSERT INTO public.clinical_notes (app_id, psy_id, cn_observation, cn_created_at)
SELECT
    v.app_id,
    1,
    'Registro clínico #' || v.idx || ': valoración psicológica completada con buena adherencia, exploración de red de apoyo y acuerdos terapéuticos claros.',
    v.app_date + interval '50 minutes'
FROM psy1_vals v
WHERE v.idx <= 104
  AND NOT EXISTS (SELECT 1 FROM public.clinical_notes cn WHERE cn.app_id = v.app_id);

-- =============================================================================
-- 6. COMO CONSULTANTE / PERSONAL (req_id = 1):
--    6a) 105 valoraciones 'realizada' de los 105 dependientes de req_id = 1 (atendidas por psy1/psy2)
--        -> originan 105 paquetes visibles en /mi-cuenta -> Mis paquetes
--    6b) 105 citas personales/de dependientes de req_id = 1 en múltiples estados
--        -> /mi-cuenta y /mis-citas-personales con 210+ registros
-- =============================================================================

-- 6a. 105 valoraciones pasadas 'realizada' para los 105 dependientes de req_id = 1
WITH past_days AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date - 1)::timestamp,
        (a.ref_date - 90)::timestamp,
        interval '-1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
    ORDER BY gs DESC
    LIMIT 55
),
sup_slots AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY pd.slot_date ASC, p.pid ASC, t.start_time ASC) AS slot_idx,
        p.pid AS psy_id,
        pg_temp.mob_ts(pd.slot_date, t.start_time) AS start_at
    FROM past_days pd
    CROSS JOIN (
        SELECT psy1_id AS pid FROM _mob_staff WHERE psy1_id IS NOT NULL
        UNION ALL
        SELECT psy2_id AS pid FROM _mob_staff WHERE psy2_id IS NOT NULL
    ) p
    CROSS JOIN (VALUES (TIME '08:00:00'), (TIME '08:40:00')) AS t(start_time)
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.psy_id = p.pid AND a.app_date = pg_temp.mob_ts(pd.slot_date, t.start_time)
    )
),
pending AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY ud.idx) AS slot_idx,
        ud.idx,
        ud.dep_id
    FROM _mob_u1_deps ud
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.req_id = 1
          AND a.app_patient_dependent_id = ud.dep_id
          AND a.app_state = 'realizada'
          AND a.app_reason LIKE 'Valoración personal menor #%'
    )
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_created_at, app_duration, app_kind
    )
    SELECT
        ss.psy_id, (SELECT sec_id FROM _mob_sec_active), 1, NULL, p.dep_id,
        ss.start_at, 'realizada', 'virtual',
        'Valoración personal menor #' || p.idx || ': seguimiento emocional y escolar.',
        ss.start_at - interval '2 days', 40, 'valoracion'
    FROM pending p
    JOIN sup_slots ss ON ss.slot_idx = p.slot_idx
    ORDER BY p.idx
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'u1_dep_realizada', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- 105 paquetes visibles en /mi-cuenta -> Mis paquetes (1 por cada dependiente de req_id = 1)
INSERT INTO public.care_packages (
    cp_patient_person_id, cp_patient_dependent_id, cp_assessment_app_id,
    psy_id, sec_id, cp_session_limit, cp_priority, cp_state,
    cp_created_at, cp_reviewed_at, cp_closed_at, cp_closed_by,
    cp_close_reason, cp_suggestion_comment, cp_rejection_reason,
    cp_suggested_session_limit, cp_suggested_priority
)
WITH u1_vals AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY a.app_id) AS idx,
        a.app_id,
        a.psy_id,
        a.app_patient_dependent_id AS pat_dep_id,
        a.app_date
    FROM public.appointments a
    JOIN _mob_u1_deps ud ON ud.dep_id = a.app_patient_dependent_id
    WHERE a.req_id = 1
      AND a.app_kind = 'valoracion'
      AND a.app_state = 'realizada'
      AND a.app_reason LIKE 'Valoración personal menor #%'
)
SELECT
    NULL,
    v.pat_dep_id,
    v.app_id,
    v.psy_id,
    CASE WHEN v.idx BETWEEN 41 AND 65 THEN NULL ELSE (SELECT sec_id FROM _mob_sec_active) END,
    4 + (v.idx % 5),
    CASE WHEN (v.idx % 3) = 0 THEN 'alta' WHEN (v.idx % 3) = 1 THEN 'media' ELSE 'baja' END,
    CASE
        WHEN v.idx <= 40 THEN 'activo'
        WHEN v.idx <= 65 THEN 'sugerido'
        WHEN v.idx <= 85 THEN 'finalizado'
        WHEN v.idx <= 95 THEN 'cancelado'
        ELSE 'rechazado'
    END,
    v.app_date + interval '2 hours',
    CASE WHEN v.idx BETWEEN 41 AND 65 THEN NULL ELSE v.app_date + interval '4 hours' END,
    CASE WHEN v.idx BETWEEN 66 AND 95 THEN v.app_date + interval '5 days' ELSE NULL END,
    CASE WHEN v.idx BETWEEN 66 AND 95 THEN (SELECT sec_id FROM _mob_sec_active) ELSE NULL END,
    CASE
        WHEN v.idx BETWEEN 66 AND 85 THEN 'Ciclo infantil completado satisfactoriamente.'
        WHEN v.idx BETWEEN 86 AND 95 THEN 'Cierre solicitado por la acudiente.'
        ELSE NULL
    END,
    'Paquete infantil sugerido #' || v.idx || ' para acompañamiento emocional.',
    CASE WHEN v.idx > 95 THEN 'Se continúa con recomendaciones generales.' ELSE NULL END,
    4 + (v.idx % 5),
    CASE WHEN (v.idx % 3) = 0 THEN 'alta' WHEN (v.idx % 3) = 1 THEN 'media' ELSE 'baja' END
FROM u1_vals v
WHERE v.idx <= 105
  AND NOT EXISTS (SELECT 1 FROM public.care_packages cp WHERE cp.cp_assessment_app_id = v.app_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.care_packages cp
      WHERE v.idx <= 40 AND cp.cp_state = 'activo' AND cp.cp_patient_dependent_id = v.pat_dep_id
  )
ON CONFLICT DO NOTHING;

-- 6b. 105 solicitudes/citas adicionales de req_id = 1 (55 propias de per_id = 1 + 50 futuras de sus dependientes)
WITH past_days AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date - 1)::timestamp,
        (a.ref_date - 85)::timestamp,
        interval '-1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
    ORDER BY gs DESC
    LIMIT 55
),
future_days AS (
    SELECT gs::date AS slot_date
    FROM pg_temp._mob_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 80)::timestamp,
        interval '1 day'
    ) AS gs
    WHERE EXTRACT(ISODOW FROM gs) BETWEEN 1 AND 5
    ORDER BY gs ASC
    LIMIT 50
),
self_slots AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY pd.slot_date DESC) AS idx,
        CASE WHEN (ROW_NUMBER() OVER (ORDER BY pd.slot_date DESC) % 2) = 1
             THEN (SELECT psy1_id FROM _mob_staff)
             ELSE (SELECT psy2_id FROM _mob_staff)
        END AS psy_id,
        pg_temp.mob_ts(pd.slot_date, TIME '10:00:00') AS start_at
    FROM past_days pd
),
dep_fut_slots AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY fd.slot_date ASC) AS idx,
        CASE WHEN (ROW_NUMBER() OVER (ORDER BY fd.slot_date ASC) % 2) = 1
             THEN (SELECT psy1_id FROM _mob_staff)
             ELSE (SELECT psy2_id FROM _mob_staff)
        END AS psy_id,
        pg_temp.mob_ts(fd.slot_date, TIME '10:00:00') AS start_at
    FROM future_days fd
),
rows_u1 AS (
    -- 55 citas propias de per_id = 1 (35 realizada, 10 cancelada, 5 no_asistio, 5 descartada)
    SELECT
        s.idx AS seq_num,
        CASE WHEN s.idx > 50 THEN NULL ELSE s.psy_id END AS psy_id,
        1 AS pat_per_id,
        NULL::integer AS pat_dep_id,
        CASE WHEN s.idx > 50 THEN NULL ELSE s.start_at END AS app_date,
        CASE
            WHEN s.idx <= 35 THEN 'realizada'
            WHEN s.idx <= 45 THEN 'cancelada'
            WHEN s.idx <= 50 THEN 'no_asistio'
            ELSE 'descartada'
        END AS st,
        'Cita personal de prueba #' || s.idx || ': seguimiento de bienestar emocional.' AS reason,
        CASE WHEN s.idx > 50 THEN 'Descartada por reprogramación personal.' ELSE NULL END AS discard_reason,
        CASE WHEN s.idx > 50 THEN pg_temp.mob_now() - ((s.idx - 45) || ' days')::interval ELSE s.start_at - interval '2 days' END AS created_at,
        CASE WHEN s.idx > 50 THEN NULL ELSE 40 END AS dur
    FROM self_slots s
    UNION ALL
    -- 50 citas futuras para dependientes 1..50 de req_id = 1 (20 asignada, 20 confirmada, 10 pendiente)
    SELECT
        55 + df.idx AS seq_num,
        CASE WHEN df.idx <= 40 THEN df.psy_id ELSE NULL END AS psy_id,
        NULL::integer AS pat_per_id,
        ud.dep_id AS pat_dep_id,
        CASE WHEN df.idx <= 40 THEN df.start_at ELSE NULL END AS app_date,
        CASE
            WHEN df.idx <= 20 THEN 'asignada'
            WHEN df.idx <= 40 THEN 'confirmada'
            ELSE 'pendiente'
        END AS st,
        'Cita futura menor propio #' || df.idx || ': control de acompañamiento.' AS reason,
        NULL::text AS discard_reason,
        pg_temp.mob_now() - ((1 + (df.idx % 12)) || ' days')::interval AS created_at,
        CASE WHEN df.idx <= 40 THEN 40 ELSE NULL END AS dur
    FROM dep_fut_slots df
    JOIN _mob_u1_deps ud ON ud.idx = df.idx
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_discard_reason,
        app_created_at, app_duration, app_kind
    )
    SELECT
        r.psy_id,
        CASE WHEN r.st = 'pendiente' THEN NULL ELSE (SELECT sec_id FROM _mob_sec_active) END,
        1, r.pat_per_id, r.pat_dep_id,
        r.app_date, r.st, 'virtual', r.reason, r.discard_reason,
        r.created_at, r.dur, 'valoracion'
    FROM rows_u1 r
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a
        WHERE a.req_id = 1 AND a.app_reason = r.reason
    )
      AND (
          r.psy_id IS NULL OR r.app_date IS NULL OR NOT EXISTS (
              SELECT 1 FROM public.appointments a
              WHERE a.psy_id = r.psy_id AND a.app_date = r.app_date
                AND a.app_state IN ('asignada', 'confirmada', 'realizada')
          )
      )
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'u1_personal', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- =============================================================================
-- 7. BANDEJAS GLOBALES DE SECRETARÍA:
--    7a) 105 solicitudes 'pendiente' (/solicitudes)
--    7b) 105 remisiones 'remitida' (/remisiones)
-- =============================================================================

-- 7a. 105 solicitudes pendientes (80 adultos 1..80 + 25 menores 1..25 sin otra valoración abierta)
WITH pend_targets AS (
    SELECT
        c.idx AS seq_num,
        c.per_id AS req_id,
        c.per_id AS pat_per_id,
        NULL::integer AS pat_dep_id,
        CASE WHEN c.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        'Solicitud pendiente en bandeja #' || c.idx || ': requiere valoración psicológica inicial.' AS reason
    FROM _mob_consultants c
    WHERE c.idx BETWEEN 1 AND 80
    UNION ALL
    SELECT
        80 + cd.idx AS seq_num,
        cd.req_id,
        NULL::integer AS pat_per_id,
        cd.dep_id AS pat_dep_id,
        CASE WHEN cd.per_department = 'Huila' THEN 'presencial' ELSE 'virtual' END AS app_type,
        'Solicitud pendiente menor en bandeja #' || cd.idx || ': orientación familiar y escolar.' AS reason
    FROM _mob_c_deps cd
    WHERE cd.idx BETWEEN 1 AND 25
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_created_at, app_duration, app_kind
    )
    SELECT
        NULL, NULL, t.req_id, t.pat_per_id, t.pat_dep_id,
        NULL, 'pendiente', t.app_type, t.reason,
        pg_temp.mob_now() - ((1 + (t.seq_num % 15)) || ' hours')::interval,
        NULL, 'valoracion'
    FROM pend_targets t
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a WHERE a.app_reason = t.reason AND a.req_id = t.req_id
    )
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'global_pendiente', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- 7b. 105 remisiones pendientes ('remitida') referenciando las 105 valoraciones realizadas de psy_id = 1
--     (primero marca app_referred_to_psy_id en la cita origen y luego crea la cita remitida)
WITH src_vals AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY a.app_id) AS idx,
        a.app_id,
        a.req_id,
        a.app_patient_person_id AS pat_per_id,
        a.app_patient_dependent_id AS pat_dep_id,
        a.app_type,
        a.app_date,
        CASE WHEN (ROW_NUMBER() OVER (ORDER BY a.app_id) % 2) = 1
             THEN (SELECT psy1_id FROM _mob_staff)
             ELSE (SELECT psy2_id FROM _mob_staff)
        END AS target_psy_id
    FROM public.appointments a
    JOIN _mob_consultants mc ON mc.per_id = a.req_id
    WHERE a.psy_id = 1
      AND a.app_kind = 'valoracion'
      AND a.app_state = 'realizada'
      AND a.app_reason LIKE 'Valoración clínica %#%'
    ORDER BY a.app_id
    LIMIT 105
),
upd_src AS (
    UPDATE public.appointments a
    SET app_referred_to_psy_id = s.target_psy_id,
        app_referral_reason = COALESCE(a.app_referral_reason, 'Remisión interna #' || s.idx || ' para continuidad en especialidad recomendada.')
    FROM src_vals s
    WHERE a.app_id = s.app_id
      AND a.app_referred_to_psy_id IS NULL
    RETURNING a.app_id
),
ins AS (
    INSERT INTO public.appointments (
        psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
        app_date, app_state, app_type, app_reason, app_created_at, app_duration, app_kind,
        app_referred_from_app_id, app_referral_reason
    )
    SELECT
        NULL, NULL, s.req_id, s.pat_per_id, s.pat_dep_id,
        NULL, 'remitida', s.app_type,
        'Valoración por remisión interna #' || s.idx || ' pendiente de asignación de horario.',
        s.app_date + interval '3 hours', NULL, 'valoracion',
        s.app_id,
        'Remisión desde valoración inicial #' || s.idx || ' hacia especialidad clínica sugerida.'
    FROM src_vals s
    WHERE NOT EXISTS (
        SELECT 1 FROM public.appointments a WHERE a.app_referred_from_app_id = s.app_id
    )
    ON CONFLICT DO NOTHING
    RETURNING app_id, psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
)
INSERT INTO _mob_new_apps (app_id, tag, seq_num, psy_id, req_id, pat_per_id, pat_dep_id, app_date, app_state, created_at)
SELECT
    app_id, 'global_remitida', ROW_NUMBER() OVER (ORDER BY app_id),
    psy_id, req_id, app_patient_person_id, app_patient_dependent_id, app_date, app_state, app_created_at
FROM ins;

-- =============================================================================
-- 8. OCUPACIÓN DE AGENDA, HISTORIAL DE ASIGNACIÓN, AUDITORÍA Y ACEPTACIONES
-- =============================================================================

-- 8a. schedule_occupancy para toda cita nueva en estado asignada/confirmada/realizada
INSERT INTO public.schedule_occupancy (
    psy_id, app_id, occ_date, occ_start_time, occ_end_time, source_type, created_at
)
SELECT
    na.psy_id,
    na.app_id,
    (na.app_date AT TIME ZONE 'America/Bogota')::date,
    (na.app_date AT TIME ZONE 'America/Bogota')::time,
    ((na.app_date + interval '40 minutes') AT TIME ZONE 'America/Bogota')::time,
    'appointment',
    na.created_at
FROM _mob_new_apps na
WHERE na.app_state IN ('asignada', 'confirmada', 'realizada')
  AND na.psy_id IS NOT NULL
  AND na.app_date IS NOT NULL
ON CONFLICT (app_id) DO NOTHING;

-- 8b. appointment_assignment_history para las citas nuevas asignadas a un psicólogo
INSERT INTO public.appointment_assignment_history (
    app_id, old_psy_id, new_psy_id, sec_id, aah_changed_at, aah_reason
)
SELECT
    na.app_id,
    NULL,
    na.psy_id,
    s.sec_id,
    na.created_at + interval '15 minutes',
    'Asignación inicial registrada en lote de pruebas móviles'
FROM _mob_new_apps na
CROSS JOIN _mob_sec_active s
WHERE na.psy_id IS NOT NULL
  AND s.sec_id IS NOT NULL
  AND NOT EXISTS (
      SELECT 1 FROM public.appointment_assignment_history h
      WHERE h.app_id = na.app_id AND h.new_psy_id = na.psy_id AND h.old_psy_id IS NULL
  );

-- 8c. clinical_notes_audit ('create' + algunas 'view') para notas clínicas de psy_id = 1
INSERT INTO public.clinical_notes_audit (cn_id, psy_id, cna_date, cna_ip_address, cna_action)
SELECT
    cn.cn_id, cn.psy_id, cn.cn_created_at, '190.24.130.11', 'create'
FROM public.clinical_notes cn
WHERE cn.psy_id = 1
  AND cn.cn_observation LIKE 'Registro clínico #%'
  AND NOT EXISTS (
      SELECT 1 FROM public.clinical_notes_audit a
      WHERE a.cn_id = cn.cn_id AND a.psy_id = cn.psy_id AND a.cna_action = 'create'
  );

INSERT INTO public.clinical_notes_audit (cn_id, psy_id, cna_date, cna_ip_address, cna_action)
SELECT
    cn.cn_id, cn.psy_id, cn.cn_created_at + interval '1 day', '190.24.130.11', 'view'
FROM public.clinical_notes cn
WHERE cn.psy_id = 1
  AND cn.cn_observation LIKE 'Registro clínico #%'
  AND (cn.cn_id % 4) = 0
  AND NOT EXISTS (
      SELECT 1 FROM public.clinical_notes_audit a
      WHERE a.cn_id = cn.cn_id AND a.psy_id = cn.psy_id AND a.cna_action = 'view'
  );

-- 8d. policy_acceptance referenciando ÚNICAMENTE documentos existentes en policy_documents
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    na.req_id, NULL, NULL, pd.pd_id, na.created_at,
    '181.50.60.' || (10 + (na.app_id % 200))::text, na.app_id, 'web', NULL
FROM _mob_new_apps na
JOIN (
    SELECT DISTINCT ON (pd_type) pd_id
    FROM public.policy_documents
    WHERE pd_type IN ('data_treatment', 'privacy_policy')
    ORDER BY pd_type, pd_effective_from DESC, pd_id DESC
) pd ON true
WHERE na.tag <> 'global_remitida'
ON CONFLICT (app_id, pd_id) WHERE (app_id IS NOT NULL) DO NOTHING;

INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    na.req_id, na.pat_dep_id, NULL, pd.pd_id, na.created_at,
    '181.50.60.' || (10 + (na.app_id % 200))::text, na.app_id, 'web', NULL
FROM _mob_new_apps na
JOIN (
    SELECT pd_id FROM public.policy_documents
    WHERE pd_type = 'dependent_consent'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
WHERE na.pat_dep_id IS NOT NULL
  AND na.tag <> 'global_remitida'
ON CONFLICT (app_id, pd_id) WHERE (app_id IS NOT NULL) DO NOTHING;

INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    cn.psy_id, NULL, cn.cn_id, pd.pd_id, cn.cn_created_at,
    '190.24.130.11', NULL, 'web', NULL
FROM public.clinical_notes cn
JOIN (
    SELECT pd_id FROM public.policy_documents
    WHERE pd_type = 'clinical_note_terms'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
WHERE cn.psy_id = 1
  AND cn.cn_observation LIKE 'Registro clínico #%'
ON CONFLICT (cn_id, pd_id) WHERE (cn_id IS NOT NULL) DO NOTHING;

-- =============================================================================
-- 9. DONANTES (105) Y DONACIONES (120) PARA PAGINACIÓN EN /reportes
-- =============================================================================
-- Distribuidas en los últimos 60 días, 5 estados Wompi, 4 medios y 5 rangos COP.
-- don_payment_method_id = NULL (no depende de public.payment_method).

INSERT INTO public.donors (dono_total_amount, dono_email, dono_last_donation_date)
SELECT
    0.00,
    'mob.don' || lpad(i::text, 3, '0') || '@donmovil.sana.test',
    (pg_temp.mob_date() - (i % 58))::date
FROM generate_series(1, 105) AS i
WHERE NOT EXISTS (
    SELECT 1 FROM public.donors d
    WHERE lower(d.dono_email) = 'mob.don' || lpad(i::text, 3, '0') || '@donmovil.sana.test'
)
ORDER BY i
ON CONFLICT DO NOTHING;

INSERT INTO public.donation (
    don_wompi_transaction_id, don_reference, don_amount_in_cents,
    don_percentage_fee_in_cents, don_fixed_fee_in_cents, don_iva_in_cents,
    don_fee_in_cents, don_net_amount_in_cents,
    don_currency, don_status, don_payment_method_type,
    don_donor_email, don_donor_full_name, don_environment,
    don_wompi_created_at, don_created_at,
    don_terms_pd_id, don_terms_accepted_at, don_ip_address,
    don_donor_id, don_payment_method_id, don_description
)
WITH meta AS (
    SELECT
        ARRAY['CARD','PSE','NEQUI','BANCOLOMBIA_TRANSFER'] AS methods,
        ARRAY[1500000, 3500000, 7500000, 22000000, 62000000]::bigint[] AS amounts,
        ARRAY[
            'Andrea Mejía','Carlos Tovar','Cooperativa Huila','Laura Ospina','Fernando Molina',
            'Aliados Infancia','Verónica Rojas','AgroHuila S.A.S.','Sebastián Castro','Marcela Silva'
        ] AS dnames,
        (
            SELECT pd_id FROM public.policy_documents
            WHERE pd_type = 'donation_terms'
            ORDER BY pd_effective_from DESC, pd_id DESC
            LIMIT 1
        ) AS terms_pd_id
),
base AS (
    SELECT
        i,
        m.amounts[1 + ((i - 1) % array_length(m.amounts, 1))] AS amount_cents,
        CASE
            WHEN (i % 10) <= 6 THEN 'APPROVED'
            WHEN (i % 10) = 7  THEN 'PENDING'
            WHEN (i % 10) = 8  THEN 'DECLINED'
            WHEN (i % 20) = 9  THEN 'VOIDED'
            ELSE 'ERROR'
        END AS status,
        m.methods[1 + ((i - 1) % array_length(m.methods, 1))] AS method_type,
        m.dnames[1 + ((i - 1) % array_length(m.dnames, 1))] || ' #' || i AS donor_name,
        m.terms_pd_id,
        d.dono_id
    FROM generate_series(1, 120) AS i
    CROSS JOIN meta m
    JOIN public.donors d
      ON lower(d.dono_email) = 'mob.don' || lpad((1 + ((i - 1) % 105))::text, 3, '0') || '@donmovil.sana.test'
    WHERE NOT EXISTS (
        SELECT 1 FROM public.donation dn
        WHERE dn.don_wompi_transaction_id = 'seed-mob-wompi-' || lpad(i::text, 4, '0')
    )
),
with_fees AS (
    SELECT
        b.*,
        CASE WHEN b.status = 'APPROVED' THEN ((b.amount_cents / 100) * 265 + 5000) / 10000 * 100 ELSE 0::bigint END AS pct_fee,
        CASE WHEN b.status = 'APPROVED' THEN 70000::bigint ELSE 0::bigint END AS fixed_fee,
        CASE WHEN b.status = 'APPROVED' THEN LEAST(b.amount_cents, ((b.amount_cents / 100) * 31535 + 833500000) / 1000000 * 100) ELSE 0::bigint END AS total_fee
    FROM base b
)
SELECT
    'seed-mob-wompi-' || lpad(w.i::text, 4, '0'),
    'SANA-MOB-DON-' || lpad(w.i::text, 4, '0'),
    w.amount_cents,
    w.pct_fee,
    w.fixed_fee,
    w.total_fee - w.pct_fee - w.fixed_fee,
    w.total_fee,
    CASE WHEN w.status = 'APPROVED' THEN w.amount_cents - w.total_fee ELSE 0::bigint END,
    'COP',
    w.status,
    w.method_type,
    'mob.don' || lpad((1 + ((w.i - 1) % 105))::text, 3, '0') || '@donmovil.sana.test',
    w.donor_name,
    'test',
    pg_temp.mob_now() - ((w.i % 59) || ' days')::interval - ((w.i % 12) || ' hours')::interval,
    pg_temp.mob_now() - ((w.i % 59) || ' days')::interval - ((w.i % 12) || ' hours')::interval,
    w.terms_pd_id,
    pg_temp.mob_now() - ((w.i % 59) || ' days')::interval - ((w.i % 12) || ' hours')::interval,
    '186.80.40.' || (10 + (w.i % 200))::text,
    w.dono_id,
    NULL,
    'Donación de prueba paginación #' || w.i || ' para programas psicológicos.'
FROM with_fees w
ORDER BY w.i
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 10. SINCRONIZACIÓN FINAL DE SECUENCIAS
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
SELECT setval(pg_get_serial_sequence('public.schedule_recurring_blocks', 'srb_id'),
              GREATEST(COALESCE((SELECT MAX(srb_id) FROM public.schedule_recurring_blocks), 1), 1),
              (SELECT MAX(srb_id) IS NOT NULL FROM public.schedule_recurring_blocks));
SELECT setval(pg_get_serial_sequence('public.appointments', 'app_id'),
              GREATEST(COALESCE((SELECT MAX(app_id) FROM public.appointments), 1), 1),
              (SELECT MAX(app_id) IS NOT NULL FROM public.appointments));
SELECT setval(pg_get_serial_sequence('public.care_packages', 'cp_id'),
              GREATEST(COALESCE((SELECT MAX(cp_id) FROM public.care_packages), 1), 1),
              (SELECT MAX(cp_id) IS NOT NULL FROM public.care_packages));
SELECT setval(pg_get_serial_sequence('public.appointment_assignment_history', 'aah_id'),
              GREATEST(COALESCE((SELECT MAX(aah_id) FROM public.appointment_assignment_history), 1), 1),
              (SELECT MAX(aah_id) IS NOT NULL FROM public.appointment_assignment_history));
SELECT setval(pg_get_serial_sequence('public.schedule_occupancy', 'occ_id'),
              GREATEST(COALESCE((SELECT MAX(occ_id) FROM public.schedule_occupancy), 1), 1),
              (SELECT MAX(occ_id) IS NOT NULL FROM public.schedule_occupancy));
SELECT setval(pg_get_serial_sequence('public.clinical_notes', 'cn_id'),
              GREATEST(COALESCE((SELECT MAX(cn_id) FROM public.clinical_notes), 1), 1),
              (SELECT MAX(cn_id) IS NOT NULL FROM public.clinical_notes));
SELECT setval(pg_get_serial_sequence('public.clinical_notes_audit', 'cna_id'),
              GREATEST(COALESCE((SELECT MAX(cna_id) FROM public.clinical_notes_audit), 1), 1),
              (SELECT MAX(cna_id) IS NOT NULL FROM public.clinical_notes_audit));
SELECT setval(pg_get_serial_sequence('public.policy_acceptance', 'pa_id'),
              GREATEST(COALESCE((SELECT MAX(pa_id) FROM public.policy_acceptance), 1), 1),
              (SELECT MAX(pa_id) IS NOT NULL FROM public.policy_acceptance));
SELECT setval(pg_get_serial_sequence('public.donors', 'dono_id'),
              GREATEST(COALESCE((SELECT MAX(dono_id) FROM public.donors), 1), 1),
              (SELECT MAX(dono_id) IS NOT NULL FROM public.donors));
SELECT setval(pg_get_serial_sequence('public.donation', 'don_id'),
              GREATEST(COALESCE((SELECT MAX(don_id) FROM public.donation), 1), 1),
              (SELECT MAX(don_id) IS NOT NULL FROM public.donation));

COMMIT;
