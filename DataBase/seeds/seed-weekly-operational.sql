-- =============================================================================
-- SANA / DB_SANA — Seed Operativo Incremental (2 meses atrás + 2 semanas agenda)
-- =============================================================================
-- Archivo: DataBase/seeds/seed-weekly-operational.sql
-- Compatible 100% con:
--   - DataBase/init-scripts/01-schema.sql
--   - Neon PostgreSQL (SQL Editor web o psql) y Docker Compose (PostgreSQL 18)
--
-- PROPÓSITO Y ALCANCE:
--   1. Poblar datos operativos realistas de los ÚLTIMOS 2 MESES (~60 días atrás,
--      cubriendo tanto el mes actual como el mes anterior para comparativos en
--      reportes) junto con la disponibilidad de psicólogos para las PRÓXIMAS
--      2 SEMANAS (hoy + 14 días, en zona horaria America/Bogota).
--   2. Iniciar todos los IDs explícitos a partir de 10 (10, 11, 12...) para
--      convivir con registros ya existentes (p. ej. IDs 1..9) Y ser totalmente
--      compatible si ya ejecutaste la versión anterior de este mismo seed.
--   3. Protección anti-colisión y anti-corrupción:
--      - Si un ID >= 10 ya está ocupado por un registro preexistente ajeno a este
--        seed, NO se inserta ni se modifica el registro existente, y las tablas
--        hijas omiten automáticamente cualquier fila que dependiera de ese ID
--        (sin errores de llave foránea ni mezcla con datos reales).
--      - Es 100% idempotente: puede ejecutarse varias veces sin duplicar filas
--        ni lanzar errores.
--   4. EXCLUSIONES ESTRICTAS (NO toca ni inserta filas en):
--      - Contenido institucional CMS: content_items, content_cards, banners,
--        news, gallery_images, content_change_log.
--      - Documentos legales ni catálogos: policy_documents, rol, relationship,
--        payment_method.
--      - Bandeja de correos ni auditoría de seguridad: email_outbox,
--        security_access_log.
--
-- REQUISITOS PREVIOS EN LA BASE DE DATOS:
--   - Esquema creado con DataBase/init-scripts/01-schema.sql.
--   - Catálogos base cargados (rol 1..5 y relationship 1..4 de 02-inserts.sql).
--   - Documentos legales en policy_documents (opcional: si existen, se enlazan
--     automáticamente en policy_acceptance y donation.don_terms_pd_id; si falta
--     alguno, se omite sin fallar).
--
-- ANCLA TEMPORAL (America/Bogota):
--   Por defecto usa la fecha/hora actual de Colombia. Si deseas fijar una fecha
--   determinista antes de ejecutar el bloque, descomenta y ejecuta primero:
--     SET sana.seed_ref_date = '2026-12-02';
-- =============================================================================

BEGIN;

-- =============================================================================
-- 0. ANCLA TEMPORAL Y HELPERS DE FECHAS HÁBILES (pg_temp, sin dejar objetos)
-- =============================================================================

CREATE TEMP TABLE _sem_anchor ON COMMIT DROP AS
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

CREATE OR REPLACE FUNCTION pg_temp.sem_now() RETURNS timestamptz
LANGUAGE sql STABLE AS $$ SELECT ref_now FROM pg_temp._sem_anchor LIMIT 1 $$;

CREATE OR REPLACE FUNCTION pg_temp.sem_date() RETURNS date
LANGUAGE sql STABLE AS $$ SELECT ref_date FROM pg_temp._sem_anchor LIMIT 1 $$;

CREATE OR REPLACE FUNCTION pg_temp.sem_age(p_years integer, p_days integer DEFAULT 0) RETURNS date
LANGUAGE sql STABLE AS $$
    SELECT (ref_date - make_interval(years => p_years, days => p_days))::date
    FROM pg_temp._sem_anchor
    LIMIT 1
$$;

-- n-ésimo día hábil (Lunes-Viernes) estrictamente ANTERIOR a hoy (n=1..45 ≈ últimos 2 meses)
CREATE OR REPLACE FUNCTION pg_temp.sem_past_workday(p_n integer) RETURNS date
LANGUAGE sql STABLE AS $$
    SELECT d::date
    FROM pg_temp._sem_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date - 1)::timestamp,
        (a.ref_date - 90)::timestamp,
        interval '-1 day'
    ) AS d
    WHERE EXTRACT(ISODOW FROM d) BETWEEN 1 AND 5
    ORDER BY d DESC
    OFFSET GREATEST(p_n - 1, 0)
    LIMIT 1
$$;

-- n-ésimo día hábil (Lunes-Viernes) estrictamente POSTERIOR a hoy (n=1..10 = próximas 2 semanas)
CREATE OR REPLACE FUNCTION pg_temp.sem_future_workday(p_n integer) RETURNS date
LANGUAGE sql STABLE AS $$
    SELECT d::date
    FROM pg_temp._sem_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 21)::timestamp,
        interval '1 day'
    ) AS d
    WHERE EXTRACT(ISODOW FROM d) BETWEEN 1 AND 5
    ORDER BY d ASC
    OFFSET GREATEST(p_n - 1, 0)
    LIMIT 1
$$;

-- k-ésimo sábado estrictamente POSTERIOR a hoy (k=1, 2 dentro de las próximas 2 semanas)
CREATE OR REPLACE FUNCTION pg_temp.sem_next_saturday(p_k integer) RETURNS date
LANGUAGE sql STABLE AS $$
    SELECT d::date
    FROM pg_temp._sem_anchor a
    CROSS JOIN LATERAL generate_series(
        (a.ref_date + 1)::timestamp,
        (a.ref_date + 14)::timestamp,
        interval '1 day'
    ) AS d
    WHERE EXTRACT(ISODOW FROM d) = 6
    ORDER BY d ASC
    OFFSET GREATEST(p_k - 1, 0)
    LIMIT 1
$$;

-- Convierte una fecha local + hora local de Colombia a timestamptz
CREATE OR REPLACE FUNCTION pg_temp.sem_ts(p_date date, p_time time) RETURNS timestamptz
LANGUAGE sql IMMUTABLE AS $$
    SELECT ((p_date::timestamp + p_time) AT TIME ZONE 'America/Bogota')
$$;

-- =============================================================================
-- 1. TABLAS TEMPORALES DE REGISTRO DE ENTIDADES PROPIAS DEL SEED
-- =============================================================================

