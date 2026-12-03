import { calculateWompiFee } from "@/features/donations/services/wompi-service";

/**
 * Estimates a transaction's settlement using the public Wompi fee schedule.
 * @param amountInCents The amount of the transaction in cents.
 * @returns An object containing the estimated fee and net amount in cents.
 */
export function estimateDonationSettlement(amountInCents: string): {
  feeInCents: string;
  netAmountInCents: string;
} {
  const chargedAmountInCents = BigInt(amountInCents);
  const chargedAmountCOP = Number(chargedAmountInCents / BigInt(100));
  const estimatedNetCOP =
    calculateWompiFee(chargedAmountCOP).netReceivedIfNotCovered;
  const netAmountInCents = BigInt(estimatedNetCOP) * BigInt(100);

  return {
    feeInCents: (chargedAmountInCents - netAmountInCents).toString(),
    netAmountInCents: netAmountInCents.toString(),
  };
}
