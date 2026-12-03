import { describe, expect, it } from "vitest";
import { estimateDonationSettlement } from "@/features/reports/lib/donation-settlement-estimate";

describe("estimateDonationSettlement", () => {
  it("separates the charged amount into an estimated Wompi fee and net", () => {
    expect(estimateDonationSettlement("200000")).toEqual({
      feeInCents: "89600",
      netAmountInCents: "110400",
    });
  });
});
