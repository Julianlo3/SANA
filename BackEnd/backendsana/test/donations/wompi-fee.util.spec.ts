import { describe, expect, it } from 'vitest';
import {
  calculateWompiFeeInCents,
  zeroWompiFeeBreakdown,
} from '../../src/donations/wompi-fee.util.js';

describe('calculateWompiFeeInCents', () => {
  it('matches the frontend breakdown for a $20.000 COP donation without covered fee', () => {
    const result = calculateWompiFeeInCents(2_000_000);

    expect(result).toEqual({
      grossAmountInCents: '2000000',
      percentageFeeInCents: '53000',
      fixedFeeInCents: '70000',
      ivaInCents: '23400',
      totalFeeInCents: '146400',
      netAmountInCents: '1853600',
    });
  });

  it('recovers exact $20.000 COP net when the donor covered the fee ($21.511 COP gross)', () => {
    const result = calculateWompiFeeInCents(2_151_100);

    expect(result).toEqual({
      grossAmountInCents: '2151100',
      percentageFeeInCents: '57000',
      fixedFeeInCents: '70000',
      ivaInCents: '24100',
      totalFeeInCents: '151100',
      netAmountInCents: '2000000',
    });
  });

  it('calculates exact fee and net for $50.000 COP and minimum $1.000 COP donations', () => {
    expect(calculateWompiFeeInCents(5_000_000)).toEqual({
      grossAmountInCents: '5000000',
      percentageFeeInCents: '132500',
      fixedFeeInCents: '70000',
      ivaInCents: '38500',
      totalFeeInCents: '241000',
      netAmountInCents: '4759000',
    });

    expect(calculateWompiFeeInCents(100_000)).toEqual({
      grossAmountInCents: '100000',
      percentageFeeInCents: '2700',
      fixedFeeInCents: '70000',
      ivaInCents: '13800',
      totalFeeInCents: '86500',
      netAmountInCents: '13500',
    });
  });

  it('handles maximum donations ($50.000.000 COP covered -> $51.628.952 COP gross) with BigInt precision', () => {
    const result = calculateWompiFeeInCents('5162895200');

    expect(result.netAmountInCents).toBe('5000000000');
    expect(result.totalFeeInCents).toBe('162895200');
    expect(
      BigInt(result.percentageFeeInCents) +
        BigInt(result.fixedFeeInCents) +
        BigInt(result.ivaInCents),
    ).toBe(BigInt(result.totalFeeInCents));
  });

  it('preserves accounting invariants across a wide range of donation amounts', () => {
    const amounts = [
      100_000, 150_000, 500_000, 1_500_000, 2_000_000, 3_500_000, 7_500_000,
      10_000_000, 25_000_000, 75_000_000, 5_000_000_000,
    ];

    for (const gross of amounts) {
      const breakdown = calculateWompiFeeInCents(gross);
      const pct = BigInt(breakdown.percentageFeeInCents);
      const fixed = BigInt(breakdown.fixedFeeInCents);
      const iva = BigInt(breakdown.ivaInCents);
      const totalFee = BigInt(breakdown.totalFeeInCents);
      const net = BigInt(breakdown.netAmountInCents);

      expect(pct).toBeGreaterThanOrEqual(0n);
      expect(fixed).toBeGreaterThanOrEqual(0n);
      expect(iva).toBeGreaterThanOrEqual(0n);
      expect(totalFee).toBeGreaterThan(0n);
      expect(net).toBeGreaterThan(0n);
      expect(pct + fixed + iva).toBe(totalFee);
      expect(totalFee + net).toBe(BigInt(gross));
    }
  });

  it('clamps fee and prevents negative net on sub-minimum transactions (< $860 COP)', () => {
    const result = calculateWompiFeeInCents(50_000);

    expect(result.netAmountInCents).toBe('0');
    expect(result.totalFeeInCents).toBe('50000');
    expect(
      BigInt(result.percentageFeeInCents) +
        BigInt(result.fixedFeeInCents) +
        BigInt(result.ivaInCents),
    ).toBe(50_000n);
  });

  it('returns zero breakdown for invalid or non-positive amounts and zero fee for non-COP currency', () => {
    expect(calculateWompiFeeInCents(0)).toEqual(zeroWompiFeeBreakdown(0));
    expect(calculateWompiFeeInCents(-1000)).toEqual(zeroWompiFeeBreakdown(0));
    expect(calculateWompiFeeInCents('invalid')).toEqual(zeroWompiFeeBreakdown(0));

    expect(calculateWompiFeeInCents(1_000_000, 'USD')).toEqual({
      grossAmountInCents: '1000000',
      percentageFeeInCents: '0',
      fixedFeeInCents: '0',
      ivaInCents: '0',
      totalFeeInCents: '0',
      netAmountInCents: '1000000',
    });
  });

  it('builds a zero-fee breakdown for non-approved statuses', () => {
    expect(zeroWompiFeeBreakdown(5_000_000)).toEqual({
      grossAmountInCents: '5000000',
      percentageFeeInCents: '0',
      fixedFeeInCents: '0',
      ivaInCents: '0',
      totalFeeInCents: '0',
      netAmountInCents: '0',
    });
  });
});
