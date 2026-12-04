-- =============================================================================
-- Migración idempotente: Tipos de columna compatibles con cifrado AES-256-GCM
-- =============================================================================
-- Archivo: DataBase/migrations/2026-12-03-encryption-column-types.sql
-- Propósito:
--   Amplía las columnas con límite varchar que almacenarán sobres cifrados
--   (`enc:v1:<keyId>:<iv>:<tag>:<ciphertext>`) desde el backend NestJS:
--     - public.person.per_vulnerabilities: varchar(75)[] -> text[]
--     - public.email_outbox.email_to:      varchar(320)  -> text
--     - public.email_outbox.email_subject: varchar(998)  -> text
--
--   Las demás columnas clínicas y sensibles (clinical_notes.cn_observation,
--   appointments.app_reason, appointments.app_discard_reason,
--   appointments.app_referral_reason, care_packages.cp_suggestion_comment,
--   care_packages.cp_rejection_reason, care_packages.cp_close_reason,
--   email_outbox.email_text y email_outbox.email_html) ya son de tipo `text`.
--
-- Compatible con:
--   - Neon PostgreSQL (SQL Editor o psql)
--   - Docker Compose local (PostgreSQL 18)
-- =============================================================================

BEGIN;

ALTER TABLE public.person
    ALTER COLUMN per_vulnerabilities TYPE text[]
    USING per_vulnerabilities::text[];

ALTER TABLE public.email_outbox
    ALTER COLUMN email_to TYPE text,
    ALTER COLUMN email_subject TYPE text;

COMMENT ON COLUMN public.person.per_vulnerabilities
    IS E'Condiciones de poblacion vulnerable reportadas opcionalmente por la persona (cifradas a nivel de aplicacion con AES-256-GCM)';

COMMENT ON COLUMN public.clinical_notes.cn_observation
    IS E'Texto libre de la observacion clinica (cifrado a nivel de aplicacion con AES-256-GCM y AAD vinculado a cita y psicologo)';

COMMENT ON COLUMN public.appointments.app_reason
    IS E'Motivo de consulta proporcionado por el paciente al solicitar la cita (cifrado a nivel de aplicacion con AES-256-GCM)';

COMMIT;