CREATE TEMP TABLE _ok_person (per_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_user (use_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_psychologist (psy_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_dependent (dep_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_appointment (app_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_care_package (cp_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_clinical_note (cn_id integer PRIMARY KEY) ON COMMIT DROP;
CREATE TEMP TABLE _ok_donor (dono_id integer PRIMARY KEY) ON COMMIT DROP;

-- =============================================================================
-- 2. PERSONAS (IDs 10..39), CUENTAS AUTH0, ROLES Y PSICÓLOGOS
-- =============================================================================
-- Personal ficticio (8 personas):
--   10: Administrador
--   11: Secretaria 1
--   12: Psicóloga Infantil y Adolescente (L-V 08:00-12:00, 14:00-18:00)
--   13: Psicólogo Adultos y Trauma       (L-V 09:00-13:00, 14:00-18:00)
--   14: Psicóloga Terapia Familiar       (L-V 08:00-12:00, 13:00-17:00)
--   15: Psicólogo Nuevo sin aceptar schedule_terms (puerta legal)
--   25: Psicólogo Neuropsicología/Juvenil (L-V 08:00-12:00, 14:00-18:00)
--   26: Secretaria 2
-- Consultantes ficticios (22 personas: 16..24 y 27..39):
--   Escalados a lo largo de los últimos 2 meses (-58 días a -3 días).
--   Sin cuenta Auth0 (canales asistidos): 23 (teléfono), 34 (presencial), 39 (whatsapp).

-- 2a. Administrador base del seed (per_id = 10, per_created_by = NULL)
INSERT INTO public.person (
    per_id, per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_update_date, per_created_by, per_created_at,
    per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone, per_vulnerabilities
)
SELECT
    v.per_id, v.per_name, v.per_identity_document, v.per_email, v.per_contact_number,
    v.per_state, v.per_update_date, v.per_created_by, v.per_created_at,
    v.per_birthdate, v.per_gender, v.per_card_type,
    v.per_municipality, v.per_department, v.per_residence_zone, v.per_vulnerabilities
FROM (
    VALUES (
        10, 'Ricardo Andrés Collazos Mejía', 1099700010::bigint,
        'admin.semana@semana.sana.test', 3209700010::bigint,
        'activo', NULL::timestamptz, NULL::integer, pg_temp.sem_now() - interval '62 days',
        pg_temp.sem_age(42, 35), 'M', 'CC',
        'Campoalegre', 'Huila', 'Campoalegre, Huila', NULL::varchar(75)[]
    )
) AS v(
    per_id, per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_update_date, per_created_by, per_created_at,
    per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone, per_vulnerabilities
)
WHERE NOT EXISTS (
    SELECT 1 FROM public.person p
    WHERE p.per_id = v.per_id
       OR lower(p.per_email) = lower(v.per_email)
       OR p.per_identity_document = v.per_identity_document
)
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_person (per_id)
SELECT p.per_id
FROM public.person p
WHERE p.per_id = 10
  AND lower(p.per_email) = 'admin.semana@semana.sana.test'
ON CONFLICT DO NOTHING;

INSERT INTO public.users (use_id, user_provider_id, user_provider_name, user_last_login_at, user_email_verified)
SELECT
    10, 'google-oauth2|seed-semana-0010', 'google-oauth2',
    pg_temp.sem_now() - interval '2 hours', true
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person WHERE per_id = 10)
  AND NOT EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.use_id = 10 OR u.user_provider_id = 'google-oauth2|seed-semana-0010'
  )
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_user (use_id)
SELECT u.use_id
FROM public.users u
WHERE u.use_id = 10
  AND u.user_provider_id = 'google-oauth2|seed-semana-0010'
ON CONFLICT DO NOTHING;

-- 2b. Resto del personal (11..15, 25..26) y consultantes (16..24, 27..39)
INSERT INTO public.person (
    per_id, per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_update_date, per_created_by, per_created_at,
    per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone, per_vulnerabilities
)
SELECT
    v.per_id, v.per_name, v.per_identity_document, v.per_email, v.per_contact_number,
    v.per_state, v.per_update_date,
    CASE
        WHEN v.created_by_admin AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 10)
            THEN 10
        ELSE NULL
    END,
    v.per_created_at,
    v.per_birthdate, v.per_gender, v.per_card_type,
    v.per_municipality, v.per_department, v.per_residence_zone, v.per_vulnerabilities
FROM (
    VALUES
        -- Personal interno (11..15, 25..26)
        (
            11, 'Juliana Patricia Peña Rojas', 1099700011::bigint,
            'secretaria.semana@semana.sana.test', 3119700011::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '62 days',
            pg_temp.sem_age(31, 45), 'F', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', NULL::varchar(75)[]
        ),
        (
            12, 'Valentina Morales Quintero', 1099700012::bigint,
            'psi.valentina@semana.sana.test', 3159700012::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '62 days',
            pg_temp.sem_age(36, 80), 'F', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', NULL::varchar(75)[]
        ),
        (
            13, 'Esteban Camilo Vargas Tovar', 1099700013::bigint,
            'psi.esteban@semana.sana.test', 3169700013::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '62 days',
            pg_temp.sem_age(38, 25), 'M', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', NULL::varchar(75)[]
        ),
        (
            14, 'Carolina Isabel Rojas Fierro', 1099700014::bigint,
            'psi.carolina@semana.sana.test', 3179700014::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '62 days',
            pg_temp.sem_age(34, 110), 'F', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', NULL::varchar(75)[]
        ),
        (
            15, 'Mateo Alejandro Díaz Perdomo', 1099700015::bigint,
            'psi.mateo@semana.sana.test', 3189700015::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '2 days',
            pg_temp.sem_age(30, 60), 'M', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', NULL::varchar(75)[]
        ),
        (
            25, 'Andrés Camilo Benavides Cuéllar', 1099700025::bigint,
            'psi.andres@semana.sana.test', 3199700025::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '60 days',
            pg_temp.sem_age(37, 15), 'M', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', NULL::varchar(75)[]
        ),
        (
            26, 'Natalia Andrea Osorio Valderrama', 1099700026::bigint,
            'secretaria2.semana@semana.sana.test', 3129700026::bigint,
            'activo', NULL::timestamptz, true, pg_temp.sem_now() - interval '58 days',
            pg_temp.sem_age(29, 75), 'F', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', NULL::varchar(75)[]
        ),

        -- Consultantes semana reciente (16..24)
        (
            16, 'Diana Marcela Gómez Trujillo', 1099700016::bigint,
            'diana.gomez@semana.sana.test', 3209700016::bigint,
            'activo', pg_temp.sem_now() - interval '2 days', false, pg_temp.sem_now() - interval '8 days',
            pg_temp.sem_age(35, 90), 'F', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', ARRAY['conflict_victim']::varchar(75)[]
        ),
        (
            17, 'Óscar Eduardo Polanía Castro', 1099700017::bigint,
            'oscar.polania@semana.sana.test', 3209700017::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '8 days',
            pg_temp.sem_age(41, 20), 'M', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', ARRAY['none']::varchar(75)[]
        ),
        (
            18, 'Martha Lucía Cardozo Bahamón', 1099700018::bigint,
            'martha.cardozo@semana.sana.test', 3209700018::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '8 days',
            pg_temp.sem_age(64, 50), 'F', 'CC',
            'Pitalito', 'Huila', 'Pitalito, Huila', ARRAY['elderly']::varchar(75)[]
        ),
        (
            19, 'Andrés Felipe Cárdenas Silva', 1099700019::bigint,
            'andres.cardenas@semana.sana.test', 3209700019::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '7 days',
            pg_temp.sem_age(33, 15), 'M', 'CE',
            'Bogotá D.C.', 'Cundinamarca', 'Bogotá D.C., Cundinamarca', ARRAY['migrant']::varchar(75)[]
        ),
        (
            20, 'Paola Andrea Losada Murcia', 1099700020::bigint,
            'paola.losada@semana.sana.test', 3209700020::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '6 days',
            pg_temp.sem_age(37, 130), 'F', 'CC',
            'Garzón', 'Huila', 'Garzón, Huila', ARRAY['disability']::varchar(75)[]
        ),
        (
            21, 'Luis Carlos Cabrera Ortiz', 1099700021::bigint,
            'luis.cabrera@semana.sana.test', 3209700021::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '5 days',
            pg_temp.sem_age(40, 45), 'M', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', ARRAY['afro_descendant']::varchar(75)[]
        ),
        (
            22, 'Sofía Valentina Muñoz Salas', 1099700022::bigint,
            'sofia.munoz@semana.sana.test', 3209700022::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '7 days',
            pg_temp.sem_age(28, 140), 'O', 'CC',
            'Medellín', 'Antioquia', 'Medellín, Antioquia', NULL::varchar(75)[]
        ),
        (
            23, 'Claudia Milena Fierro Vargas', 1099700023::bigint,
            'claudia.fierro@semana.sana.test', 3209700023::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '6 days',
            pg_temp.sem_age(44, 30), 'F', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', ARRAY['indigenous']::varchar(75)[]
        ),
        (
            24, 'Jorge Iván Bermeo Calderón', 1099700024::bigint,
            'jorge.bermeo@semana.sana.test', 3209700024::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '3 days',
            pg_temp.sem_age(34, 10), 'M', 'CC',
            'Rivera', 'Huila', 'Rivera, Huila', NULL::varchar(75)[]
        ),

        -- Consultantes históricos de los últimos 2 meses (27..39)
        (
            27, 'Lina Marcela Quintero Perdomo', 1099700027::bigint,
            'lina.quintero@semana.sana.test', 3209700027::bigint,
            'activo', pg_temp.sem_now() - interval '20 days', false, pg_temp.sem_now() - interval '60 days',
            pg_temp.sem_age(32, 65), 'F', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', ARRAY['conflict_victim']::varchar(75)[]
        ),
        (
            28, 'Carlos Eduardo Meneses Charry', 1099700028::bigint,
            'carlos.meneses@semana.sana.test', 3209700028::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '57 days',
            pg_temp.sem_age(45, 110), 'M', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', ARRAY['none']::varchar(75)[]
        ),
        (
            29, 'Yolanda Patricia Trujillo Lugo', 1099700029::bigint,
            'yolanda.trujillo@semana.sana.test', 3209700029::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '59 days',
            pg_temp.sem_age(66, 30), 'F', 'CC',
            'Pitalito', 'Huila', 'Pitalito, Huila', ARRAY['elderly']::varchar(75)[]
        ),
        (
            30, 'Miguel Ángel Castaño Ramírez', 1099700030::bigint,
            'miguel.castano@semana.sana.test', 3209700030::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '59 days',
            pg_temp.sem_age(31, 40), 'M', 'CE',
            'Bogotá D.C.', 'Cundinamarca', 'Bogotá D.C., Cundinamarca', ARRAY['migrant']::varchar(75)[]
        ),
        (
            31, 'Sandra Milena Bautista Rojas', 1099700031::bigint,
            'sandra.bautista@semana.sana.test', 3209700031::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '56 days',
            pg_temp.sem_age(39, 85), 'F', 'CC',
            'Garzón', 'Huila', 'Garzón, Huila', ARRAY['disability']::varchar(75)[]
        ),
        (
            32, 'Julián Esteban Salazar Murcia', 1099700032::bigint,
            'julian.salazar@semana.sana.test', 3209700032::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '54 days',
            pg_temp.sem_age(27, 50), 'M', 'CC',
            'Cali', 'Valle del Cauca', 'Cali, Valle del Cauca', ARRAY['afro_descendant']::varchar(75)[]
        ),
        (
            33, 'Ángela Rocío Cabrera Polanía', 1099700033::bigint,
            'angela.cabrera@semana.sana.test', 3209700033::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '48 days',
            pg_temp.sem_age(43, 120), 'F', 'CC',
            'Rivera', 'Huila', 'Rivera, Huila', NULL::varchar(75)[]
        ),
        (
            34, 'Héctor Alirio Gómez Tovar', 1099700034::bigint,
            'hector.gomez@semana.sana.test', 3209700034::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '44 days',
            pg_temp.sem_age(49, 20), 'M', 'CC',
            'Palermo', 'Huila', 'Palermo, Huila', ARRAY['indigenous']::varchar(75)[]
        ),
        (
            35, 'Mónica Liliana Vargas Ortiz', 1099700035::bigint,
            'monica.vargas@semana.sana.test', 3209700035::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '29 days',
            pg_temp.sem_age(30, 95), 'F', 'CC',
            'Medellín', 'Antioquia', 'Medellín, Antioquia', NULL::varchar(75)[]
        ),
        (
            36, 'Fabio Nelson Paredes Sánchez', 1099700036::bigint,
            'fabio.paredes@semana.sana.test', 3209700036::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '29 days',
            pg_temp.sem_age(38, 15), 'M', 'CC',
            'Neiva', 'Huila', 'Neiva, Huila', ARRAY['conflict_victim']::varchar(75)[]
        ),
        (
            37, 'Kelly Johana Morales Fierro', 1099700037::bigint,
            'kelly.morales@semana.sana.test', 3209700037::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '26 days',
            pg_temp.sem_age(33, 145), 'F', 'CC',
            'Campoalegre', 'Huila', 'Campoalegre, Huila', NULL::varchar(75)[]
        ),
        (
            38, 'Daniel Alejandro Ríos Cardozo', 1099700038::bigint,
            'daniel.rios@semana.sana.test', 3209700038::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '28 days',
            pg_temp.sem_age(26, 70), 'O', 'CC',
            'Bucaramanga', 'Santander', 'Bucaramanga, Santander', NULL::varchar(75)[]
        ),
        (
            39, 'Gloria Esperanza Lozano Peña', 1099700039::bigint,
            'gloria.lozano@semana.sana.test', 3209700039::bigint,
            'activo', NULL::timestamptz, false, pg_temp.sem_now() - interval '21 days',
            pg_temp.sem_age(62, 10), 'F', 'CC',
            'Algeciras', 'Huila', 'Algeciras, Huila', ARRAY['elderly']::varchar(75)[]
        )
) AS v(
    per_id, per_name, per_identity_document, per_email, per_contact_number,
    per_state, per_update_date, created_by_admin, per_created_at,
    per_birthdate, per_gender, per_card_type,
    per_municipality, per_department, per_residence_zone, per_vulnerabilities
)
WHERE NOT EXISTS (
    SELECT 1 FROM public.person p
    WHERE p.per_id = v.per_id
       OR lower(p.per_email) = lower(v.per_email)
       OR p.per_identity_document = v.per_identity_document
)
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_person (per_id)
SELECT p.per_id
FROM public.person p
WHERE p.per_id BETWEEN 10 AND 39
  AND lower(p.per_email) LIKE '%@semana.sana.test'
ON CONFLICT DO NOTHING;

-- 2c. Cuentas Auth0 reclamadas (users) — 23, 34 y 39 quedan sin cuenta (canales asistidos)
INSERT INTO public.users (use_id, user_provider_id, user_provider_name, user_last_login_at, user_email_verified)
SELECT v.use_id, v.user_provider_id, v.user_provider_name, v.user_last_login_at, true
FROM (
    VALUES
        (11, 'google-oauth2|seed-semana-0011', 'google-oauth2', pg_temp.sem_now() - interval '1 hour'),
        (12, 'google-oauth2|seed-semana-0012', 'google-oauth2', pg_temp.sem_now() - interval '3 hours'),
        (13, 'google-oauth2|seed-semana-0013', 'google-oauth2', pg_temp.sem_now() - interval '4 hours'),
        (14, 'google-oauth2|seed-semana-0014', 'google-oauth2', pg_temp.sem_now() - interval '5 hours'),
        (15, 'google-oauth2|seed-semana-0015', 'google-oauth2', pg_temp.sem_now() - interval '1 day'),
        (16, 'google-oauth2|seed-semana-0016', 'google-oauth2', pg_temp.sem_now() - interval '6 hours'),
        (17, 'google-oauth2|seed-semana-0017', 'google-oauth2', pg_temp.sem_now() - interval '1 day'),
        (18, 'google-oauth2|seed-semana-0018', 'google-oauth2', pg_temp.sem_now() - interval '2 days'),
        (19, 'google-oauth2|seed-semana-0019', 'google-oauth2', pg_temp.sem_now() - interval '18 hours'),
        (20, 'google-oauth2|seed-semana-0020', 'google-oauth2', pg_temp.sem_now() - interval '2 days'),
        (21, 'google-oauth2|seed-semana-0021', 'google-oauth2', pg_temp.sem_now() - interval '12 hours'),
        (22, 'google-oauth2|seed-semana-0022', 'google-oauth2', pg_temp.sem_now() - interval '3 days'),
        (24, 'google-oauth2|seed-semana-0024', 'google-oauth2', pg_temp.sem_now() - interval '8 hours'),
        (25, 'google-oauth2|seed-semana-0025', 'google-oauth2', pg_temp.sem_now() - interval '2 hours'),
        (26, 'google-oauth2|seed-semana-0026', 'google-oauth2', pg_temp.sem_now() - interval '4 hours'),
        (27, 'google-oauth2|seed-semana-0027', 'google-oauth2', pg_temp.sem_now() - interval '3 days'),
        (28, 'google-oauth2|seed-semana-0028', 'google-oauth2', pg_temp.sem_now() - interval '15 days'),
        (29, 'google-oauth2|seed-semana-0029', 'google-oauth2', pg_temp.sem_now() - interval '10 days'),
        (30, 'google-oauth2|seed-semana-0030', 'google-oauth2', pg_temp.sem_now() - interval '5 days'),
        (31, 'google-oauth2|seed-semana-0031', 'google-oauth2', pg_temp.sem_now() - interval '9 days'),
        (32, 'google-oauth2|seed-semana-0032', 'google-oauth2', pg_temp.sem_now() - interval '20 days'),
        (33, 'google-oauth2|seed-semana-0033', 'google-oauth2', pg_temp.sem_now() - interval '7 days'),
        (35, 'google-oauth2|seed-semana-0035', 'google-oauth2', pg_temp.sem_now() - interval '2 days'),
        (36, 'google-oauth2|seed-semana-0036', 'google-oauth2', pg_temp.sem_now() - interval '4 days'),
        (37, 'google-oauth2|seed-semana-0037', 'google-oauth2', pg_temp.sem_now() - interval '1 day'),
        (38, 'google-oauth2|seed-semana-0038', 'google-oauth2', pg_temp.sem_now() - interval '3 days')
) AS v(use_id, user_provider_id, user_provider_name, user_last_login_at)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.use_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.users u
      WHERE u.use_id = v.use_id OR u.user_provider_id = v.user_provider_id
  )
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_user (use_id)
SELECT u.use_id
FROM public.users u
WHERE u.use_id BETWEEN 10 AND 39
  AND u.user_provider_id LIKE 'google-oauth2|seed-semana-%'
ON CONFLICT DO NOTHING;

-- 2d. Asignación de roles (person_rol)
INSERT INTO public.person_rol (per_id, rol_id, pr_assigned_at, pr_active)
SELECT v.per_id, v.rol_id, v.pr_assigned_at, true
FROM (
    VALUES
        (10, 4, pg_temp.sem_now() - interval '62 days'), -- administrador
        (11, 1, pg_temp.sem_now() - interval '62 days'), -- secretario
        (12, 5, pg_temp.sem_now() - interval '62 days'), -- psicologo
        (13, 5, pg_temp.sem_now() - interval '62 days'), -- psicologo
        (14, 5, pg_temp.sem_now() - interval '62 days'), -- psicologo
        (15, 5, pg_temp.sem_now() - interval '2 days'),  -- psicologo
        (25, 5, pg_temp.sem_now() - interval '60 days'), -- psicologo
        (26, 1, pg_temp.sem_now() - interval '58 days'), -- secretario
        (16, 3, pg_temp.sem_now() - interval '8 days'),
        (17, 3, pg_temp.sem_now() - interval '8 days'),
        (18, 3, pg_temp.sem_now() - interval '8 days'),
        (19, 3, pg_temp.sem_now() - interval '7 days'),
        (20, 3, pg_temp.sem_now() - interval '6 days'),
        (21, 3, pg_temp.sem_now() - interval '5 days'),
        (22, 3, pg_temp.sem_now() - interval '7 days'),
        (23, 3, pg_temp.sem_now() - interval '6 days'),
        (24, 3, pg_temp.sem_now() - interval '3 days'),
        (27, 3, pg_temp.sem_now() - interval '60 days'),
        (28, 3, pg_temp.sem_now() - interval '57 days'),
        (29, 3, pg_temp.sem_now() - interval '59 days'),
        (30, 3, pg_temp.sem_now() - interval '59 days'),
        (31, 3, pg_temp.sem_now() - interval '56 days'),
        (32, 3, pg_temp.sem_now() - interval '54 days'),
        (33, 3, pg_temp.sem_now() - interval '48 days'),
        (34, 3, pg_temp.sem_now() - interval '44 days'),
        (35, 3, pg_temp.sem_now() - interval '29 days'),
        (36, 3, pg_temp.sem_now() - interval '29 days'),
        (37, 3, pg_temp.sem_now() - interval '26 days'),
        (38, 3, pg_temp.sem_now() - interval '28 days'),
        (39, 3, pg_temp.sem_now() - interval '21 days')
) AS v(per_id, rol_id, pr_assigned_at)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.per_id)
  AND EXISTS (SELECT 1 FROM public.rol r WHERE r.rol_id = v.rol_id)
ON CONFLICT (per_id, rol_id) DO NOTHING;

-- 2e. Perfiles de psicólogos (psychologist: 12, 13, 14, 15, 25)
INSERT INTO public.psychologist (psy_id, psy_license_number, psy_speciality)
SELECT v.psy_id, v.psy_license_number, v.psy_speciality
FROM (
    VALUES
        (12, 204510, 'Psicología Clínica Infantil y Adolescente'),
        (13, 208911, 'Psicología Clínica de Adultos y Trauma'),
        (14, 212412, 'Terapia Familiar y de Pareja'),
        (15, 219813, 'Psicología Educativa y Orientación'),
        (25, 224515, 'Neuropsicología y Psicología Juvenil')
) AS v(psy_id, psy_license_number, psy_speciality)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.psy_id)
  AND NOT EXISTS (SELECT 1 FROM public.psychologist ps WHERE ps.psy_id = v.psy_id)
ON CONFLICT (psy_id) DO NOTHING;

INSERT INTO pg_temp._ok_psychologist (psy_id)
SELECT ps.psy_id
FROM public.psychologist ps
JOIN pg_temp._ok_person p ON p.per_id = ps.psy_id
WHERE ps.psy_id IN (12, 13, 14, 15, 25)
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 3. DEPENDIENTES / MENORES DE EDAD (IDs 10..19) Y PARENTESCOS
-- =============================================================================

INSERT INTO public.dependents (dep_id, dep_identity_document, dep_name, dep_birthdate, dep_gender)
SELECT v.dep_id, v.dep_identity_document, v.dep_name, v.dep_birthdate, v.dep_gender
FROM (
    VALUES
        (10, 1199700010::bigint, 'Lucas Santiago Gómez Trujillo',   pg_temp.sem_age(9, 40),   'M'),
        (11, 1199700011::bigint, 'Isabella Sofía Cardozo Rojas',    pg_temp.sem_age(12, 65),  'F'),
        (12, 1199700012::bigint, 'Emiliano José Cabrera López',     pg_temp.sem_age(7, 95),   'M'),
        (13, 1199700013::bigint, 'Mariana Lucía Fierro Pérez',      pg_temp.sem_age(14, 25),  'F'),
        (14, 1199700014::bigint, 'Mateo Alejandro Trujillo Ruiz',   pg_temp.sem_age(11, 50),  'M'),
        (15, 1199700015::bigint, 'Sofía Camila Bautista Díaz',      pg_temp.sem_age(8, 120),  'F'),
        (16, 1199700016::bigint, 'Nicolás David Cabrera Mejía',     pg_temp.sem_age(15, 15),  'M'),
        (17, 1199700017::bigint, 'Valeria Lucía Paredes Castro',    pg_temp.sem_age(10, 80),  'F'),
        (18, 1199700018::bigint, 'Juan José Morales Quintero',      pg_temp.sem_age(6, 110),  'M'),
        (19, 1199700019::bigint, 'Gabriela Sofía Lozano Vargas',    pg_temp.sem_age(13, 35),  'F')
) AS v(dep_id, dep_identity_document, dep_name, dep_birthdate, dep_gender)
WHERE NOT EXISTS (
    SELECT 1 FROM public.dependents d
    WHERE d.dep_id = v.dep_id
       OR d.dep_identity_document = v.dep_identity_document
)
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_dependent (dep_id)
SELECT d.dep_id
FROM public.dependents d
WHERE d.dep_id BETWEEN 10 AND 19
  AND d.dep_identity_document BETWEEN 1199700010 AND 1199700019
ON CONFLICT DO NOTHING;

INSERT INTO public.requester_dependent (req_id, dep_id, rel_id, rd_assigned_at)
SELECT v.req_id, v.dep_id, v.rel_id, v.rd_assigned_at
FROM (
    VALUES
        (16, 10, 1, pg_temp.sem_now() - interval '7 days'),  -- madre
        (18, 11, 4, pg_temp.sem_now() - interval '8 days'),  -- abuelo/a
        (21, 12, 2, pg_temp.sem_now() - interval '5 days'),  -- padre
        (23, 13, 3, pg_temp.sem_now() - interval '6 days'),  -- tio/a
        (29, 14, 4, pg_temp.sem_now() - interval '59 days'), -- abuelo/a
        (31, 15, 1, pg_temp.sem_now() - interval '56 days'), -- madre
        (33, 16, 1, pg_temp.sem_now() - interval '48 days'), -- madre
        (36, 17, 2, pg_temp.sem_now() - interval '29 days'), -- padre
        (37, 18, 3, pg_temp.sem_now() - interval '26 days'), -- tio/a
        (39, 19, 4, pg_temp.sem_now() - interval '21 days')  -- abuelo/a
) AS v(req_id, dep_id, rel_id, rd_assigned_at)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.req_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_dependent d WHERE d.dep_id = v.dep_id)
  AND EXISTS (SELECT 1 FROM public.relationship r WHERE r.rel_id = v.rel_id)
ON CONFLICT (req_id, dep_id) DO NOTHING;

