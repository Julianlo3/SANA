-- =============================================================================
-- Migración idempotente: Desglose de comisiones Wompi + IVA y valor real neto
-- =============================================================================
-- Archivo: DataBase/migrations/2026-12-03-add-donation-fee-columns.sql
-- Propósito:
--   Agrega a public.donation las columnas de comisión Wompi (2,65% + $700 COP
--   + IVA 19%) y valor neto recibido por la fundación, realiza el backfill de
--   los registros históricos existentes y aplica las restricciones contables.
--
-- Compatible con:
--   - Neon PostgreSQL (SQL Editor o psql)
--   - Docker Compose local (PostgreSQL 18)
-- =============================================================================

BEGIN;

-- 1. Agregar nuevas columnas de forma idempotente
ALTER TABLE public.donation
    ADD COLUMN IF NOT EXISTS don_percentage_fee_in_cents bigint NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS don_fixed_fee_in_cents bigint NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS don_iva_in_cents bigint NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS don_fee_in_cents bigint NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS don_net_amount_in_cents bigint NOT NULL DEFAULT 0;

-- 2. Backfill de registros existentes usando la misma aritmética entera del frontend
--    (Plan Avanzado Agregador: 2,65% + $700 COP + 19% IVA, redondeado al peso)
WITH calc AS (
    SELECT
        don_id,
        don_status,
        don_currency,
        don_amount_in_cents,
        ((don_amount_in_cents / 100) * 265 + 5000) / 10000 * 100 AS raw_pct_fee,
        70000::bigint AS raw_fixed_fee,
        ((don_amount_in_cents / 100) * 31535 + 833500000) / 1000000 * 100 AS raw_total_fee
    FROM public.donation
),
clamped AS (
    SELECT
        don_id,
        don_status,
        UPPER(TRIM(don_currency)) AS norm_currency,
        don_amount_in_cents,
        LEAST(don_amount_in_cents, raw_total_fee) AS capped_total,
        LEAST(LEAST(don_amount_in_cents, raw_total_fee), raw_pct_fee) AS capped_pct,
        LEAST(
            LEAST(don_amount_in_cents, raw_total_fee)
                - LEAST(LEAST(don_amount_in_cents, raw_total_fee), raw_pct_fee),
            raw_fixed_fee
        ) AS capped_fixed
    FROM calc
)
UPDATE public.donation d
SET
    don_percentage_fee_in_cents = CASE
        WHEN c.don_status = 'APPROVED' AND c.norm_currency = 'COP' THEN c.capped_pct
        ELSE 0
    END,
    don_fixed_fee_in_cents = CASE
        WHEN c.don_status = 'APPROVED' AND c.norm_currency = 'COP' THEN c.capped_fixed
        ELSE 0
    END,
    don_iva_in_cents = CASE
        WHEN c.don_status = 'APPROVED' AND c.norm_currency = 'COP'
            THEN c.capped_total - c.capped_pct - c.capped_fixed
        ELSE 0
    END,
    don_fee_in_cents = CASE
        WHEN c.don_status = 'APPROVED' AND c.norm_currency = 'COP' THEN c.capped_total
        ELSE 0
    END,
    don_net_amount_in_cents = CASE
        WHEN c.don_status = 'APPROVED' AND c.norm_currency = 'COP'
            THEN c.don_amount_in_cents - c.capped_total
        WHEN c.don_status = 'APPROVED'
            THEN c.don_amount_in_cents
        ELSE 0
    END
FROM clamped c
WHERE d.don_id = c.don_id;

-- 3. Restricciones contables idempotentes
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'Donation_fee_amounts_ck'
          AND conrelid = 'public.donation'::regclass
    ) THEN
        ALTER TABLE public.donation
            ADD CONSTRAINT "Donation_fee_amounts_ck" CHECK (
                don_percentage_fee_in_cents >= 0
                AND don_fixed_fee_in_cents >= 0
                AND don_iva_in_cents >= 0
                AND don_fee_in_cents >= 0
                AND don_net_amount_in_cents >= 0
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'Donation_fee_breakdown_ck'
          AND conrelid = 'public.donation'::regclass
    ) THEN
        ALTER TABLE public.donation
            ADD CONSTRAINT "Donation_fee_breakdown_ck" CHECK (
                don_fee_in_cents = don_percentage_fee_in_cents + don_fixed_fee_in_cents + don_iva_in_cents
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'Donation_approved_net_ck'
          AND conrelid = 'public.donation'::regclass
    ) THEN
        ALTER TABLE public.donation
            ADD CONSTRAINT "Donation_approved_net_ck" CHECK (
                (don_status = 'APPROVED' AND don_amount_in_cents = don_fee_in_cents + don_net_amount_in_cents)
                OR (don_status <> 'APPROVED' AND don_fee_in_cents = 0 AND don_net_amount_in_cents = 0)
            );
    END IF;
END
$$;

-- 4. Comentarios de documentación
COMMENT ON COLUMN public.donation.don_amount_in_cents
    IS E'Valor bruto donado/cobrado en Wompi expresado en centavos';
COMMENT ON COLUMN public.donation.don_percentage_fee_in_cents
    IS E'Comision variable estimada de Wompi (2,65% sobre el pago total) en centavos; 0 en transacciones no aprobadas';
COMMENT ON COLUMN public.donation.don_fixed_fee_in_cents
    IS E'Comision fija estimada de Wompi ($700 COP) en centavos; 0 en transacciones no aprobadas';
COMMENT ON COLUMN public.donation.don_iva_in_cents
    IS E'IVA estimado (19% sobre la comision de Wompi) en centavos; 0 en transacciones no aprobadas';
COMMENT ON COLUMN public.donation.don_fee_in_cents
    IS E'Comision total estimada de Wompi + IVA (variable + fija + IVA) en centavos; 0 en transacciones no aprobadas';
COMMENT ON COLUMN public.donation.don_net_amount_in_cents
    IS E'Valor real neto que recibe la fundacion tras descontar la comision Wompi + IVA en centavos; 0 en transacciones no aprobadas';

COMMIT;
