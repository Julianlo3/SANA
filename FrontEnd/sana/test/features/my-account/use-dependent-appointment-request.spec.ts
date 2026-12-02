// @vitest-environment jsdom

import { act, cleanup, renderHook, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { ConsultantAvailabilitySlot } from "@/features/consultation-requests/types/consultation-request-types";
import type {
  MyDependent,
  OwnProfile,
} from "@/features/my-account/types/my-account-types";
import { useDependentAppointmentRequest } from "@/features/my-account/hooks/use-dependent-appointment-request";

const mocks = vi.hoisted(() => ({
  fetchConsultantAvailability: vi.fn(),
  listGuardianRelationships: vi.fn(),
  registerMyDependent: vi.fn(),
  requestDependentAppointment: vi.fn(),
}));

vi.mock("@/features/consultation-requests/services/consultation-requests-service", () => ({
  fetchConsultantAvailability: mocks.fetchConsultantAvailability,
  listGuardianRelationships: mocks.listGuardianRelationships,
}));

vi.mock("@/features/my-account/services/my-account-service", () => ({
  registerMyDependent: mocks.registerMyDependent,
  requestDependentAppointment: mocks.requestDependentAppointment,
}));

const profile: OwnProfile = {
  fullName: "Ana Ejemplo",
  cardType: "CC",
  identityDocument: "12345678",
  email: "ana@example.com",
  phone: "3001234567",
  birthdate: "1990-01-01",
  gender: "F",
  residenceZone: "Neiva, Huila",
  vulnerabilities: null,
  canEditConsultantFields: true,
};

const slot: ConsultantAvailabilitySlot = {
  date: "2099-01-05",
  startTime: "14:00:00",
  endTime: "15:00:00",
};

function createDependent(canSelectFirstSlot: boolean): MyDependent {
  return {
    depId: 31,
    name: "Lucía Ejemplo",
    identityDocument: "98765432",
    birthdate: "2015-04-04",
    gender: "F",
    relationshipId: 1,
    relationshipDescription: "Madre",
    assignedAt: "2026-01-01T10:00:00.000Z",
    eligibility: {
      isMinor: true,
      hasPriorAppointments: !canSelectFirstSlot,
      hasOpenValuation: false,
      carePackageState: null,
      canRequestValuation: true,
      canSelectFirstSlot,
      blockingReason: null,
    },
  };
}

describe("dependent appointment request", () => {
  beforeEach(() => {
    mocks.fetchConsultantAvailability.mockResolvedValue([slot]);
    mocks.listGuardianRelationships.mockResolvedValue([
      { relId: 1, relDescription: "Madre" },
    ]);
    mocks.registerMyDependent.mockResolvedValue(createDependent(true));
    mocks.requestDependentAppointment.mockResolvedValue({
      appId: 5,
      message: "Created",
    });
  });

  afterEach(() => {
    cleanup();
    vi.clearAllMocks();
  });

  it("omits appDate for dependents who do not need a first-slot selection", async () => {
    const dependent = createDependent(false);
    const { result } = renderHook(() =>
      useDependentAppointmentRequest(
        profile,
        [dependent],
        "existing",
        dependent.depId,
        vi.fn(),
        vi.fn(),
      ),
    );
    await waitFor(() => expect(result.current.isAvailabilityLoading).toBe(false));

    act(() => {
      result.current.setAppointmentMode("virtual");
      result.current.setAccepted(true);
    });
    await act(async () => {
      await result.current.submitRequest();
    });

    expect(mocks.requestDependentAppointment).toHaveBeenCalledWith(
      dependent.depId,
      {
        appType: "virtual",
        dependentTermsAccepted: true,
      },
    );
  });

  it("registers a dependent and uses backend eligibility for its first request", async () => {
    const registered = createDependent(true);
    const onRegistered = vi.fn();
    const { result } = renderHook(() =>
      useDependentAppointmentRequest(
        profile,
        [],
        "new",
        null,
        onRegistered,
        vi.fn(),
      ),
    );
    await waitFor(() =>
      expect(result.current.isRelationshipsLoading).toBe(false),
    );

    act(() => {
      result.current.setRegistrationField("name", "Lucía Ejemplo");
      result.current.setRegistrationField("identityDocument", "98765432");
      result.current.setRegistrationField("birthdate", "2015-04-04");
      result.current.setRegistrationField("gender", "F");
      result.current.setRegistrationField("relationshipId", 1);
    });
    await act(async () => {
      await result.current.registerDependent();
    });

    expect(mocks.registerMyDependent).toHaveBeenCalledWith({
      name: "Lucía Ejemplo",
      identityDocument: "98765432",
      birthdate: "2015-04-04",
      gender: "F",
      relationshipId: 1,
    });
    expect(result.current.selectedDependent?.depId).toBe(registered.depId);
    expect(result.current.mode).toBe("existing");
    expect(onRegistered).toHaveBeenCalledOnce();

    act(() => {
      result.current.setAppointmentMode("virtual");
      result.current.setAccepted(true);
      result.current.setSelectedSlot(slot);
    });
    await act(async () => {
      await result.current.submitRequest();
    });

    expect(mocks.requestDependentAppointment).toHaveBeenCalledWith(
      registered.depId,
      {
        appType: "virtual",
        appDate: "2099-01-05T14:00:00-05:00",
        dependentTermsAccepted: true,
      },
    );
  });

  it("allows a first valuation request to remain pending when no slots are available", async () => {
    mocks.fetchConsultantAvailability.mockResolvedValueOnce([]);
    const dependent = createDependent(true);
    const { result } = renderHook(() =>
      useDependentAppointmentRequest(
        profile,
        [dependent],
        "existing",
        dependent.depId,
        vi.fn(),
        vi.fn(),
      ),
    );
    await waitFor(() => expect(result.current.isAvailabilityLoading).toBe(false));

    expect(result.current.canRequestWithoutSlot).toBe(true);
    act(() => {
      result.current.setAppointmentMode("virtual");
      result.current.setAccepted(true);
    });
    await act(async () => {
      await result.current.submitRequest();
    });

    expect(mocks.requestDependentAppointment).toHaveBeenCalledWith(
      dependent.depId,
      {
        appType: "virtual",
        dependentTermsAccepted: true,
      },
    );
  });
});