-- =============================================================================
-- 4. DISPONIBILIDAD DE PSICÓLOGOS (2 meses atrás + 2 semanas hacia adelante)
-- =============================================================================
-- - schedule_recurring_blocks (srb_id 10..49): Lunes(1) a Viernes(5) para los
--   4 psicólogos operativos (12, 13, 14, 25), vigentes desde sem_past_workday(42)
--   (~60 días atrás) hasta HOY + 14 días (2 semanas hacia adelante).
-- - Si ya existían srb_id 10..39 de la versión previa, se extiende su rango
--   srb_valid_from hacia atrás para cubrir los 2 meses completos.
-- - schedule (sch_id 10..17): Bloques puntuales de los próximos 2 sábados.

INSERT INTO public.schedule_recurring_blocks (
    srb_id, psy_id, srb_day_of_week, srb_start_time, srb_end_time,
    srb_valid_from, srb_valid_until, srb_active
)
SELECT
    v.srb_id, v.psy_id, v.srb_day_of_week, v.srb_start_time, v.srb_end_time,
    pg_temp.sem_past_workday(42),
    pg_temp.sem_date() + 14,
    true
FROM (
    VALUES
        -- Psicóloga 12: L-V 08:00-12:00 y 14:00-18:00
        (10, 12, 1, TIME '08:00:00', TIME '12:00:00'),
        (11, 12, 1, TIME '14:00:00', TIME '18:00:00'),
        (12, 12, 2, TIME '08:00:00', TIME '12:00:00'),
        (13, 12, 2, TIME '14:00:00', TIME '18:00:00'),
        (14, 12, 3, TIME '08:00:00', TIME '12:00:00'),
        (15, 12, 3, TIME '14:00:00', TIME '18:00:00'),
        (16, 12, 4, TIME '08:00:00', TIME '12:00:00'),
        (17, 12, 4, TIME '14:00:00', TIME '18:00:00'),
        (18, 12, 5, TIME '08:00:00', TIME '12:00:00'),
        (19, 12, 5, TIME '14:00:00', TIME '18:00:00'),

        -- Psicólogo 13: L-V 09:00-13:00 y 14:00-18:00
        (20, 13, 1, TIME '09:00:00', TIME '13:00:00'),
        (21, 13, 1, TIME '14:00:00', TIME '18:00:00'),
        (22, 13, 2, TIME '09:00:00', TIME '13:00:00'),
        (23, 13, 2, TIME '14:00:00', TIME '18:00:00'),
        (24, 13, 3, TIME '09:00:00', TIME '13:00:00'),
        (25, 13, 3, TIME '14:00:00', TIME '18:00:00'),
        (26, 13, 4, TIME '09:00:00', TIME '13:00:00'),
        (27, 13, 4, TIME '14:00:00', TIME '18:00:00'),
        (28, 13, 5, TIME '09:00:00', TIME '13:00:00'),
        (29, 13, 5, TIME '14:00:00', TIME '18:00:00'),

        -- Psicóloga 14: L-V 08:00-12:00 y 13:00-17:00
        (30, 14, 1, TIME '08:00:00', TIME '12:00:00'),
        (31, 14, 1, TIME '13:00:00', TIME '17:00:00'),
        (32, 14, 2, TIME '08:00:00', TIME '12:00:00'),
        (33, 14, 2, TIME '13:00:00', TIME '17:00:00'),
        (34, 14, 3, TIME '08:00:00', TIME '12:00:00'),
        (35, 14, 3, TIME '13:00:00', TIME '17:00:00'),
        (36, 14, 4, TIME '08:00:00', TIME '12:00:00'),
        (37, 14, 4, TIME '13:00:00', TIME '17:00:00'),
        (38, 14, 5, TIME '08:00:00', TIME '12:00:00'),
        (39, 14, 5, TIME '13:00:00', TIME '17:00:00'),

        -- Psicólogo 25: L-V 08:00-12:00 y 14:00-18:00
        (40, 25, 1, TIME '08:00:00', TIME '12:00:00'),
        (41, 25, 1, TIME '14:00:00', TIME '18:00:00'),
        (42, 25, 2, TIME '08:00:00', TIME '12:00:00'),
        (43, 25, 2, TIME '14:00:00', TIME '18:00:00'),
        (44, 25, 3, TIME '08:00:00', TIME '12:00:00'),
        (45, 25, 3, TIME '14:00:00', TIME '18:00:00'),
        (46, 25, 4, TIME '08:00:00', TIME '12:00:00'),
        (47, 25, 4, TIME '14:00:00', TIME '18:00:00'),
        (48, 25, 5, TIME '08:00:00', TIME '12:00:00'),
        (49, 25, 5, TIME '14:00:00', TIME '18:00:00')
) AS v(srb_id, psy_id, srb_day_of_week, srb_start_time, srb_end_time)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.schedule_recurring_blocks r
      WHERE r.srb_id = v.srb_id
         OR (
             r.psy_id = v.psy_id
             AND r.srb_day_of_week = v.srb_day_of_week
             AND r.srb_start_time = v.srb_start_time
             AND r.srb_end_time = v.srb_end_time
             AND r.srb_active = true
         )
  )
ON CONFLICT (srb_id) DO NOTHING;

-- Si los bloques recurrentes del seed (10..49) ya existían con una ventana menor,
-- amplía su vigencia para cubrir los 2 meses atrás y las 2 semanas adelante.
UPDATE public.schedule_recurring_blocks r
SET srb_valid_from  = LEAST(r.srb_valid_from, pg_temp.sem_past_workday(42)),
    srb_valid_until = GREATEST(COALESCE(r.srb_valid_until, pg_temp.sem_date() + 14), pg_temp.sem_date() + 14)
WHERE r.srb_id BETWEEN 10 AND 49
  AND r.psy_id IN (SELECT psy_id FROM pg_temp._ok_psychologist);

-- Bloques puntuales de sábado (próximas 2 semanas, sin cruce con L-V)
INSERT INTO public.schedule (sch_id, psy_id, sch_date, sch_start_time, sch_end_time)
SELECT v.sch_id, v.psy_id, v.sch_date, v.sch_start_time, v.sch_end_time
FROM (
    VALUES
        (10, 12, pg_temp.sem_next_saturday(1), TIME '08:00:00', TIME '11:20:00'),
        (11, 13, pg_temp.sem_next_saturday(1), TIME '09:00:00', TIME '12:20:00'),
        (12, 14, pg_temp.sem_next_saturday(1), TIME '08:00:00', TIME '11:20:00'),
        (13, 12, pg_temp.sem_next_saturday(2), TIME '08:00:00', TIME '11:20:00'),
        (14, 13, pg_temp.sem_next_saturday(2), TIME '09:00:00', TIME '12:20:00'),
        (15, 14, pg_temp.sem_next_saturday(2), TIME '08:00:00', TIME '11:20:00'),
        (16, 25, pg_temp.sem_next_saturday(1), TIME '08:00:00', TIME '11:20:00'),
        (17, 25, pg_temp.sem_next_saturday(2), TIME '08:00:00', TIME '11:20:00')
) AS v(sch_id, psy_id, sch_date, sch_start_time, sch_end_time)
WHERE v.sch_date IS NOT NULL
  AND v.sch_date <= pg_temp.sem_date() + 14
  AND EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.schedule s
      WHERE s.sch_id = v.sch_id
         OR (
             s.psy_id = v.psy_id
             AND s.sch_date = v.sch_date
             AND s.sch_start_time < v.sch_end_time
             AND s.sch_end_time > v.sch_start_time
         )
  )
ON CONFLICT (sch_id) DO NOTHING;

-- =============================================================================
-- 5. CITAS DE VALORACIÓN (app_kind = 'valoracion')
-- =============================================================================
-- - IDs 10..24, 36..37: última semana + bandeja actual (100% compatibles con v1)
-- - IDs 38..52, 66:     hace 2 meses (mes anterior, días hábiles 42..22)
-- - IDs 67..77:         hace 2 a 4 semanas (mes actual, días hábiles 20..7)
-- - IDs 90..95:         próximas 2 semanas + bandeja adicional
-- Todas las citas programadas duran 40 min en franjas exactas sin solapamiento.

-- 5a. Valoraciones base (sin app_referred_from_app_id)
INSERT INTO public.appointments (
    app_id, psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
    app_date, app_state, app_type, app_reason, app_discard_reason,
    app_created_at, app_duration, cp_id, app_kind, app_calendar_event_id,
    app_referred_from_app_id, app_referred_to_psy_id, app_referral_reason
)
SELECT
    v.app_id,
    v.psy_id,
    CASE
        WHEN v.sec_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = v.sec_ref)
            THEN v.sec_ref
        WHEN v.sec_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = 11)
            THEN 11
        ELSE NULL
    END,
    v.req_id,
    v.pat_per_id,
    v.pat_dep_id,
    v.app_date,
    v.app_state,
    v.app_type,
    v.app_reason,
    v.app_discard_reason,
    v.app_created_at,
    v.app_duration,
    NULL,
    'valoracion',
    NULL,
    NULL,
    v.referred_to_psy_id,
    v.referral_reason
