import { beforeEach, describe, expect, it, vi } from "vitest";
import { ENDPOINTS } from "@/services/api/endpoints";
import { httpClient } from "@/services/api/http-client";
import { updateUser } from "@/features/users/services/users-service";

vi.mock("@/services/api/http-client", () => ({
  httpClient: {
    get: vi.fn(),
    post: vi.fn(),
    patch: vi.fn(),
    remove: vi.fn(),
  },
}));

const apiUser = {
  id: 12,
  fullName: "Ana Ejemplo",
  identityDocument: "12345678",
  phone: "3001234567",
  email: "ana@example.com",
  roles: [{ id: 1, name: "administrador", active: true }],
  status: "active" as const,
  lastLoginAt: null,
};

describe("users service", () => {
  beforeEach(() => vi.clearAllMocks());

  it("omits roles from updates unless a role change was requested", async () => {
    vi.mocked(httpClient.patch).mockResolvedValueOnce(apiUser);

    await updateUser(12, { fullName: "Ana Actualizada" });

    expect(httpClient.patch).toHaveBeenCalledWith(ENDPOINTS.user(12), {
      fullName: "Ana Actualizada",
      phone: undefined,
      professionalData: undefined,
    });
    expect(
      vi.mocked(httpClient.patch).mock.calls[0][1],
    ).not.toHaveProperty("roles");
  });

  it("keeps explicitly requested role changes for another account", async () => {
    vi.mocked(httpClient.patch).mockResolvedValueOnce(apiUser);

    await updateUser(12, {
      roles: [{ id: 2, isActive: false }],
    });

    expect(vi.mocked(httpClient.patch).mock.calls[0][1]).toHaveProperty(
      "roles",
      [{ roleId: 2, active: false }],
    );
  });
});
