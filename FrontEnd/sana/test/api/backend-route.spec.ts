import { afterEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  fetch: vi.fn(),
  getAccessToken: vi.fn(),
}));

vi.mock("@/lib/auth0", () => ({
  auth0: { getAccessToken: mocks.getAccessToken },
}));

import { GET, POST } from "../../src/app/api/backend/[...path]/route";

const routeContext = (path: string[]) => ({
  params: Promise.resolve({ path }),
});

describe("backend API route authentication forwarding", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.clearAllMocks();
  });

  it("does not forward the active session for public appointment requests", async () => {
    const body = JSON.stringify({
      patientType: "self",
      requesterName: "Consultante de prueba",
      requesterEmail: "consultante@example.com",
    });
    mocks.fetch.mockResolvedValue(
      new Response(JSON.stringify({ appId: 1 }), {
        status: 201,
        headers: { "Content-Type": "application/json" },
      }),
    );
    vi.stubGlobal("fetch", mocks.fetch);

    const response = await POST(
      new Request("https://sana.example.com/api/backend/appointments/request", {
        method: "POST",
        body,
        headers: { "Content-Type": "application/json" },
      }),
      routeContext(["appointments", "request"]),
    );

    const [, options] = mocks.fetch.mock.calls[0] ?? [];
    expect(response.status).toBe(201);
    expect(mocks.getAccessToken).not.toHaveBeenCalled();
    expect(options.headers).not.toHaveProperty("Authorization");
    expect(options.body).toBe(body);
  });

  it("continues forwarding the active session for authenticated routes", async () => {
    mocks.getAccessToken.mockResolvedValue({ token: "session-token" });
    mocks.fetch.mockResolvedValue(
      new Response("[]", {
        status: 200,
        headers: { "Content-Type": "application/json" },
      }),
    );
    vi.stubGlobal("fetch", mocks.fetch);

    await GET(
      new Request("https://sana.example.com/api/backend/appointments/mine"),
      routeContext(["appointments", "mine"]),
    );

    const [, options] = mocks.fetch.mock.calls[0] ?? [];
    expect(mocks.getAccessToken).toHaveBeenCalledOnce();
    expect(options.headers).toHaveProperty(
      "Authorization",
      "Bearer session-token",
    );
  });
});