FROM (
    VALUES
        -- === ÚLTIMA SEMANA Y PRÓXIMAS 2 SEMANAS (IDs 10..24, 36..37) ===
        (
            10, 13, 11, 16, 16, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '09:00:00'),
            'realizada', 'presencial',
            'Ansiedad sostenida, insomnio de conciliación y sobrecarga emocional familiar.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            11, 12, 11, 18, NULL::integer, 11,
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '08:00:00'),
            'realizada', 'presencial',
            'Tristeza recurrente tras duelo familiar y baja motivación escolar.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            12, 13, 11, 17, 17, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '14:00:00'),
            'realizada', 'presencial',
            'Estrés laboral agudo e irritabilidad en la convivencia del hogar.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '14:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            13, 12, 11, 16, NULL::integer, 10,
            pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '10:00:00'),
            'realizada', 'presencial',
            'Dificultades de atención en clase y episodios de llanto al separarse de su madre.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '09:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            14, 14, 11, 22, 22, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '08:00:00'),
            'realizada', 'virtual',
            'Ansiedad anticipatoria ante exámenes universitarios y manejo del tiempo.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '16:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            15, 12, 11, 19, 19, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '14:00:00'),
            'realizada', 'virtual',
            'Reacciones de hipervigilancia y estrés postraumático tras cambio migratorio.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '17:00:00'), 40,
            13, 'Se remite a especialista en adultos y trauma para valoración focalizada.'
        ),
        (
            17, 14, 11, 23, NULL::integer, 13,
            pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '13:00:00'),
            'realizada', 'presencial',
            'Orientación familiar sobre comunicación adolescente y límites en casa.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            18, 14, 11, 20, 20, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '10:00:00'),
            'realizada', 'presencial',
            'Sintomatología depresiva moderada y adaptación a situación de discapacidad.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '11:30:00'), 40,
            13, 'Requiere abordaje clínico individual de adultos con el Dr. Esteban Vargas.'
        ),
        (
            19, 12, 11, 21, NULL::integer, 12,
            pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '09:20:00'),
            'cancelada', 'presencial',
            'Dificultades de regulación emocional y frustración en actividades escolares.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '15:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            20, 12, 11, 16, NULL::integer, 10,
            pg_temp.sem_ts(pg_temp.sem_future_workday(2), TIME '10:00:00'),
            'asignada', 'presencial',
            'Seguimiento psicoeducativo complementario solicitado por la acudiente.',
            NULL::text, pg_temp.sem_now() - interval '1 day', 40,
            NULL::integer, NULL::text
        ),
        (
            21, 13, 11, 17, 17, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_future_workday(6), TIME '11:00:00'),
            'confirmada', 'presencial',
            'Valoración de seguimiento posterior al cierre del primer ciclo terapéutico.',
            NULL::text, pg_temp.sem_now() - interval '12 hours', 40,
            NULL::integer, NULL::text
        ),
        (
            23, NULL::integer, NULL::integer, 21, NULL::integer, 12,
            NULL::timestamptz,
            'pendiente', 'presencial',
            'Nueva solicitud de valoración infantil tras reprogramación familiar.',
            NULL::text, pg_temp.sem_now() - interval '1 day', NULL::integer,
            NULL::integer, NULL::text
        ),
        (
            24, 14, 11, 24, 24, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(1), TIME '13:40:00'),
            'realizada', 'presencial',
            'Acompañamiento para manejo de conflictos de pareja y estrés financiero.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        (
            36, NULL::integer, NULL::integer, 24, 24, NULL::integer,
            NULL::timestamptz,
            'pendiente', 'virtual',
            'Solicitud adicional en modalidad virtual por desplazamiento laboral temporal.',
            NULL::text, pg_temp.sem_now() - interval '6 hours', NULL::integer,
            NULL::integer, NULL::text
        ),
        (
            37, NULL::integer, 11, 22, 22, NULL::integer,
            NULL::timestamptz,
            'descartada', 'virtual',
            'Solicitud enviada por error estando ya en seguimiento.',
            'Solicitud duplicada confirmada con la consultante.',
            pg_temp.sem_now() - interval '4 days', NULL::integer,
            NULL::integer, NULL::text
        ),

        -- === MES ANTERIOR (~60 a 30 días atrás: días hábiles 42..22) ===
        -- App 38: Per 27 (Neiva/Huila) — Realizada -> CP 16 (finalizado 4/4)
        (
            38, 13, 11, 27, 27, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '09:00:00'),
            'realizada', 'presencial',
            'Crisis de ansiedad recurrentes y secuelas emocionales por desplazamiento.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(42) - 1, TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 39: Dep 14 (nieto de Per 29, Pitalito/Huila) — Realizada -> CP 17 (finalizado 3/3)
        (
            39, 12, 11, 29, NULL::integer, 14,
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '08:00:00'),
            'realizada', 'presencial',
            'Aislamiento social escolar y baja tolerancia a la frustración.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(42) - 1, TIME '11:30:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 40: Per 30 (Bogotá, virtual) — Realizada -> Remite a Psy 13 (App 44)
        (
            40, 14, 26, 30, 30, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '08:00:00'),
            'realizada', 'virtual',
            'Desajuste adaptativo tras migración laboral y síntomas de angustia nocturna.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(42) - 1, TIME '15:00:00'), 40,
            13, 'Se remite a especialista de adultos y trauma para valoración clínica focalizada.'
        ),
        -- App 41: Dep 15 (hija de Per 31, Garzón/Huila) — Realizada -> CP 18 (finalizado 3/3)
        (
            41, 25, 26, 31, NULL::integer, 15,
            pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '08:40:00'),
            'realizada', 'presencial',
            'Tamizaje neuropsicológico por dificultades lectoescritoras y atención sostenida.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(41), TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 42: Per 28 (Campoalegre/Huila) — Realizada (orientación puntual)
        (
            42, 13, 11, 28, 28, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '14:00:00'),
            'realizada', 'presencial',
            'Dificultades para el manejo del estrés financiero y sobrecarga laboral.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(41), TIME '14:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 43: Per 32 (Cali, virtual) — Realizada -> CP 19 (cancelado tras 1 sesión)
        (
            43, 14, 26, 32, 32, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '13:00:00'),
            'realizada', 'virtual',
            'Manejo de conflictos interpersonales y presión académica en posgrado.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '16:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 45: Per 33 (Rivera/Huila) — Cancelada hace ~48 días
        (
            45, 12, 11, 33, 33, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(34), TIME '14:00:00'),
            'cancelada', 'presencial',
            'Consulta inicial de orientación familiar (cancelada por calamidad doméstica).',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '09:30:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 46: Per 34 (Palermo/Huila, ficha presencial sin cuenta) — Realizada
        (
            46, 25, 26, 34, 34, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(31), TIME '14:00:00'),
            'realizada', 'presencial',
            'Evaluación cognitiva preventiva y quejas leves de memoria asociadas a estrés.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(32), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 47: Per 28 (Campoalegre/Huila) — No asistió
        (
            47, 13, 11, 28, 28, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(31), TIME '14:40:00'),
            'no_asistio', 'presencial',
            'Seguimiento breve de estrés laboral (inasistencia sin aviso previo).',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '15:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 48: Dep 16 (hijo de Per 33, Rivera/Huila) — Realizada
        (
            48, 14, 11, 33, NULL::integer, 16,
            pg_temp.sem_ts(pg_temp.sem_past_workday(27), TIME '08:40:00'),
            'realizada', 'presencial',
            'Orientación familiar adolescente frente a cambios conductuales en el colegio.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 49: Per 31 (Garzón/Huila) — Realizada
        (
            49, 12, 26, 31, 31, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(27), TIME '14:40:00'),
            'realizada', 'presencial',
            'Acompañamiento a madre cuidadora y estrategias de autocuidado.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(28), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 50: Per 27 (Neiva/Huila) — Valoración de seguimiento realizada
        (
            50, 25, 11, 27, 27, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(25), TIME '08:00:00'),
            'realizada', 'presencial',
            'Valoración de seguimiento post-paquete para verificar estabilidad emocional.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(26), TIME '09:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 51: Per 30 (Bogotá, virtual) — Cancelada
        (
            51, 13, 26, 30, 30, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(25), TIME '15:20:00'),
            'cancelada', 'virtual',
            'Control virtual de seguimiento (reprogramado por viaje laboral).',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(27), TIME '16:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 52: Per 32 (Cali, virtual) — Descartada
        (
            52, NULL::integer, 26, 32, 32, NULL::integer,
            NULL::timestamptz,
            'descartada', 'virtual',
            'Solicitud repetida enviada durante la misma semana.',
            'Consultante confirmó que no requería agendar una segunda cita.',
            pg_temp.sem_ts(pg_temp.sem_past_workday(23), TIME '10:00:00'), NULL::integer,
            NULL::integer, NULL::text
        ),
        -- App 66: Per 34 (Palermo/Huila) — Realizada hace ~30 días
        (
            66, 14, 11, 34, 34, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(22), TIME '10:00:00'),
            'realizada', 'presencial',
            'Sesión de orientación familiar para comunicación intergeneracional.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(24), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),

        -- === SEMANAS 2 A 4 ATRÁS (mes actual, días hábiles 20..7) ===
        -- App 67: Per 35 (Medellín, virtual) — Realizada -> CP 20 (activo)
        (
            67, 14, 26, 35, 35, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '08:00:00'),
            'realizada', 'virtual',
            'Dificultades en límites de pareja y agotamiento por teletrabajo.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(21), TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 68: Dep 17 (hija de Per 36, Neiva/Huila) — Realizada -> CP 21 (activo)
        (
            68, 25, 11, 36, NULL::integer, 17,
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '08:40:00'),
            'realizada', 'presencial',
            'Evaluación infantil de atención, impulsividad y acompañamiento escolar.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(21), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 69: Per 38 (Bucaramanga, virtual) — Realizada
        (
            69, 13, 26, 38, 38, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '09:00:00'),
            'realizada', 'virtual',
            'Manejo de ansiedad social y adaptación a nuevo empleo remoto.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(21), TIME '15:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 70: Per 36 (Neiva/Huila) — Realizada -> CP 22 (finalizado 3/3)
        (
            70, 13, 11, 36, 36, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '14:00:00'),
            'realizada', 'presencial',
            'Sobrecarga parental y manejo de ansiedad ante cambios familiares.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(19), TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 71: Dep 18 (sobrino de Per 37, Campoalegre/Huila) — Realizada -> CP 23 (sugerido)
        (
            71, 12, 11, 37, NULL::integer, 18,
            pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '08:40:00'),
            'realizada', 'presencial',
            'Timidez marcada y temor nocturno en transición a primaria.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(19), TIME '14:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 72: Dep 19 (nieta de Per 39, Algeciras/Huila, canal whatsapp) — Realizada
        (
            72, 12, 26, 39, NULL::integer, 19,
            pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '10:00:00'),
            'realizada', 'presencial',
            'Acompañamiento adolescente para fortalecimiento de autoestima escolar.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(15), TIME '09:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 73: Dep 16 (hijo de Per 33) — Realizada -> Remite a Psy 12 (App 95 remitida)
        (
            73, 14, 11, 33, NULL::integer, 16,
            pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '09:20:00'),
            'realizada', 'presencial',
            'Seguimiento adolescente; requiere intervención individual especializada infantil/juvenil.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '15:00:00'), 40,
            12, 'Se remite a Psicología Clínica Infantil y Adolescente (Dra. Valentina Morales).'
        ),
        -- App 74: Per 37 (Campoalegre/Huila) — No asistió
        (
            74, 12, 11, 37, 37, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(11), TIME '14:40:00'),
            'no_asistio', 'presencial',
            'Orientación personal a acudiente (no asistió por lluvia fuerte en vía rural).',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '16:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 75: Per 38 (Bucaramanga, virtual) — Cancelada
        (
            75, 25, 26, 38, 38, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(11), TIME '10:40:00'),
            'cancelada', 'virtual',
            'Evaluación de hábitos de estudio y concentración (cancelada con anticipación).',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(12), TIME '11:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 76: Dep 15 (hija de Per 31, Garzón/Huila) — Seguimiento realizado
        (
            76, 12, 11, 31, NULL::integer, 15,
            pg_temp.sem_ts(pg_temp.sem_past_workday(8), TIME '09:20:00'),
            'realizada', 'presencial',
            'Valoración de seguimiento post-paquete neuropsicológico infantil.',
            NULL::text, pg_temp.sem_ts(pg_temp.sem_past_workday(10), TIME '10:00:00'), 40,
            NULL::integer, NULL::text
        ),
        -- App 77: Per 39 (Algeciras/Huila) — Descartada
        (
            77, NULL::integer, 26, 39, 39, NULL::integer,
            NULL::timestamptz,
            'descartada', 'presencial',
            'Solicitud registrada por error a nombre de la abuela en lugar de la menor.',
            'Se gestionó correctamente en la cita de la menor (App 72).',
            pg_temp.sem_ts(pg_temp.sem_past_workday(7), TIME '09:00:00'), NULL::integer,
            NULL::integer, NULL::text
        ),

        -- === PRÓXIMAS 2 SEMANAS Y BANDEJA ADICIONAL (IDs 90..94) ===
        (
            90, 25, 26, 38, 38, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_future_workday(4), TIME '10:00:00'),
            'confirmada', 'virtual',
            'Reprogramación de evaluación de concentración y hábitos laborales.',
            NULL::text, pg_temp.sem_now() - interval '2 days', 40,
            NULL::integer, NULL::text
        ),
        (
            91, 12, 11, 39, NULL::integer, 19,
            pg_temp.sem_ts(pg_temp.sem_future_workday(7), TIME '14:00:00'),
            'asignada', 'presencial',
            'Seguimiento adolescente de autoestima y habilidades sociales.',
            NULL::text, pg_temp.sem_now() - interval '1 day', 40,
            NULL::integer, NULL::text
        ),
        (
            92, 13, 11, 27, 27, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_future_workday(8), TIME '15:20:00'),
            'confirmada', 'presencial',
            'Control trimestral de mantenimiento emocional y prevención de recaídas.',
            NULL::text, pg_temp.sem_now() - interval '18 hours', 40,
            NULL::integer, NULL::text
        ),
        (
            93, 14, 26, 30, 30, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_future_workday(9), TIME '14:20:00'),
            'asignada', 'virtual',
            'Sesión de orientación familiar virtual con red de apoyo.',
            NULL::text, pg_temp.sem_now() - interval '10 hours', 40,
            NULL::integer, NULL::text
        ),
        (
            94, NULL::integer, NULL::integer, 37, 37, NULL::integer,
            NULL::timestamptz,
            'pendiente', 'presencial',
            'Nueva solicitud de valoración tras inasistencia previa por clima.',
            NULL::text, pg_temp.sem_now() - interval '2 days', NULL::integer,
            NULL::integer, NULL::text
        )
) AS v(
    app_id, psy_id, sec_ref, req_id, pat_per_id, pat_dep_id,
    app_date, app_state, app_type, app_reason, app_discard_reason,
    app_created_at, app_duration, referred_to_psy_id, referral_reason
)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.req_id)
  AND (v.psy_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id))
  AND (v.pat_per_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.pat_per_id))
  AND (v.pat_dep_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_dependent d WHERE d.dep_id = v.pat_dep_id))
  AND (v.referred_to_psy_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.referred_to_psy_id))
  AND NOT EXISTS (SELECT 1 FROM public.appointments a WHERE a.app_id = v.app_id)
ON CONFLICT (app_id) DO NOTHING;

INSERT INTO pg_temp._ok_appointment (app_id)
SELECT a.app_id
FROM public.appointments a
JOIN pg_temp._ok_person p ON p.per_id = a.req_id
WHERE a.app_id BETWEEN 10 AND 95
ON CONFLICT DO NOTHING;

-- 5b. Valoraciones originadas por remisión (App 16, 22, 44, 95)
INSERT INTO public.appointments (
    app_id, psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
    app_date, app_state, app_type, app_reason, app_discard_reason,
    app_created_at, app_duration, cp_id, app_kind, app_calendar_event_id,
    app_referred_from_app_id, app_referred_to_psy_id, app_referral_reason
)
SELECT
    v.app_id,
    v.psy_id,
    CASE
        WHEN v.sec_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = v.sec_ref)
            THEN v.sec_ref
        WHEN v.sec_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = 11)
            THEN 11
        ELSE NULL
    END,
    v.req_id,
    v.pat_per_id,
    v.pat_dep_id,
    v.app_date,
    v.app_state,
    v.app_type,
    v.app_reason,
    NULL,
    v.app_created_at,
    v.app_duration,
    NULL,
    'valoracion',
    NULL,
    v.referred_from_app_id,
    NULL,
    v.referral_reason
FROM (
    VALUES
        (
            16, 13, 11, 19, 19, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(1), TIME '10:20:00'),
            'realizada', 'virtual',
            'Valoración especializada por remisión interna (trauma y duelo migratorio).',
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '15:30:00'), 40,
            15, 'Remitido desde valoración inicial App 15 por enfoque en adultos y trauma.'
        ),
        (
            22, NULL::integer, NULL::integer, 20, 20, NULL::integer,
            NULL::timestamptz,
            'remitida', 'presencial',
            'Valoración por remisión interna pendiente de asignar horario con Dr. Esteban Vargas.',
            pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '11:30:00'), NULL::integer,
            18, 'Remitida desde App 18 para abordaje clínico de adultos.'
        ),
        (
            44, 13, 26, 30, 30, NULL::integer,
            pg_temp.sem_ts(pg_temp.sem_past_workday(37), TIME '10:20:00'),
            'realizada', 'virtual',
            'Valoración especializada en adultos por remisión interna desde Terapia Familiar.',
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '09:30:00'), 40,
            40, 'Remitido desde App 40 por cuadro de angustia nocturna en adulto.'
        ),
        (
            95, NULL::integer, NULL::integer, 33, NULL::integer, 16,
            NULL::timestamptz,
            'remitida', 'presencial',
            'Valoración juvenil por remisión interna pendiente de agendar con Dra. Valentina Morales.',
            pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '10:30:00'), NULL::integer,
            73, 'Remitido desde App 73 para intervención clínica adolescente.'
        )
) AS v(
    app_id, psy_id, sec_ref, req_id, pat_per_id, pat_dep_id,
    app_date, app_state, app_type, app_reason,
    app_created_at, app_duration, referred_from_app_id, referral_reason
)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.req_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_appointment a0 WHERE a0.app_id = v.referred_from_app_id)
  AND (v.psy_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id))
  AND (v.pat_per_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.pat_per_id))
  AND (v.pat_dep_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_dependent d WHERE d.dep_id = v.pat_dep_id))
  AND NOT EXISTS (
      SELECT 1 FROM public.appointments a
      WHERE a.app_id = v.app_id
         OR a.app_referred_from_app_id = v.referred_from_app_id
  )
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_appointment (app_id)
SELECT a.app_id
FROM public.appointments a
JOIN pg_temp._ok_person p ON p.per_id = a.req_id
WHERE a.app_id IN (16, 22, 44, 95)
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 6. PAQUETES DE ATENCIÓN (cp_id 10..23 — 14 paquetes en los 5 estados)
-- =============================================================================
--   Activos (4, pacientes distintos): 10 (Per 16), 11 (Dep 11), 20 (Per 35), 21 (Dep 17)
--   Sugeridos (2):                    12 (Dep 10), 23 (Dep 18)
--   Finalizados (5):                  13 (Per 17), 16 (Per 27), 17 (Dep 14), 18 (Dep 15), 22 (Per 36)
--   Cancelados (2):                   14 (Per 22), 19 (Per 32)
--   Rechazados (1):                   15 (Dep 13)

INSERT INTO public.care_packages (
    cp_id, cp_patient_person_id, cp_patient_dependent_id, cp_assessment_app_id,
    psy_id, sec_id, cp_session_limit, cp_priority, cp_state,
    cp_created_at, cp_reviewed_at, cp_closed_at, cp_closed_by,
    cp_close_reason, cp_suggestion_comment, cp_rejection_reason,
    cp_suggested_session_limit, cp_suggested_priority
)
SELECT
    v.cp_id, v.pat_per_id, v.pat_dep_id, v.assessment_app_id,
    v.psy_id,
    CASE
        WHEN v.sec_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.sec_ref)
            THEN v.sec_ref
        WHEN v.sec_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = 11)
            THEN 11
        ELSE NULL
    END,
    v.session_limit, v.priority, v.state,
    v.created_at, v.reviewed_at, v.closed_at,
    CASE
        WHEN v.closed_by_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.closed_by_ref)
            THEN v.closed_by_ref
        WHEN v.closed_by_ref IS NOT NULL AND EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = 11)
            THEN 11
        ELSE NULL
    END,
    v.close_reason, v.suggestion_comment, v.rejection_reason,
    v.suggested_limit, v.suggested_priority
