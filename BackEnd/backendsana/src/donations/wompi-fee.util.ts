/**
 * Wompi Colombia Plan Avanzado Agregador public fee tariff constants:
 * 2.65% of the gross transaction amount + $700 COP fixed fee + 19% VAT (IVA)
 * applied over the fee, per successful (APPROVED) transaction.
 *
 * Uses exact BigInt integer arithmetic with half-up rounding to integer COP
 * pesos (then scaled to cents) to maintain exact peso-for-peso parity with
 * the frontend fee transparency calculation and guarantee zero rounding drift.
 */

/** Fixed Wompi aggregator fee in Colombian Pesos ($700 COP). */
export const WOMPI_FIXED_FEE_COP = 700n;

/** Variable Wompi percentage rate numerator (2.65% = 265 / 10_000). */
export const WOMPI_PERCENTAGE_RATE_NUMERATOR = 265n;

/** Scale denominator for the variable percentage fee (10_000 = 100.00%). */
export const WOMPI_PERCENTAGE_RATE_SCALE = 10_000n;

/**
 * Combined variable rate including 19% IVA: 2.65% * 1.19 = 3.1535%
 * expressed over {@link WOMPI_FEE_SCALE} (1_000_000).
 */
export const WOMPI_FEE_RATE_WITH_IVA_SCALED = 31_535n;

/** Scale denominator for the combined fee rate with IVA (1_000_000). */
export const WOMPI_FEE_SCALE = 1_000_000n;

/** Fixed fee including 19% IVA in Colombian Pesos ($700 * 1.19 = $833 COP exact). */
export const WOMPI_FIXED_FEE_WITH_IVA_COP = 833n;

/** Number of cents in one Colombian Peso. */
const CENTS_PER_PESO = 100n;

/** Default supported currency for Wompi Colombia COP tariff. */
const COP_CURRENCY = 'COP';

/**
 * Monetary breakdown of a donation transaction expressed in integer cents.
 *
 * Invariants for every COP transaction:
 * - `percentageFeeInCents + fixedFeeInCents + ivaInCents === totalFeeInCents`
 * - `totalFeeInCents + netAmountInCents === grossAmountInCents`
 * - All fields are non-negative integer strings.
 */
export interface WompiFeeBreakdownInCents {
  /** Gross amount paid by the donor through Wompi, in cents. */
  grossAmountInCents: string;
  /** Variable percentage fee (2.65% of gross amount), in cents. */
  percentageFeeInCents: string;
  /** Fixed aggregator fee ($700 COP), in cents. */
  fixedFeeInCents: string;
  /** VAT (19% applied over variable + fixed fee), in cents. */
  ivaInCents: string;
  /** Total Wompi fee including VAT (`percentage + fixed + iva`), in cents. */
  totalFeeInCents: string;
  /** Actual net amount received by the foundation (`gross - totalFee`), in cents. */
  netAmountInCents: string;
}

/**
 * Parses a numeric/string/bigint cent amount into a non-negative `bigint`.
 * @param amountInCents Amount expressed in cents.
 * @returns Non-negative `bigint` value, or `0n` for invalid or non-positive inputs.
 */
function parseGrossCents(amountInCents: bigint | number | string): bigint {
  if (typeof amountInCents === 'bigint') {
    return amountInCents > 0n ? amountInCents : 0n;
  }
  if (typeof amountInCents === 'number') {
    if (!Number.isFinite(amountInCents) || amountInCents <= 0) {
      return 0n;
    }
    return BigInt(Math.trunc(amountInCents));
  }
  const trimmed = amountInCents.trim();
  if (!/^\d+$/.test(trimmed)) {
    return 0n;
  }
  const parsed = BigInt(trimmed);
  return parsed > 0n ? parsed : 0n;
}

/**
 * Returns a zero-fee breakdown for non-approved transactions (`CHECKOUT`,
 * `PENDING`, `DECLINED`, `VOIDED`, `ERROR`) where Wompi has not settled funds
 * or charged a commission.
 * @param grossAmountInCents Gross transaction amount in cents.
 * @returns Breakdown with `grossAmountInCents` preserved and all fee/net amounts set to `'0'`.
 */
