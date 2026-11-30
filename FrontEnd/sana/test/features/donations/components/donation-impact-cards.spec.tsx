// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import DonationImpactCards from "@/features/donations/components/donation-impact-cards";

afterEach(cleanup);

describe("DonationImpactCards", () => {
  it("muestra las tres tarjetas de cómo se invierte la donación", () => {
    render(<DonationImpactCards />);

    expect(screen.getAllByRole("listitem")).toHaveLength(3);
    expect(screen.getByRole("heading", { level: 3, name: "Atención Terapéutica" })).toBeTruthy();
    expect(screen.getByRole("heading", { level: 3, name: "Nutrición & Salud" })).toBeTruthy();
    expect(screen.getByRole("heading", { level: 3, name: "Talleres y Familia" })).toBeTruthy();
  });
});