FROM (
    VALUES
        -- === ÚLTIMA SEMANA (cp_id 10..15) ===
        (
            10, 16, NULL::integer, 10, 13, 11, 6, 'alta', 'activo',
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '10:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '11:30:00'),
            NULL::timestamptz, NULL::integer, NULL::text,
            'Se recomienda ciclo cognitivo-conductual de 6 sesiones para manejo de ansiedad e higiene del sueño.',
            NULL::text, 6, 'alta'
        ),
        (
            11, NULL::integer, 11, 11, 12, 11, 5, 'alta', 'activo',
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '09:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '10:30:00'),
            NULL::timestamptz, NULL::integer, NULL::text,
            'Acompañamiento infantil lúdico para elaboración de duelo con participación de la acudiente.',
            NULL::text, 5, 'alta'
        ),
        (
            12, NULL::integer, 10, 13, 12, NULL::integer, 6, 'media', 'sugerido',
            pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '11:15:00'),
            NULL::timestamptz,
            NULL::timestamptz, NULL::integer, NULL::text,
            'Sugerencia de 6 sesiones para ansiedad de separación y atención escolar.',
            NULL::text, 6, 'media'
        ),
        (
            13, 17, NULL::integer, 12, 13, 11, 3, 'baja', 'finalizado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '15:15:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '16:00:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '16:30:00'), 11,
            'Cumplimiento satisfactorio de las 3 sesiones acordadas en el ciclo breve.',
            'Ciclo intensivo breve de 3 sesiones para regulación del estrés laboral.',
            NULL::text, 3, 'baja'
        ),
        (
            14, 22, NULL::integer, 14, 14, 11, 4, 'media', 'cancelado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '09:15:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '10:00:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '16:00:00'), 11,
            'Consultante informa traslado académico y solicita cierre anticipado.',
            'Acompañamiento virtual breve para ansiedad académica.',
            NULL::text, 4, 'media'
        ),
        (
            15, NULL::integer, 13, 17, 14, 11, 4, 'baja', 'rechazado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '14:15:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '09:30:00'),
            NULL::timestamptz, NULL::integer, NULL::text,
            'Orientación familiar complementaria de 4 sesiones.',
            'Se acuerda continuar inicialmente con pautas entregadas en la valoración sin abrir paquete.',
            4, 'baja'
        ),

        -- === MES ANTERIOR (cp_id 16..19) ===
        (
            16, 27, NULL::integer, 38, 13, 11, 4, 'alta', 'finalizado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '10:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '11:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '10:30:00'), 11,
            'Ciclo terapéutico completado satisfactoriamente (4/4 sesiones).',
            'Intervención cognitivo-conductual de 4 sesiones para crisis de ansiedad.',
            NULL::text, 4, 'alta'
        ),
        (
            17, NULL::integer, 14, 39, 12, 11, 3, 'media', 'finalizado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '09:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '10:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '11:00:00'), 11,
            'Avance significativo en habilidades sociales escolares y cierre de ciclo.',
            'Acompañamiento infantil de 3 sesiones para regulación de frustración.',
            NULL::text, 3, 'media'
        ),
        (
            18, NULL::integer, 15, 41, 25, 26, 3, 'alta', 'finalizado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '10:00:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '11:00:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '12:00:00'), 26,
            'Finalización de entrenamiento atencional con recomendaciones para escuela.',
            'Ciclo de estimulación neuropsicológica breve de 3 sesiones.',
            NULL::text, 3, 'alta'
        ),
        (
            19, 32, NULL::integer, 43, 14, 26, 4, 'media', 'cancelado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '14:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '15:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(32), TIME '11:00:00'), 26,
            'Consultante se traslada de horario universitario y desiste del paquete.',
            'Ciclo virtual de 4 sesiones para manejo de presión académica.',
            NULL::text, 4, 'media'
        ),

        -- === SEMANAS 2 A 4 ATRÁS (cp_id 20..23) ===
        (
            20, 35, NULL::integer, 67, 14, 26, 6, 'media', 'activo',
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '09:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '10:30:00'),
            NULL::timestamptz, NULL::integer, NULL::text,
            'Acompañamiento virtual de 6 sesiones para límites saludables y manejo del agotamiento.',
            NULL::text, 6, 'media'
        ),
        (
            21, NULL::integer, 17, 68, 25, 11, 5, 'alta', 'activo',
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '10:00:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '11:00:00'),
            NULL::timestamptz, NULL::integer, NULL::text,
            'Plan de 5 sesiones de entrenamiento en atención sostenida y pautas para padres.',
            NULL::text, 5, 'alta'
        ),
        (
            22, 36, NULL::integer, 70, 13, 11, 3, 'baja', 'finalizado',
            pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '15:30:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '16:15:00'),
            pg_temp.sem_ts(pg_temp.sem_past_workday(9), TIME '12:30:00'), 11,
            'Cumplimiento de las 3 sesiones de fortalecimiento parental.',
            'Ciclo breve de 3 sesiones para regulación del estrés parental.',
            NULL::text, 3, 'baja'
        ),
        (
            23, NULL::integer, 18, 71, 12, NULL::integer, 5, 'media', 'sugerido',
            pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '10:00:00'),
            NULL::timestamptz,
            NULL::timestamptz, NULL::integer, NULL::text,
            'Se sugiere ciclo infantil de 5 sesiones para seguridad emocional y rutinas nocturnas.',
            NULL::text, 5, 'media'
        )
) AS v(
    cp_id, pat_per_id, pat_dep_id, assessment_app_id, psy_id, sec_ref,
    session_limit, priority, state, created_at, reviewed_at, closed_at,
    closed_by_ref, close_reason, suggestion_comment, rejection_reason,
    suggested_limit, suggested_priority
)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_appointment a WHERE a.app_id = v.assessment_app_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND (v.pat_per_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.pat_per_id))
  AND (v.pat_dep_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_dependent d WHERE d.dep_id = v.pat_dep_id))
  AND NOT EXISTS (
      SELECT 1 FROM public.care_packages cp
      WHERE cp.cp_id = v.cp_id
         OR cp.cp_assessment_app_id = v.assessment_app_id
         OR (v.state = 'activo' AND v.pat_per_id IS NOT NULL AND cp.cp_patient_person_id = v.pat_per_id AND cp.cp_state = 'activo')
         OR (v.state = 'activo' AND v.pat_dep_id IS NOT NULL AND cp.cp_patient_dependent_id = v.pat_dep_id AND cp.cp_state = 'activo')
  )
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_care_package (cp_id)
SELECT cp.cp_id
FROM public.care_packages cp
JOIN pg_temp._ok_appointment a ON a.app_id = cp.cp_assessment_app_id
WHERE cp.cp_id BETWEEN 10 AND 23
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 7. CITAS DE PAQUETE (app_id 25..35, 53..65, 78..89 — app_kind = 'paquete')
-- =============================================================================

INSERT INTO public.appointments (
    app_id, psy_id, sec_id, req_id, app_patient_person_id, app_patient_dependent_id,
    app_date, app_state, app_type, app_reason, app_discard_reason,
    app_created_at, app_duration, cp_id, app_kind, app_calendar_event_id,
    app_referred_from_app_id, app_referred_to_psy_id, app_referral_reason
)
SELECT
    v.app_id,
    v.psy_id,
    CASE
        WHEN EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = v.sec_ref) THEN v.sec_ref
        WHEN EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = 11) THEN 11
        ELSE NULL
    END,
    v.req_id,
    v.pat_per_id,
    v.pat_dep_id,
    v.app_date,
    v.app_state,
    v.app_type,
    v.app_reason,
    NULL,
    v.app_created_at,
    40,
    v.cp_id,
    'paquete',
    NULL,
    NULL,
    NULL,
    NULL
FROM (
    VALUES
        -- === ÚLTIMA SEMANA Y PRÓXIMAS 2 SEMANAS (app_id 25..35) ===
        -- CP 10 (Per 16, Psy 13, activo)
        (25, 13, 11, 16, 16, NULL::integer, 10, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '09:40:00'), 'realizada',  'presencial', 'Sesión 1 de paquete: psicoeducación y regulación respiratoria.',       pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '12:00:00')),
        (26, 13, 11, 16, 16, NULL::integer, 10, pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '09:00:00'), 'realizada',  'presencial', 'Sesión 2 de paquete: registro de pensamientos e higiene del sueño.',   pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '11:00:00')),
        (27, 13, 11, 16, 16, NULL::integer, 10, pg_temp.sem_ts(pg_temp.sem_future_workday(2), TIME '09:40:00'), 'confirmada', 'presencial', 'Sesión 3 de paquete: técnicas de afrontamiento.',                    pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '10:30:00')),

        -- CP 11 (Dep 11 de Per 18, Psy 12, activo)
        (28, 12, 11, 18, NULL::integer, 11, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '08:40:00'), 'no_asistio', 'presencial', 'Sesión 1 programada (inasistencia por dificultad de transporte).',     pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '11:00:00')),
        (29, 12, 11, 18, NULL::integer, 11, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '14:40:00'), 'realizada',  'presencial', 'Sesión 1 efectiva: construcción de vínculo terapéutico lúdico.',       pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '10:00:00')),
        (30, 12, 11, 18, NULL::integer, 11, 11, pg_temp.sem_ts(pg_temp.sem_future_workday(1), TIME '08:40:00'), 'confirmada', 'presencial', 'Sesión 2 de paquete: expresión emocional guiada.',                   pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '16:00:00')),
        (31, 12, 11, 18, NULL::integer, 11, 11, pg_temp.sem_ts(pg_temp.sem_future_workday(5), TIME '09:20:00'), 'asignada',   'presencial', 'Sesión 3 de paquete: trabajo con red familiar.',                     pg_temp.sem_ts(pg_temp.sem_past_workday(1), TIME '10:00:00')),

        -- CP 13 (Per 17, Psy 13, finalizado 3/3)
        (32, 13, 11, 17, 17, NULL::integer, 13, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '14:40:00'), 'realizada',  'presencial', 'Sesión 1/3: identificación de estresores laborales.',                  pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '16:30:00')),
        (33, 13, 11, 17, 17, NULL::integer, 13, pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '10:20:00'), 'realizada',  'presencial', 'Sesión 2/3: límites laborales y comunicación asertiva.',               pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '16:00:00')),
        (34, 13, 11, 17, 17, NULL::integer, 13, pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '15:20:00'), 'realizada',  'presencial', 'Sesión 3/3 (cierre): plan de mantenimiento emocional.',                pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '11:45:00')),

        -- CP 14 (Per 22, Psy 14, cancelado)
        (35, 14, 11, 22, 22, NULL::integer, 14, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '14:20:00'), 'realizada',  'virtual',    'Sesión 1/4: estrategias de organización y respiración ante exámenes.', pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '10:30:00')),

        -- === MES ANTERIOR (app_id 53..65) ===
        -- CP 16 (Per 27, Psy 13, finalizado 4/4)
        (53, 13, 11, 27, 27, NULL::integer, 16, pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '09:40:00'), 'realizada', 'presencial', 'Sesión 1/4: mapa de detonantes de ansiedad y técnicas de anclaje.',    pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '12:00:00')),
        (54, 13, 11, 27, 27, NULL::integer, 16, pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '09:00:00'), 'realizada', 'presencial', 'Sesión 2/4: reestructuración cognitiva de pensamientos catastróficos.',pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '11:00:00')),
        (55, 13, 11, 27, 27, NULL::integer, 16, pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '09:40:00'), 'realizada', 'presencial', 'Sesión 3/4: exposición gradual y fortalecimiento de red de apoyo.',    pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '11:00:00')),
        (56, 13, 11, 27, 27, NULL::integer, 16, pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '09:00:00'), 'realizada', 'presencial', 'Sesión 4/4 (cierre): plan de prevención de recaídas.',                 pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '11:00:00')),

        -- CP 17 (Dep 14 de Per 29, Psy 12, finalizado 3/3 + 1 inasistencia)
        (57, 12, 11, 29, NULL::integer, 14, 17, pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '08:40:00'), 'realizada',  'presencial', 'Sesión 1/3: juego simbólico y reconocimiento de frustración.',        pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '11:00:00')),
        (58, 12, 11, 29, NULL::integer, 14, 17, pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '10:00:00'), 'no_asistio', 'presencial', 'Sesión 2 programada (inasistencia por cita médica simultánea).',      pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '10:00:00')),
        (59, 12, 11, 29, NULL::integer, 14, 17, pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '08:40:00'), 'realizada',  'presencial', 'Sesión 2/3 efectiva: entrenamiento en habilidades sociales.',         pg_temp.sem_ts(pg_temp.sem_past_workday(35), TIME '09:00:00')),
        (60, 12, 11, 29, NULL::integer, 14, 17, pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '09:20:00'), 'realizada',  'presencial', 'Sesión 3/3 (cierre): devolución de pautas a la abuela acudiente.',    pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '10:30:00')),

        -- CP 18 (Dep 15 de Per 31, Psy 25, finalizado 3/3)
        (61, 25, 26, 31, NULL::integer, 15, 18, pg_temp.sem_ts(pg_temp.sem_past_workday(37), TIME '09:20:00'), 'realizada', 'presencial', 'Sesión 1/3: ejercicios de atención focalizada y memoria de trabajo.',  pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '11:30:00')),
        (62, 25, 26, 31, NULL::integer, 15, 18, pg_temp.sem_ts(pg_temp.sem_past_workday(34), TIME '10:00:00'), 'realizada', 'presencial', 'Sesión 2/3: estrategias lectoescritoras y pausas activas.',            pg_temp.sem_ts(pg_temp.sem_past_workday(37), TIME '11:00:00')),
        (63, 25, 26, 31, NULL::integer, 15, 18, pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '10:40:00'), 'realizada', 'presencial', 'Sesión 3/3 (cierre): informe de recomendaciones pedagógicas.',         pg_temp.sem_ts(pg_temp.sem_past_workday(34), TIME '11:30:00')),

        -- CP 19 (Per 32, Psy 14, cancelado: 1 realizada + 1 cancelada)
        (64, 14, 26, 32, 32, NULL::integer, 19, pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '13:40:00'), 'realizada', 'virtual', 'Sesión 1/4: diagnóstico de hábitos y fuentes de presión académica.',      pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '16:00:00')),
        (65, 14, 26, 32, 32, NULL::integer, 19, pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '14:20:00'), 'cancelada', 'virtual', 'Sesión 2/4 cancelada por cruce con seminario de posgrado.',               pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '15:00:00')),

        -- === SEMANAS 2 A 4 ATRÁS + FUTURAS (app_id 78..89) ===
        -- CP 20 (Per 35, Psy 14, activo virtual): 2 realizadas + 1 confirmada + 1 asignada
        (78, 14, 26, 35, 35, NULL::integer, 20, pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '13:00:00'),   'realizada',  'virtual', 'Sesión 1/6: límites laborales en teletrabajo y desconexión.',         pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '11:00:00')),
        (79, 14, 26, 35, 35, NULL::integer, 20, pg_temp.sem_ts(pg_temp.sem_past_workday(11), TIME '13:40:00'),   'realizada',  'virtual', 'Sesión 2/6: acuerdos comunicativos en pareja.',                       pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '14:30:00')),
        (85, 14, 26, 35, 35, NULL::integer, 20, pg_temp.sem_ts(pg_temp.sem_future_workday(3), TIME '14:20:00'),  'confirmada', 'virtual', 'Sesión 3/6: ensayo conductual de asertividad.',                       pg_temp.sem_ts(pg_temp.sem_past_workday(11), TIME '15:00:00')),
        (86, 14, 26, 35, 35, NULL::integer, 20, pg_temp.sem_ts(pg_temp.sem_future_workday(7), TIME '10:00:00'),  'asignada',   'virtual', 'Sesión 4/6: consolidación de autocuidado semanal.',                   pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '11:00:00')),

        -- CP 21 (Dep 17 de Per 36, Psy 25, activo): 1 no_asistio + 3 realizadas + 1 confirmada
        (80, 25, 11, 36, NULL::integer, 17, 21, pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '09:20:00'),   'no_asistio', 'presencial', 'Sesión 1 programada (inasistencia por incapacidad gripal).',       pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '11:30:00')),
        (81, 25, 11, 36, NULL::integer, 17, 21, pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '14:00:00'),   'realizada',  'presencial', 'Sesión 1/5 efectiva: rutinas de atención sostenida con juego.',    pg_temp.sem_ts(pg_temp.sem_past_workday(15), TIME '10:00:00')),
        (87, 25, 11, 36, NULL::integer, 17, 21, pg_temp.sem_ts(pg_temp.sem_past_workday(9),  TIME '14:40:00'),   'realizada',  'presencial', 'Sesión 2/5: autorregulación de impulsos y economía de fichas.',    pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '15:30:00')),
        (88, 25, 11, 36, NULL::integer, 17, 21, pg_temp.sem_ts(pg_temp.sem_past_workday(6),  TIME '08:00:00'),   'realizada',  'presencial', 'Sesión 3/5: psicoeducación conjunta con el padre.',                pg_temp.sem_ts(pg_temp.sem_past_workday(9),  TIME '16:00:00')),
        (89, 25, 11, 36, NULL::integer, 17, 21, pg_temp.sem_ts(pg_temp.sem_future_workday(2), TIME '14:00:00'),  'confirmada', 'presencial', 'Sesión 4/5: seguimiento de metas escolares en casa.',              pg_temp.sem_ts(pg_temp.sem_past_workday(6),  TIME '09:30:00')),

        -- CP 22 (Per 36, Psy 13, finalizado 3/3)
        (82, 13, 11, 36, 36, NULL::integer, 22, pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '10:20:00'), 'realizada', 'presencial', 'Sesión 1/3: gestión emocional de la sobrecarga parental.',             pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '16:45:00')),
        (83, 13, 11, 36, 36, NULL::integer, 22, pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '14:40:00'), 'realizada', 'presencial', 'Sesión 2/3: redistribución de responsabilidades y descanso.',          pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '11:30:00')),
        (84, 13, 11, 36, 36, NULL::integer, 22, pg_temp.sem_ts(pg_temp.sem_past_workday(9),  TIME '11:00:00'), 'realizada', 'presencial', 'Sesión 3/3 (cierre): consolidación de red familiar de apoyo.',         pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '16:00:00'))
) AS v(
    app_id, psy_id, sec_ref, req_id, pat_per_id, pat_dep_id, cp_id,
    app_date, app_state, app_type, app_reason, app_created_at
)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_care_package cp WHERE cp.cp_id = v.cp_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.req_id)
  AND (v.pat_per_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.pat_per_id))
  AND (v.pat_dep_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_dependent d WHERE d.dep_id = v.pat_dep_id))
  AND NOT EXISTS (SELECT 1 FROM public.appointments a WHERE a.app_id = v.app_id)
ON CONFLICT (app_id) DO NOTHING;

INSERT INTO pg_temp._ok_appointment (app_id)
SELECT a.app_id
FROM public.appointments a
JOIN pg_temp._ok_care_package cp ON cp.cp_id = a.cp_id
WHERE a.app_id BETWEEN 25 AND 89
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 8. HISTORIAL DE ASIGNACIÓN Y REASIGNACIÓN (appointment_assignment_history)
-- =============================================================================

SELECT setval(
    pg_get_serial_sequence('public.appointment_assignment_history', 'aah_id'),
    GREATEST(COALESCE((SELECT MAX(aah_id) FROM public.appointment_assignment_history), 9), 9),
    true
);

