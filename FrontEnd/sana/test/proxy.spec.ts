import { afterEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  middleware: vi.fn<(request: Request) => Promise<Response>>(),
}));

vi.mock("../src/lib/auth0", () => ({
  auth0: { middleware: mocks.middleware },
}));

import { proxy } from "../src/proxy";

describe("Auth0 logout fallback", () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it("redirects to the local status page and preserves cleared session cookies on logout failure", async () => {
    mocks.middleware.mockResolvedValue(
      new Response("An error occurred while trying to initiate the logout request.", {
        status: 500,
        headers: {
          "Set-Cookie": "appSession=; Path=/; Max-Age=0; HttpOnly",
        },
      }),
    );

    const response = await proxy(
      new Request(
        "https://sana.example.com/auth/logout?returnTo=https%3A%2F%2Fsana.example.com%2Fcuenta-pendiente",
      ),
    );

    expect(response.status).toBe(303);
    expect(response.headers.get("location")).toBe(
      "https://sana.example.com/cuenta-pendiente",
    );
    expect(response.headers.getSetCookie()).toContain(
      "appSession=; Path=/; Max-Age=0; HttpOnly",
    );
  });

  it("does not override a successful Auth0 logout response", async () => {
    const logoutResponse = Response.redirect(
      "https://tenant.example.com/v2/logout",
      302,
    );
    mocks.middleware.mockResolvedValue(logoutResponse);

    const response = await proxy(
      new Request(
        "https://sana.example.com/auth/logout?returnTo=https%3A%2F%2Fsana.example.com%2F",
      ),
    );

    expect(response).toBe(logoutResponse);
  });

  it("does not allow an external return target in the failure fallback", async () => {
    mocks.middleware.mockResolvedValue(
      new Response("logout failed", { status: 500 }),
    );

    const response = await proxy(
      new Request(
        "https://sana.example.com/auth/logout?returnTo=https%3A%2F%2Fevil.example",
      ),
    );

    expect(response.headers.get("location")).toBe("https://sana.example.com/");
  });
});