export function zeroWompiFeeBreakdown(
  grossAmountInCents: bigint | number | string,
): WompiFeeBreakdownInCents {
  const gross = parseGrossCents(grossAmountInCents);
  return {
    grossAmountInCents: gross.toString(),
    percentageFeeInCents: '0',
    fixedFeeInCents: '0',
    ivaInCents: '0',
    totalFeeInCents: '0',
    netAmountInCents: '0',
  };
}

/**
 * Calculates the estimated Wompi fee breakdown (2.65% + $700 COP + 19% IVA)
 * and the actual net amount received by the foundation from the gross amount
 * paid in Wompi.
 *
 * Works identically whether or not the donor chose to cover the fee on the
 * frontend, because Wompi always charges its tariff over the gross checkout
 * amount (`amount_in_cents`).
 *
 * @param grossAmountInCents Gross amount charged in Wompi, in integer cents.
 * @param currency ISO-4217 currency code (defaults to `'COP'`).
 * @returns Complete breakdown in integer cents as strings.
 */
export function calculateWompiFeeInCents(
  grossAmountInCents: bigint | number | string,
  currency = COP_CURRENCY,
): WompiFeeBreakdownInCents {
  const gross = parseGrossCents(grossAmountInCents);
  if (gross === 0n) {
    return zeroWompiFeeBreakdown(0n);
  }

  if (currency.trim().toUpperCase() !== COP_CURRENCY) {
    return {
      grossAmountInCents: gross.toString(),
      percentageFeeInCents: '0',
      fixedFeeInCents: '0',
      ivaInCents: '0',
      totalFeeInCents: '0',
      netAmountInCents: gross.toString(),
    };
  }

  const amountCOP = gross / CENTS_PER_PESO;
  const percentageFeeCOP =
    (amountCOP * WOMPI_PERCENTAGE_RATE_NUMERATOR + WOMPI_PERCENTAGE_RATE_SCALE / 2n) /
    WOMPI_PERCENTAGE_RATE_SCALE;
  const fixedFeeCOP = WOMPI_FIXED_FEE_COP;
  const totalFeeCOP =
    (amountCOP * WOMPI_FEE_RATE_WITH_IVA_SCALED +
      WOMPI_FIXED_FEE_WITH_IVA_COP * WOMPI_FEE_SCALE +
      WOMPI_FEE_SCALE / 2n) /
    WOMPI_FEE_SCALE;
  const ivaCOP = totalFeeCOP - percentageFeeCOP - fixedFeeCOP;

  const percentageFeeInCents = percentageFeeCOP * CENTS_PER_PESO;
  const fixedFeeInCents = fixedFeeCOP * CENTS_PER_PESO;
  const ivaInCents = ivaCOP * CENTS_PER_PESO;
  const totalFeeInCents = totalFeeCOP * CENTS_PER_PESO;

  // Guard against sub-minimum transactions (< $860 COP) where fixed fee exceeds gross.
  if (totalFeeInCents >= gross) {
    const cappedTotal = gross;
    const cappedPercentage =
      percentageFeeInCents > cappedTotal ? cappedTotal : percentageFeeInCents;
    const remainingAfterPercentage = cappedTotal - cappedPercentage;
    const cappedFixed =
      fixedFeeInCents > remainingAfterPercentage
        ? remainingAfterPercentage
        : fixedFeeInCents;
    const cappedIva = cappedTotal - cappedPercentage - cappedFixed;

    return {
      grossAmountInCents: gross.toString(),
      percentageFeeInCents: cappedPercentage.toString(),
      fixedFeeInCents: cappedFixed.toString(),
      ivaInCents: cappedIva.toString(),
      totalFeeInCents: cappedTotal.toString(),
      netAmountInCents: '0',
    };
  }

  const netAmountInCents = gross - totalFeeInCents;

  return {
    grossAmountInCents: gross.toString(),
    percentageFeeInCents: percentageFeeInCents.toString(),
    fixedFeeInCents: fixedFeeInCents.toString(),
    ivaInCents: ivaInCents.toString(),
    totalFeeInCents: totalFeeInCents.toString(),
    netAmountInCents: netAmountInCents.toString(),
  };
}