INSERT INTO public.appointment_assignment_history (
    app_id, old_psy_id, new_psy_id, sec_id, aah_changed_at, aah_reason
)
SELECT
    v.app_id,
    v.old_psy_id,
    v.new_psy_id,
    CASE
        WHEN EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = v.sec_ref) THEN v.sec_ref
        ELSE 11
    END,
    v.aah_changed_at,
    v.aah_reason
FROM (
    VALUES
        -- Última semana
        (10, NULL::integer, 13, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '10:30:00'), 'Asignación inicial según especialidad adultos'),
        (11, NULL::integer, 12, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '11:30:00'), 'Asignación inicial infantil'),
        (12, NULL::integer, 13, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(5) - 1, TIME '14:30:00'), 'Asignación inicial adultos'),
        (13, NULL::integer, 12, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '09:30:00'), 'Asignación valoración infantil'),
        (16, NULL::integer, 13, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '11:00:00'), 'Asignación por remisión interna'),
        (20, NULL::integer, 14, 11, pg_temp.sem_now() - interval '1 day' - interval '2 hours', 'Asignación inicial preliminar'),
        (20, 14,            12, 11, pg_temp.sem_now() - interval '1 day', 'Reasignación por continuidad con psicóloga infantil'),
        (21, NULL::integer, 13, 11, pg_temp.sem_now() - interval '12 hours', 'Asignación valoración de seguimiento'),
        -- Mes anterior y semanas 2-4
        (38, NULL::integer, 13, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(42) - 1, TIME '10:30:00'), 'Asignación inicial adultos'),
        (39, NULL::integer, 12, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(42) - 1, TIME '12:00:00'), 'Asignación inicial infantil'),
        (41, NULL::integer, 25, 26, pg_temp.sem_ts(pg_temp.sem_past_workday(41), TIME '10:30:00'), 'Asignación tamizaje neuropsicológico'),
        (44, NULL::integer, 13, 26, pg_temp.sem_ts(pg_temp.sem_past_workday(41), TIME '09:00:00'), 'Asignación valoración remitida adultos'),
        (67, NULL::integer, 14, 26, pg_temp.sem_ts(pg_temp.sem_past_workday(21), TIME '10:30:00'), 'Asignación inicial terapia familiar virtual'),
        (68, NULL::integer, 12, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(21), TIME '11:15:00'), 'Asignación preliminar infantil'),
        (68, 12,            25, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(21), TIME '14:00:00'), 'Reasignación a Neuropsicología por enfoque atencional'),
        (70, NULL::integer, 13, 11, pg_temp.sem_ts(pg_temp.sem_past_workday(19), TIME '10:30:00'), 'Asignación valoración adultos'),
        (90, NULL::integer, 25, 26, pg_temp.sem_now() - interval '2 days', 'Asignación reprogramación virtual'),
        (91, NULL::integer, 12, 11, pg_temp.sem_now() - interval '1 day', 'Asignación seguimiento adolescente')
) AS v(app_id, old_psy_id, new_psy_id, sec_ref, aah_changed_at, aah_reason)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_appointment a WHERE a.app_id = v.app_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.new_psy_id)
  AND (v.old_psy_id IS NULL OR EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.old_psy_id))
  AND (
      EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = v.sec_ref)
      OR EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = 11)
  )
  AND NOT EXISTS (
      SELECT 1 FROM public.appointment_assignment_history h
      WHERE h.app_id = v.app_id
        AND h.old_psy_id IS NOT DISTINCT FROM v.old_psy_id
        AND h.new_psy_id = v.new_psy_id
  );

-- =============================================================================
-- 9. OCUPACIÓN DE AGENDA (schedule_occupancy)
-- =============================================================================

SELECT setval(
    pg_get_serial_sequence('public.schedule_occupancy', 'occ_id'),
    GREATEST(COALESCE((SELECT MAX(occ_id) FROM public.schedule_occupancy), 9), 9),
    true
);

INSERT INTO public.schedule_occupancy (
    psy_id, app_id, occ_date, occ_start_time, occ_end_time, source_type, created_at
)
SELECT
    a.psy_id,
    a.app_id,
    (a.app_date AT TIME ZONE 'America/Bogota')::date,
    (a.app_date AT TIME ZONE 'America/Bogota')::time,
    ((a.app_date + (a.app_duration || ' minutes')::interval) AT TIME ZONE 'America/Bogota')::time,
    'appointment',
    a.app_created_at
FROM public.appointments a
JOIN pg_temp._ok_appointment ok ON ok.app_id = a.app_id
WHERE a.app_state IN ('asignada', 'confirmada', 'realizada')
  AND a.psy_id IS NOT NULL
  AND a.app_date IS NOT NULL
  AND a.app_duration IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM public.schedule_occupancy o WHERE o.app_id = a.app_id)
ORDER BY a.app_id
ON CONFLICT (app_id) DO NOTHING;

INSERT INTO public.schedule_occupancy (
    psy_id, app_id, occ_date, occ_start_time, occ_end_time, source_type, created_at
)
SELECT v.psy_id, NULL, v.occ_date, v.occ_start_time, v.occ_end_time, 'manual', pg_temp.sem_now() - interval '1 day'
FROM (
    VALUES
        (12, pg_temp.sem_future_workday(3), TIME '15:20:00', TIME '16:00:00'), -- reunión clínica infantil
        (13, pg_temp.sem_future_workday(4), TIME '14:40:00', TIME '15:20:00'), -- supervisión clínica adultos
        (14, pg_temp.sem_future_workday(3), TIME '08:40:00', TIME '09:20:00'), -- comité interdisciplinario
        (25, pg_temp.sem_future_workday(6), TIME '15:20:00', TIME '16:00:00')  -- elaboración de informes neuropsicológicos
) AS v(psy_id, occ_date, occ_start_time, occ_end_time)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.schedule_occupancy o
      WHERE o.psy_id = v.psy_id
        AND o.occ_date = v.occ_date
        AND o.occ_start_time < v.occ_end_time
        AND o.occ_end_time > v.occ_start_time
  );

-- =============================================================================
-- 10. NOTAS CLÍNICAS (cn_id 10..62) Y AUDITORÍA (clinical_notes_audit)
-- =============================================================================
-- Nota: App 24 (Per 24, Psy 14, último día hábil) se deja intencionalmente SIN
-- nota clínica para poder probar la creación en /registro-atencion/nuevo.

INSERT INTO public.clinical_notes (cn_id, app_id, psy_id, cn_observation, cn_created_at)
SELECT v.cn_id, v.app_id, v.psy_id, v.cn_observation, v.cn_created_at
FROM (
    VALUES
        -- === ÚLTIMA SEMANA (cn_id 10..25) ===
        (10, 10, 13, 'Valoración inicial completada. Consultante reporta insomnio de conciliación y rumiación ansiosa. Se plantea paquete cognitivo-conductual de 6 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '10:00:00')),
        (11, 11, 12, 'Valoración infantil acompañada por abuela materna. Se observan signos de duelo no elaborado; se sugiere paquete lúdico de 5 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '09:00:00')),
        (12, 12, 13, 'Valoración inicial de estrés laboral agudo. Se acuerdan metas concretas en paquete breve de 3 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '15:00:00')),
        (13, 13, 12, 'Valoración infantil con la madre. Indicadores de ansiedad de separación escolar; se sugiere paquete de 6 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '11:00:00')),
        (14, 14, 14, 'Valoración virtual completada. Ansiedad anticipatoria frente a evaluaciones universitarias; se sugiere ciclo breve virtual.', pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '09:00:00')),
        (15, 15, 12, 'Valoración virtual completada. Por cuadro predominante de trauma en adulto se remite al especialista en adultos y trauma (Dr. Esteban Vargas).', pg_temp.sem_ts(pg_temp.sem_past_workday(5), TIME '15:00:00')),
        (16, 16, 13, 'Valoración por remisión completada. Se identifica estrés postraumático leve-moderado reactivo a migración; apto para inicio de plan terapéutico.', pg_temp.sem_ts(pg_temp.sem_past_workday(1), TIME '11:20:00')),
        (17, 17, 14, 'Valoración familiar adolescente. Se brindan pautas iniciales de comunicación y manejo de acuerdos en casa.', pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '14:00:00')),
        (18, 18, 14, 'Valoración inicial completada. Se observa sintomatología depresiva moderada que requiere abordaje clínico individual; se remite a Dr. Esteban Vargas.', pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '11:00:00')),
        (19, 25, 13, 'Sesión 1/6: psicoeducación sobre el ciclo de la ansiedad y práctica guiada de respiración diafragmática.', pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '10:40:00')),
        (20, 26, 13, 'Sesión 2/6: revisión de autorregistro nocturno y ajuste de rutina de higiene del sueño con mejoría inicial.', pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '10:00:00')),
        (21, 29, 12, 'Sesión 1/5 (retoma tras inasistencia): adecuada vinculación mediante juego simbólico y reconocimiento de emociones básicas.', pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '15:40:00')),
        (22, 32, 13, 'Sesión 1/3: mapeo de estresores laborales y diseño de pausas activas diarias.', pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '15:40:00')),
        (23, 33, 13, 'Sesión 2/3: entrenamiento en límites saludables y comunicación asertiva en el hogar.', pg_temp.sem_ts(pg_temp.sem_past_workday(3), TIME '11:20:00')),
        (24, 34, 13, 'Sesión 3/3 (cierre): objetivos terapéuticos alcanzados; se programa valoración de seguimiento.', pg_temp.sem_ts(pg_temp.sem_past_workday(2), TIME '16:20:00')),
        (25, 35, 14, 'Sesión 1/4 virtual: técnicas de planeación semanal y manejo fisiológico de la ansiedad ante exámenes.', pg_temp.sem_ts(pg_temp.sem_past_workday(4), TIME '15:20:00')),

        -- === MES ANTERIOR (cn_id 26..45) ===
        (26, 38, 13, 'Valoración inicial: crisis de ansiedad semanales asociadas a historia de desplazamiento. Se recomienda paquete cognitivo-conductual de 4 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '10:00:00')),
        (27, 39, 12, 'Valoración infantil: dificultad para integrarse con pares y baja tolerancia a la frustración. Se sugiere paquete de 3 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '09:00:00')),
        (28, 40, 14, 'Valoración virtual: predominan síntomas individuales de angustia nocturna. Se remite al Dr. Esteban Vargas.', pg_temp.sem_ts(pg_temp.sem_past_workday(42), TIME '09:00:00')),
        (29, 41, 25, 'Tamizaje neuropsicológico infantil: desempeño acorde a edad con fatigabilidad atencional leve. Se sugiere ciclo de 3 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '09:40:00')),
        (30, 42, 13, 'Valoración puntual de estrés laboral. Se entregan herramientas de organización de prioridades y pautas de descanso.', pg_temp.sem_ts(pg_temp.sem_past_workday(40), TIME '15:00:00')),
        (31, 43, 14, 'Valoración virtual: sobrecarga por posgrado y tensión interpersonal. Se sugiere ciclo de 4 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '14:00:00')),
        (32, 44, 13, 'Valoración por remisión completada. Adaptación progresiva a ciudad de destino; se acuerdan estrategias de autorregulación nocturna.', pg_temp.sem_ts(pg_temp.sem_past_workday(37), TIME '11:20:00')),
        (33, 46, 25, 'Tamizaje cognitivo adulto sin signos de deterioro orgánico; quejas atencionales secundarias a fatiga laboral.', pg_temp.sem_ts(pg_temp.sem_past_workday(31), TIME '15:00:00')),
        (34, 48, 14, 'Valoración familiar adolescente: apertura al diálogo entre madre e hijo; se establecen acuerdos básicos de convivencia.', pg_temp.sem_ts(pg_temp.sem_past_workday(27), TIME '09:40:00')),
        (35, 49, 12, 'Sesión de orientación a madre cuidadora: descarga emocional y estrategias prácticas de red de apoyo familiar.', pg_temp.sem_ts(pg_temp.sem_past_workday(27), TIME '15:40:00')),
        (36, 50, 25, 'Seguimiento post-paquete: se mantiene reducción significativa de crisis de ansiedad y adecuada adherencia a rutinas.', pg_temp.sem_ts(pg_temp.sem_past_workday(25), TIME '09:00:00')),
        (37, 66, 14, 'Orientación familiar presencial: mejora en comunicación con hijos adultos y manejo constructivo de desacuerdos.', pg_temp.sem_ts(pg_temp.sem_past_workday(22), TIME '11:00:00')),
        (38, 53, 13, 'Sesión 1/4 CP 16: identificación de señales fisiológicas tempranas de ansiedad y técnicas de anclaje sensorial.', pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '10:40:00')),
        (39, 54, 13, 'Sesión 2/4 CP 16: registro de pensamientos automáticos y debate cognitivo guiado.', pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '10:00:00')),
        (40, 55, 13, 'Sesión 3/4 CP 16: exposición gradual a situaciones evitadas con respuesta ansiosa controlada.', pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '10:40:00')),
        (41, 56, 13, 'Sesión 4/4 CP 16 (cierre): logro total de objetivos y plan escrito de prevención de recaídas.', pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '10:00:00')),
        (42, 57, 12, 'Sesión 1/3 CP 17: vínculo terapéutico consolidado mediante juego de roles y semáforo emocional.', pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '09:40:00')),
        (43, 59, 12, 'Sesión 2/3 CP 17: ensayo de estrategias para iniciar conversaciones con compañeros de aula.', pg_temp.sem_ts(pg_temp.sem_past_workday(33), TIME '09:40:00')),
        (44, 60, 12, 'Sesión 3/3 CP 17 (cierre): mejora notable reportada por abuela y docente; cierre exitoso.', pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '10:20:00')),
        (45, 61, 25, 'Sesión 1/3 CP 18: actividades estructuradas de rastreo visual y memoria operativa.', pg_temp.sem_ts(pg_temp.sem_past_workday(37), TIME '10:20:00')),
        (46, 62, 25, 'Sesión 2/3 CP 18: estrategias de fragmentación de tareas escolares y pausas cada 15 minutos.', pg_temp.sem_ts(pg_temp.sem_past_workday(34), TIME '11:00:00')),
        (47, 63, 25, 'Sesión 3/3 CP 18 (cierre): entrega de recomendaciones pedagógicas a la madre; cierre exitoso.', pg_temp.sem_ts(pg_temp.sem_past_workday(29), TIME '11:40:00')),
        (48, 64, 14, 'Sesión 1/4 CP 19: identificación de factores de estrés académico y planificación realista semanal.', pg_temp.sem_ts(pg_temp.sem_past_workday(36), TIME '14:40:00')),

        -- === SEMANAS 2 A 4 ATRÁS (cn_id 49..62) ===
        (49, 67, 14, 'Valoración virtual: desgaste emocional por jornadas extensas de teletrabajo y tensión de pareja. Se sugiere paquete de 6 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '09:00:00')),
        (50, 68, 25, 'Valoración neuropsicológica infantil: inquietud motora y distractibilidad en tareas largas. Se plantea paquete de 5 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '09:40:00')),
        (51, 69, 13, 'Valoración virtual: ansiedad social moderada ante reuniones laborales. Se acuerdan ejercicios de exposición gradual.', pg_temp.sem_ts(pg_temp.sem_past_workday(20), TIME '10:00:00')),
        (52, 70, 13, 'Valoración inicial: fatiga emocional del rol paterno y preocupación constante. Se propone ciclo breve de 3 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '15:00:00')),
        (53, 71, 12, 'Valoración infantil: temor nocturno y timidez en ingreso escolar. Se sugiere paquete lúdico de 5 sesiones.', pg_temp.sem_ts(pg_temp.sem_past_workday(18), TIME '09:40:00')),
        (54, 72, 12, 'Valoración adolescente acompañada por abuela: fortalecimiento de autoconcepto y manejo de críticas entre pares.', pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '11:00:00')),
        (55, 73, 14, 'Seguimiento familiar: se identifica necesidad de espacio individual adolescente; se remite a Dra. Valentina Morales.', pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '10:20:00')),
        (56, 76, 12, 'Seguimiento post-paquete: excelente consolidación de hábitos de lectura y mayor seguridad en aula.', pg_temp.sem_ts(pg_temp.sem_past_workday(8), TIME '10:20:00')),
        (57, 78, 14, 'Sesión 1/6 CP 20: diseño de ritual de cierre laboral diario y límites digitales.', pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '14:00:00')),
        (58, 79, 14, 'Sesión 2/6 CP 20: práctica de escucha activa y acuerdos equitativos en el hogar.', pg_temp.sem_ts(pg_temp.sem_past_workday(11), TIME '14:40:00')),
        (59, 81, 25, 'Sesión 1/5 CP 21: entrenamiento atencional lúdico con metas de 10 minutos sin interrupción.', pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '15:00:00')),
        (60, 87, 25, 'Sesión 2/5 CP 21: implementación de tablero de reforzamiento positivo en casa con buena acogida.', pg_temp.sem_ts(pg_temp.sem_past_workday(9), TIME '15:40:00')),
        (61, 88, 25, 'Sesión 3/5 CP 21: entrenamiento conjunto con el padre en instrucciones claras y breves.', pg_temp.sem_ts(pg_temp.sem_past_workday(6), TIME '09:00:00')),
        (62, 82, 13, 'Sesión 1/3 CP 22: reconocimiento de señales de agotamiento y técnicas de descompresión diaria.', pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '11:20:00')),
        (63, 83, 13, 'Sesión 2/3 CP 22: organización realista de horarios familiares y espacios de descanso.', pg_temp.sem_ts(pg_temp.sem_past_workday(13), TIME '15:40:00')),
        (64, 84, 13, 'Sesión 3/3 CP 22 (cierre): disminución sostenida del estrés parental y cierre de paquete.', pg_temp.sem_ts(pg_temp.sem_past_workday(9), TIME '12:00:00'))
) AS v(cn_id, app_id, psy_id, cn_observation, cn_created_at)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_appointment a WHERE a.app_id = v.app_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND NOT EXISTS (SELECT 1 FROM public.clinical_notes cn WHERE cn.cn_id = v.cn_id OR cn.app_id = v.app_id)
ON CONFLICT (cn_id) DO NOTHING;

