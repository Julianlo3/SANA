import { beforeEach, describe, expect, it, vi } from "vitest";
import { ENDPOINTS } from "@/services/api/endpoints";
import { httpClient } from "@/services/api/http-client";
import { markAppointmentNoShow } from "@/features/my-appointments/services/my-appointments-service";

vi.mock("@/services/api/http-client", () => ({
  httpClient: {
    get: vi.fn(),
    patch: vi.fn(),
  },
}));

describe("my appointments service", () => {
  beforeEach(() => vi.clearAllMocks());

  it("marks an appointment as a no-show through the psychologist endpoint", async () => {
    vi.mocked(httpClient.patch).mockResolvedValueOnce(undefined);

    await expect(markAppointmentNoShow(42)).resolves.toBeUndefined();
    expect(httpClient.patch).toHaveBeenCalledWith(
      ENDPOINTS.appointmentNoShow(42),
      {},
    );
  });
});
