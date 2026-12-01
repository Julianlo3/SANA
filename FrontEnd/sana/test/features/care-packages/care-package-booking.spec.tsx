// @vitest-environment jsdom

import { act, cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import CarePackageBooking from "@/features/care-packages/components/care-package-booking";
import type { CarePackage } from "@/features/care-packages/types/care-package-types";

const mocks = vi.hoisted(() => ({
  bookCarePackageAppointment: vi.fn(),
  bookFollowUpValuation: vi.fn(),
  getCarePackageAvailability: vi.fn(),
  getFollowUpValuationAvailability: vi.fn(),
}));

vi.mock("@/features/care-packages/services/care-packages-service", () => ({
  bookCarePackageAppointment: mocks.bookCarePackageAppointment,
  bookFollowUpValuation: mocks.bookFollowUpValuation,
  getCarePackageAvailability: mocks.getCarePackageAvailability,
  getFollowUpValuationAvailability: mocks.getFollowUpValuationAvailability,
}));

vi.mock("@/features/consultation-requests/components/consultant-slot-picker", () => ({
  default: () => null,
}));

const carePackage: CarePackage = {
  id: 17,
  state: "activo",
  priority: "media",
  sessionLimit: 6,
  createdAt: "2026-11-17T10:00:00.000Z",
  closedAt: null,
  psychologistId: 7,
  psychologistName: "Psicóloga",
  patientType: "self",
  patientName: "Ana Ejemplo",
  completedSessions: 1,
  reservedSessions: 0,
};

describe("care package booking without availability", () => {
  beforeEach(() => {
    mocks.getCarePackageAvailability.mockResolvedValue([]);
    mocks.getFollowUpValuationAvailability.mockResolvedValue([]);
    mocks.bookCarePackageAppointment.mockResolvedValue(undefined);
    mocks.bookFollowUpValuation.mockResolvedValue({
      appId: 91,
      appDate: null,
      appState: "pendiente",
      appKind: "valoracion",
      appType: "virtual",
      psychologistId: 7,
      carePackageId: null,
    });
  });

  afterEach(() => {
    cleanup();
    vi.clearAllMocks();
  });

  it("creates a pending package session without sending an appDate", async () => {
    const onBooked = vi.fn();
    render(
      <CarePackageBooking carePackage={carePackage} onBooked={onBooked} />,
    );

    const button = await screen.findByRole("button", {
      name: "Solicitar sesión pendiente por confirmar",
    });
    await act(async () => fireEvent.click(button));

    await waitFor(() => {
      expect(mocks.bookCarePackageAppointment).toHaveBeenCalledWith(17, {});
      expect(onBooked).toHaveBeenCalledWith(true);
    });
  });

  it("creates a pending follow-up valuation without sending an appDate", async () => {
    const onBooked = vi.fn();
    render(
      <CarePackageBooking
        carePackage={{ ...carePackage, state: "finalizado" }}
        followUpValuation
        onBooked={onBooked}
      />,
    );

    const button = await screen.findByRole("button", {
      name: "Solicitar valoración pendiente por confirmar",
    });
    await act(async () => fireEvent.click(button));

    await waitFor(() => {
      expect(mocks.bookFollowUpValuation).toHaveBeenCalledWith(17, {});
      expect(onBooked).toHaveBeenCalledWith(true);
    });
  });

  it("prevents a second pending session for the same package", async () => {
    render(
      <CarePackageBooking
        carePackage={carePackage}
        pendingSessions={1}
        onBooked={vi.fn()}
      />,
    );

    const button = await screen.findByRole("button", {
      name: "Solicitud pendiente existente",
    });
    expect(button.hasAttribute("disabled")).toBe(true);
  });
});