INSERT INTO pg_temp._ok_clinical_note (cn_id)
SELECT cn.cn_id
FROM public.clinical_notes cn
JOIN pg_temp._ok_appointment a ON a.app_id = cn.app_id
WHERE cn.cn_id BETWEEN 10 AND 64
ON CONFLICT DO NOTHING;

SELECT setval(
    pg_get_serial_sequence('public.clinical_notes_audit', 'cna_id'),
    GREATEST(COALESCE((SELECT MAX(cna_id) FROM public.clinical_notes_audit), 9), 9),
    true
);

-- Auditoría de creación ('create') para cada nota del seed
INSERT INTO public.clinical_notes_audit (cn_id, psy_id, cna_date, cna_ip_address, cna_action)
SELECT
    cn.cn_id,
    cn.psy_id,
    cn.cn_created_at,
    '190.24.120.' || (10 + cn.psy_id)::text,
    'create'
FROM public.clinical_notes cn
JOIN pg_temp._ok_clinical_note ok ON ok.cn_id = cn.cn_id
WHERE NOT EXISTS (
    SELECT 1 FROM public.clinical_notes_audit a
    WHERE a.cn_id = cn.cn_id AND a.psy_id = cn.psy_id AND a.cna_action = 'create'
)
ORDER BY cn.cn_id;

-- Lecturas posteriores ('view') para trazabilidad clínica
INSERT INTO public.clinical_notes_audit (cn_id, psy_id, cna_date, cna_ip_address, cna_action)
SELECT v.cn_id, v.psy_id, v.cna_date, v.ip_addr, 'view'
FROM (
    VALUES
        (10, 13, pg_temp.sem_ts(pg_temp.sem_past_workday(4),  TIME '09:30:00'), '190.24.120.23'),
        (11, 12, pg_temp.sem_ts(pg_temp.sem_past_workday(3),  TIME '14:30:00'), '190.24.120.22'),
        (19, 13, pg_temp.sem_ts(pg_temp.sem_past_workday(2),  TIME '08:50:00'), '190.24.120.23'),
        (26, 13, pg_temp.sem_ts(pg_temp.sem_past_workday(39), TIME '09:20:00'), '190.24.120.23'),
        (29, 25, pg_temp.sem_ts(pg_temp.sem_past_workday(37), TIME '09:05:00'), '190.24.120.35'),
        (49, 14, pg_temp.sem_ts(pg_temp.sem_past_workday(16), TIME '12:50:00'), '190.24.120.24'),
        (50, 25, pg_temp.sem_ts(pg_temp.sem_past_workday(14), TIME '13:50:00'), '190.24.120.35')
) AS v(cn_id, psy_id, cna_date, ip_addr)
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_clinical_note ok WHERE ok.cn_id = v.cn_id)
  AND EXISTS (SELECT 1 FROM pg_temp._ok_psychologist ps WHERE ps.psy_id = v.psy_id)
  AND NOT EXISTS (
      SELECT 1 FROM public.clinical_notes_audit a
      WHERE a.cn_id = v.cn_id AND a.psy_id = v.psy_id AND a.cna_action = 'view'
  );

-- =============================================================================
-- 11. ACEPTACIONES DE POLÍTICAS (policy_acceptance)
-- =============================================================================
-- SOLO referencia documentos YA EXISTENTES en public.policy_documents (NO crea
-- ni modifica policy_documents).

SELECT setval(
    pg_get_serial_sequence('public.policy_acceptance', 'pa_id'),
    GREATEST(COALESCE((SELECT MAX(pa_id) FROM public.policy_acceptance), 9), 9),
    true
);

-- 11a. Términos de cuenta (account_terms, terms_of_use, privacy_policy) para usuarios del seed
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    u.use_id,
    NULL,
    NULL,
    pd.pd_id,
    COALESCE(p.per_created_at, pg_temp.sem_now() - interval '5 days'),
    '181.50.30.' || (10 + u.use_id)::text,
    NULL,
    'web',
    NULL
FROM pg_temp._ok_user u
JOIN public.person p ON p.per_id = u.use_id
JOIN (
    SELECT DISTINCT ON (pd_type) pd_id
    FROM public.policy_documents
    WHERE pd_type IN ('account_terms', 'terms_of_use', 'privacy_policy')
    ORDER BY pd_type, pd_effective_from DESC, pd_id DESC
) pd ON true
ON CONFLICT (per_id, pd_id) WHERE (dep_id IS NULL AND cn_id IS NULL AND app_id IS NULL) DO NOTHING;

-- 11b. Términos de agenda (schedule_terms) para psicólogos operativos 12, 13, 14 y 25
--      (Psy 15 queda sin aceptar a propósito para probar SCHEDULE_TERMS_NOT_ACCEPTED)
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    ps.psy_id,
    NULL,
    NULL,
    pd.pd_id,
    pg_temp.sem_now() - interval '60 days',
    '190.24.120.' || (10 + ps.psy_id)::text,
    NULL,
    'web',
    NULL
FROM pg_temp._ok_psychologist ps
JOIN (
    SELECT pd_id
    FROM public.policy_documents
    WHERE pd_type = 'schedule_terms'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
WHERE ps.psy_id IN (12, 13, 14, 25)
ON CONFLICT (per_id, pd_id) WHERE (dep_id IS NULL AND cn_id IS NULL AND app_id IS NULL) DO NOTHING;

-- 11c. Autorizaciones asistidas para consultantes sin cuenta (23 teléfono, 34 presencial, 39 whatsapp)
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    v.per_id,
    NULL,
    NULL,
    pd.pd_id,
    v.accepted_at,
    v.ip_addr,
    NULL,
    v.channel,
    CASE
        WHEN EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = v.sec_ref) THEN v.sec_ref
        WHEN EXISTS (SELECT 1 FROM pg_temp._ok_user u WHERE u.use_id = 11) THEN 11
        ELSE NULL
    END
FROM (
    VALUES
        (23, pg_temp.sem_now() - interval '6 days',  '190.24.120.21', 'telefono',   11),
        (34, pg_temp.sem_now() - interval '44 days', '190.24.120.36', 'presencial', 26),
        (39, pg_temp.sem_now() - interval '21 days', '190.24.120.36', 'whatsapp',   26)
) AS v(per_id, accepted_at, ip_addr, channel, sec_ref)
JOIN (
    SELECT pd_id
    FROM public.policy_documents
    WHERE pd_type = 'data_treatment'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
WHERE EXISTS (SELECT 1 FROM pg_temp._ok_person p WHERE p.per_id = v.per_id)
ON CONFLICT (per_id, pd_id) WHERE (dep_id IS NULL AND cn_id IS NULL AND app_id IS NULL) DO NOTHING;

-- 11d. Aceptaciones de solicitud (data_treatment + privacy_policy) por cada valoración no remitida
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    a.req_id,
    NULL,
    NULL,
    pd.pd_id,
    a.app_created_at,
    '181.50.32.' || (10 + (a.app_id % 200))::text,
    a.app_id,
    CASE
        WHEN a.req_id = 23 THEN 'telefono'
        WHEN a.req_id = 34 THEN 'presencial'
        WHEN a.req_id = 39 THEN 'whatsapp'
        ELSE 'web'
    END,
    CASE
        WHEN a.req_id = 23 AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 11) THEN 11
        WHEN a.req_id IN (34, 39) AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 26) THEN 26
        WHEN a.req_id IN (34, 39) AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 11) THEN 11
        ELSE NULL
    END
FROM public.appointments a
JOIN pg_temp._ok_appointment ok ON ok.app_id = a.app_id
JOIN (
    SELECT DISTINCT ON (pd_type) pd_id
    FROM public.policy_documents
    WHERE pd_type IN ('data_treatment', 'privacy_policy')
    ORDER BY pd_type, pd_effective_from DESC, pd_id DESC
) pd ON true
WHERE a.app_kind = 'valoracion'
  AND a.app_referred_from_app_id IS NULL
ON CONFLICT (app_id, pd_id) WHERE (app_id IS NOT NULL) DO NOTHING;

-- 11e. Consentimiento de menor (dependent_consent) para valoraciones de dependientes
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    a.req_id,
    a.app_patient_dependent_id,
    NULL,
    pd.pd_id,
    a.app_created_at,
    '181.50.32.' || (10 + (a.app_id % 200))::text,
    a.app_id,
    CASE
        WHEN a.req_id = 23 THEN 'telefono'
        WHEN a.req_id = 39 THEN 'whatsapp'
        ELSE 'web'
    END,
    CASE
        WHEN a.req_id = 23 AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 11) THEN 11
        WHEN a.req_id = 39 AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 26) THEN 26
        WHEN a.req_id = 39 AND EXISTS (SELECT 1 FROM pg_temp._ok_user WHERE use_id = 11) THEN 11
        ELSE NULL
    END
FROM public.appointments a
JOIN pg_temp._ok_appointment ok ON ok.app_id = a.app_id
JOIN (
    SELECT pd_id
    FROM public.policy_documents
    WHERE pd_type = 'dependent_consent'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
WHERE a.app_kind = 'valoracion'
  AND a.app_patient_dependent_id IS NOT NULL
  AND a.app_referred_from_app_id IS NULL
ON CONFLICT (app_id, pd_id) WHERE (app_id IS NOT NULL) DO NOTHING;

-- 11f. Aceptación de clinical_note_terms por cada nota clínica del seed
INSERT INTO public.policy_acceptance (
    per_id, dep_id, cn_id, pd_id, pa_accepted_at, pa_ip_address, app_id, pa_channel, pa_registered_by
)
SELECT
    cn.psy_id,
    NULL,
    cn.cn_id,
    pd.pd_id,
    cn.cn_created_at,
    '190.24.120.' || (10 + cn.psy_id)::text,
    NULL,
    'web',
    NULL
FROM public.clinical_notes cn
JOIN pg_temp._ok_clinical_note ok ON ok.cn_id = cn.cn_id
JOIN (
    SELECT pd_id
    FROM public.policy_documents
    WHERE pd_type = 'clinical_note_terms'
    ORDER BY pd_effective_from DESC, pd_id DESC
    LIMIT 1
) pd ON true
ON CONFLICT (cn_id, pd_id) WHERE (cn_id IS NOT NULL) DO NOTHING;

-- =============================================================================
-- 12. DONANTES (dono_id 10..23) Y DONACIONES DE 2 MESES (don_id 10..45)
-- =============================================================================
-- - 36 donaciones distribuidas en los últimos 60 días:
--     * 10 en los últimos 7 días (don_id 10..19)
--     * 12 entre hace 8 y 29 días (don_id 20..31 — completa el mes actual)
--     * 14 entre hace 31 y 59 días (don_id 32..45 — mes anterior para comparativos)
-- - Cubre los 5 estados Wompi, los 4 medios de pago y los 5 rangos de monto.
-- - don_payment_method_id = NULL (no depende de public.payment_method).
-- - El trigger trg_donation_update_donor_total recalcula donors.dono_total_amount.

INSERT INTO public.donors (dono_id, dono_total_amount, dono_email, dono_last_donation_date)
SELECT v.dono_id, 0.00, v.dono_email, v.dono_last_donation_date
FROM (
    VALUES
        (10, 'donante.camila@donante-semana.sana.test',     pg_temp.sem_date() - 1),
        (11, 'donante.coop@donante-semana.sana.test',       pg_temp.sem_date() - 2),
        (12, 'donante.fernando@donante-semana.sana.test',   pg_temp.sem_date() - 3),
        (13, 'donante.laura@donante-semana.sana.test',      pg_temp.sem_date() - 4),
        (14, 'donante.hector@donante-semana.sana.test',     pg_temp.sem_date() - 5),
        (15, 'donante.aliados@donante-semana.sana.test',    pg_temp.sem_date()),
        (16, 'donante.agrohuila@donante-semana.sana.test',  pg_temp.sem_date() - 9),
        (17, 'donante.veronica@donante-semana.sana.test',   pg_temp.sem_date() - 11),
        (18, 'donante.sebastian@donante-semana.sana.test',  pg_temp.sem_date() - 14),
        (19, 'donante.marcela@donante-semana.sana.test',    pg_temp.sem_date() - 18),
        (20, 'donante.constructora@donante-semana.sana.test', pg_temp.sem_date() - 22),
        (21, 'donante.eduardo@donante-semana.sana.test',    pg_temp.sem_date() - 27),
        (22, 'donante.claudia@donante-semana.sana.test',    pg_temp.sem_date() - 35),
        (23, 'donante.asociacion@donante-semana.sana.test', pg_temp.sem_date() - 42)
) AS v(dono_id, dono_email, dono_last_donation_date)
WHERE NOT EXISTS (
    SELECT 1 FROM public.donors d
    WHERE d.dono_id = v.dono_id OR lower(d.dono_email) = lower(v.dono_email)
)
ON CONFLICT DO NOTHING;

INSERT INTO pg_temp._ok_donor (dono_id)
SELECT d.dono_id
FROM public.donors d
WHERE d.dono_id BETWEEN 10 AND 23
  AND lower(d.dono_email) LIKE '%@donante-semana.sana.test'
ON CONFLICT DO NOTHING;

INSERT INTO public.donation (
    don_id, don_wompi_transaction_id, don_reference, don_amount_in_cents,
    don_percentage_fee_in_cents, don_fixed_fee_in_cents, don_iva_in_cents,
    don_fee_in_cents, don_net_amount_in_cents,
    don_currency, don_status, don_payment_method_type,
    don_donor_email, don_donor_full_name, don_environment,
    don_wompi_created_at, don_created_at,
    don_terms_pd_id, don_terms_accepted_at, don_ip_address,
    don_donor_id, don_payment_method_id, don_description
)
WITH raw_rows AS (
    SELECT
        v.*,
        CASE WHEN v.status = 'APPROVED' THEN ((v.amount_cents / 100) * 265 + 5000) / 10000 * 100 ELSE 0::bigint END AS pct_fee,
        CASE WHEN v.status = 'APPROVED' THEN 70000::bigint ELSE 0::bigint END AS fixed_fee,
        CASE WHEN v.status = 'APPROVED' THEN LEAST(v.amount_cents, ((v.amount_cents / 100) * 31535 + 833500000) / 1000000 * 100) ELSE 0::bigint END AS total_fee
    FROM (
        VALUES
            -- === ÚLTIMOS 7 DÍAS (don_id 10..19) ===
            (10, 'seed-sem-wompi-0010', 'SANA-SEM-DON-0010',  1500000::bigint, 'APPROVED', 'NEQUI',                'donante.hector@donante-semana.sana.test',       'Héctor Mauricio Salinas Paredes',        pg_temp.sem_now() - interval '6 days',                      '186.80.21.10', 14, 'Aporte solidario para jornadas infantiles.'),
            (11, 'seed-sem-wompi-0011', 'SANA-SEM-DON-0011',  3500000::bigint, 'APPROVED', 'CARD',                 'donante.laura@donante-semana.sana.test',        'Laura Milena Perdomo Ospina',            pg_temp.sem_now() - interval '5 days',                      '186.80.21.11', 13, 'Contribución mensual para consultas psicológicas.'),
            (12, 'seed-sem-wompi-0012', 'SANA-SEM-DON-0012',  4500000::bigint, 'DECLINED', 'CARD',                 'donante.hector@donante-semana.sana.test',       'Héctor Mauricio Salinas Paredes',        pg_temp.sem_now() - interval '5 days' + interval '2 hours', '186.80.21.12', 14, 'Intento rechazado por validación bancaria.'),
            (13, 'seed-sem-wompi-0013', 'SANA-SEM-DON-0013',  7500000::bigint, 'APPROVED', 'BANCOLOMBIA_TRANSFER', 'donante.laura@donante-semana.sana.test',        'Laura Milena Perdomo Ospina',            pg_temp.sem_now() - interval '4 days',                      '186.80.21.13', 13, 'Aporte para materiales terapéuticos infantiles.'),
            (14, 'seed-sem-wompi-0014', 'SANA-SEM-DON-0014',  5000000::bigint, 'PENDING',  'PSE',                  'donante.fernando@donante-semana.sana.test',     'Fernando Augusto Tovar Molina',          pg_temp.sem_now() - interval '3 days',                      '186.80.21.14', 12, 'Transacción PSE en verificación bancaria.'),
            (15, 'seed-sem-wompi-0015', 'SANA-SEM-DON-0015',  3000000::bigint, 'VOIDED',   'CARD',                 'donante.fernando@donante-semana.sana.test',     'Fernando Augusto Tovar Molina',          pg_temp.sem_now() - interval '3 days' + interval '3 hours', '186.80.21.15', 12, 'Transacción anulada antes de liquidación.'),
            (16, 'seed-sem-wompi-0016', 'SANA-SEM-DON-0016', 25000000::bigint, 'APPROVED', 'PSE',                  'donante.coop@donante-semana.sana.test',         'Cooperativa Cafetera del Norte del Huila', pg_temp.sem_now() - interval '2 days',                    '186.80.21.16', 11, 'Donación institucional para paquetes de atención.'),
            (17, 'seed-sem-wompi-0017', 'SANA-SEM-DON-0017',  2000000::bigint, 'ERROR',    'NEQUI',                'donante.camila@donante-semana.sana.test',       'Camila Andrea Méndez Salazar',           pg_temp.sem_now() - interval '2 days' + interval '4 hours', '186.80.21.17', 10, 'Error temporal de comunicación con pasarela.'),
            (18, 'seed-sem-wompi-0018', 'SANA-SEM-DON-0018',  8000000::bigint, 'APPROVED', 'CARD',                 'donante.camila@donante-semana.sana.test',       'Camila Andrea Méndez Salazar',           pg_temp.sem_now() - interval '1 day',                       '186.80.21.18', 10, 'Reintento exitoso de apoyo a salud mental.'),
            (19, 'seed-sem-wompi-0019', 'SANA-SEM-DON-0019', 65000000::bigint, 'APPROVED', 'BANCOLOMBIA_TRANSFER', 'donante.aliados@donante-semana.sana.test',      'Red de Aliados por la Infancia Huilense', pg_temp.sem_now() - interval '4 hours',                    '186.80.21.19', 15, 'Aporte patrocinio semanal atención integral.'),

            -- === RESTO DEL MES ACTUAL: días -8 a -29 (don_id 20..31) ===
            (20, 'seed-sem-wompi-0020', 'SANA-SEM-DON-0020', 18000000::bigint, 'APPROVED', 'PSE',                  'donante.agrohuila@donante-semana.sana.test',    'AgroHuila Sostenible S.A.S.',            pg_temp.sem_now() - interval '9 days',                      '186.80.22.20', 16, 'Apoyo empresarial a terapias de niñez rural.'),
            (21, 'seed-sem-wompi-0021', 'SANA-SEM-DON-0021',  4000000::bigint, 'APPROVED', 'CARD',                 'donante.veronica@donante-semana.sana.test',     'Verónica Isabel Rojas Calderón',         pg_temp.sem_now() - interval '11 days',                     '186.80.22.21', 17, 'Donación solidaria para acompañamiento psicológico.'),
            (22, 'seed-sem-wompi-0022', 'SANA-SEM-DON-0022',  1800000::bigint, 'APPROVED', 'NEQUI',                'donante.sebastian@donante-semana.sana.test',    'Sebastián David Perdomo Castro',         pg_temp.sem_now() - interval '14 days',                     '186.80.22.22', 18, 'Aporte voluntario comunidad Campoalegre.'),
            (23, 'seed-sem-wompi-0023', 'SANA-SEM-DON-0023',  6000000::bigint, 'DECLINED', 'CARD',                 'donante.sebastian@donante-semana.sana.test',    'Sebastián David Perdomo Castro',         pg_temp.sem_now() - interval '15 days',                     '186.80.22.23', 18, 'Fondos insuficientes reportados por banco.'),
            (24, 'seed-sem-wompi-0024', 'SANA-SEM-DON-0024',  9500000::bigint, 'APPROVED', 'BANCOLOMBIA_TRANSFER', 'donante.marcela@donante-semana.sana.test',      'Marcela Eugenia Trujillo Silva',         pg_temp.sem_now() - interval '18 days',                     '186.80.22.24', 19, 'Contribución para materiales lúdicos infantiles.'),
            (25, 'seed-sem-wompi-0025', 'SANA-SEM-DON-0025', 55000000::bigint, 'APPROVED', 'PSE',                  'donante.constructora@donante-semana.sana.test', 'Constructora Surcolombiana Ltda.',       pg_temp.sem_now() - interval '20 days',                     '186.80.22.25', 20, 'Patrocinio mensual programas de bienestar familiar.'),
            (26, 'seed-sem-wompi-0026', 'SANA-SEM-DON-0026',  3000000::bigint, 'APPROVED', 'NEQUI',                'donante.camila@donante-semana.sana.test',       'Camila Andrea Méndez Salazar',           pg_temp.sem_now() - interval '22 days',                     '186.80.22.26', 10, 'Aporte quincenal para citas gratuitas.'),
            (27, 'seed-sem-wompi-0027', 'SANA-SEM-DON-0027',  2500000::bigint, 'VOIDED',   'CARD',                 'donante.eduardo@donante-semana.sana.test',      'Eduardo Andrés Fierro Muñoz',            pg_temp.sem_now() - interval '24 days',                     '186.80.22.27', 21, 'Anulación solicitada por duplicidad de clic.'),
            (28, 'seed-sem-wompi-0028', 'SANA-SEM-DON-0028', 12000000::bigint, 'APPROVED', 'CARD',                 'donante.eduardo@donante-semana.sana.test',      'Eduardo Andrés Fierro Muñoz',            pg_temp.sem_now() - interval '25 days',                     '186.80.22.28', 21, 'Donación para atención a población vulnerable.'),
            (29, 'seed-sem-wompi-0029', 'SANA-SEM-DON-0029',  1200000::bigint, 'APPROVED', 'NEQUI',                'donante.laura@donante-semana.sana.test',        'Laura Milena Perdomo Ospina',            pg_temp.sem_now() - interval '27 days',                     '186.80.22.29', 13, 'Pequeño aporte campaña niñez feliz.'),
            (30, 'seed-sem-wompi-0030', 'SANA-SEM-DON-0030',  4500000::bigint, 'PENDING',  'PSE',                  'donante.veronica@donante-semana.sana.test',     'Verónica Isabel Rojas Calderón',         pg_temp.sem_now() - interval '28 days',                     '186.80.22.30', 17, 'Pago PSE en espera de respuesta bancaria.'),
            (31, 'seed-sem-wompi-0031', 'SANA-SEM-DON-0031', 32000000::bigint, 'APPROVED', 'BANCOLOMBIA_TRANSFER', 'donante.coop@donante-semana.sana.test',         'Cooperativa Cafetera del Norte del Huila', pg_temp.sem_now() - interval '29 days',                   '186.80.22.31', 11, 'Aporte corporativo cierre de mes.'),

            -- === MES ANTERIOR: días -31 a -59 (don_id 32..45 — comparativos en reportes) ===
            (32, 'seed-sem-wompi-0032', 'SANA-SEM-DON-0032',  5000000::bigint, 'APPROVED', 'CARD',                 'donante.claudia@donante-semana.sana.test',      'Claudia Lorena Quintero Vargas',         pg_temp.sem_now() - interval '32 days',                     '186.80.23.32', 22, 'Aporte solidario mes anterior.'),
            (33, 'seed-sem-wompi-0033', 'SANA-SEM-DON-0033',  1500000::bigint, 'APPROVED', 'NEQUI',                'donante.claudia@donante-semana.sana.test',      'Claudia Lorena Quintero Vargas',         pg_temp.sem_now() - interval '35 days',                     '186.80.23.33', 22, 'Donación espontánea jornada comunitaria.'),
            (34, 'seed-sem-wompi-0034', 'SANA-SEM-DON-0034', 15000000::bigint, 'APPROVED', 'PSE',                  'donante.agrohuila@donante-semana.sana.test',    'AgroHuila Sostenible S.A.S.',            pg_temp.sem_now() - interval '38 days',                     '186.80.23.34', 16, 'Aporte mensual atención psicosocial rural.'),
            (35, 'seed-sem-wompi-0035', 'SANA-SEM-DON-0035',  3500000::bigint, 'DECLINED', 'CARD',                 'donante.fernando@donante-semana.sana.test',     'Fernando Augusto Tovar Molina',          pg_temp.sem_now() - interval '40 days',                     '186.80.23.35', 12, 'Tarjeta bloqueada temporalmente.'),
            (36, 'seed-sem-wompi-0036', 'SANA-SEM-DON-0036', 60000000::bigint, 'APPROVED', 'BANCOLOMBIA_TRANSFER', 'donante.asociacion@donante-semana.sana.test',   'Asociación de Comerciantes de Neiva',    pg_temp.sem_now() - interval '42 days',                     '186.80.23.36', 23, 'Donación solidaria campaña salud mental juvenil.'),
            (37, 'seed-sem-wompi-0037', 'SANA-SEM-DON-0037',  8500000::bigint, 'APPROVED', 'CARD',                 'donante.marcela@donante-semana.sana.test',      'Marcela Eugenia Trujillo Silva',         pg_temp.sem_now() - interval '44 days',                     '186.80.23.37', 19, 'Apoyo a valoración psicológica infantil.'),
            (38, 'seed-sem-wompi-0038', 'SANA-SEM-DON-0038',  2500000::bigint, 'ERROR',    'NEQUI',                'donante.hector@donante-semana.sana.test',       'Héctor Mauricio Salinas Paredes',        pg_temp.sem_now() - interval '46 days',                     '186.80.23.38', 14, 'Tiempo de espera excedido en pasarela.'),
            (39, 'seed-sem-wompi-0039', 'SANA-SEM-DON-0039',  4500000::bigint, 'APPROVED', 'NEQUI',                'donante.hector@donante-semana.sana.test',       'Héctor Mauricio Salinas Paredes',        pg_temp.sem_now() - interval '47 days',                     '186.80.23.39', 14, 'Reintento aprobado para taller familiar.'),
            (40, 'seed-sem-wompi-0040', 'SANA-SEM-DON-0040', 22000000::bigint, 'APPROVED', 'PSE',                  'donante.coop@donante-semana.sana.test',         'Cooperativa Cafetera del Norte del Huila', pg_temp.sem_now() - interval '49 days',                   '186.80.23.40', 11, 'Aporte corporativo mes anterior.'),
            (41, 'seed-sem-wompi-0041', 'SANA-SEM-DON-0041',  7000000::bigint, 'APPROVED', 'CARD',                 'donante.veronica@donante-semana.sana.test',     'Verónica Isabel Rojas Calderón',         pg_temp.sem_now() - interval '51 days',                     '186.80.23.41', 17, 'Donación solidaria bienestar emocional.'),
            (42, 'seed-sem-wompi-0042', 'SANA-SEM-DON-0042',  1800000::bigint, 'APPROVED', 'NEQUI',                'donante.sebastian@donante-semana.sana.test',    'Sebastián David Perdomo Castro',         pg_temp.sem_now() - interval '53 days',                     '186.80.23.42', 18, 'Aporte mensual ciudadanos amigos.'),
            (43, 'seed-sem-wompi-0043', 'SANA-SEM-DON-0043', 48000000::bigint, 'APPROVED', 'BANCOLOMBIA_TRANSFER', 'donante.constructora@donante-semana.sana.test', 'Constructora Surcolombiana Ltda.',       pg_temp.sem_now() - interval '55 days',                     '186.80.23.43', 20, 'Patrocinio mes anterior Fundación Dejando Huellas Felices.'),
            (44, 'seed-sem-wompi-0044', 'SANA-SEM-DON-0044',  3000000::bigint, 'VOIDED',   'CARD',                 'donante.eduardo@donante-semana.sana.test',      'Eduardo Andrés Fierro Muñoz',            pg_temp.sem_now() - interval '57 days',                     '186.80.23.44', 21, 'Pago anulado por cambio de medio.'),
            (45, 'seed-sem-wompi-0045', 'SANA-SEM-DON-0045', 10000000::bigint, 'APPROVED', 'PSE',                  'donante.aliados@donante-semana.sana.test',      'Red de Aliados por la Infancia Huilense', pg_temp.sem_now() - interval '59 days',                    '186.80.23.45', 15, 'Aporte inicial alianza bimestral.')
    ) AS v(
        don_id, txn_id, ref, amount_cents, status, method_type,
        donor_email, donor_name, created_at, ip_addr, donor_id, description
    )
)
SELECT
    v.don_id, v.txn_id, v.ref, v.amount_cents,
    v.pct_fee, v.fixed_fee, v.total_fee - v.pct_fee - v.fixed_fee,
    v.total_fee,
    CASE WHEN v.status = 'APPROVED' THEN v.amount_cents - v.total_fee ELSE 0::bigint END,
    'COP', v.status, v.method_type,
    v.donor_email, v.donor_name, 'test',
    v.created_at, v.created_at,
    (
        SELECT pd_id
        FROM public.policy_documents
        WHERE pd_type = 'donation_terms'
        ORDER BY pd_effective_from DESC, pd_id DESC
        LIMIT 1
    ),
    v.created_at,
    v.ip_addr,
    CASE WHEN EXISTS (SELECT 1 FROM pg_temp._ok_donor d WHERE d.dono_id = v.donor_id) THEN v.donor_id ELSE NULL END,
    NULL,
    v.description
FROM raw_rows v
WHERE NOT EXISTS (
    SELECT 1 FROM public.donation dn
    WHERE dn.don_id = v.don_id
       OR dn.don_wompi_transaction_id = v.txn_id
)
ON CONFLICT DO NOTHING;

-- =============================================================================
-- 13. SINCRONIZACIÓN SEGURA DE SECUENCIAS (solo tablas tocadas por este seed)
-- =============================================================================

SELECT setval(pg_get_serial_sequence('public.person', 'per_id'),
              GREATEST(COALESCE((SELECT MAX(per_id) FROM public.person), 1), 1),
              (SELECT MAX(per_id) IS NOT NULL FROM public.person));
SELECT setval(pg_get_serial_sequence('public.dependents', 'dep_id'),
              GREATEST(COALESCE((SELECT MAX(dep_id) FROM public.dependents), 1), 1),
              (SELECT MAX(dep_id) IS NOT NULL FROM public.dependents));
SELECT setval(pg_get_serial_sequence('public.schedule_recurring_blocks', 'srb_id'),
              GREATEST(COALESCE((SELECT MAX(srb_id) FROM public.schedule_recurring_blocks), 1), 1),
              (SELECT MAX(srb_id) IS NOT NULL FROM public.schedule_recurring_blocks));
SELECT setval(pg_get_serial_sequence('public.schedule', 'sch_id'),
              GREATEST(COALESCE((SELECT MAX(sch_id) FROM public.schedule), 1), 1),
              (SELECT MAX(sch_id) IS NOT NULL FROM public.schedule));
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
