import { auth0 } from "./lib/auth0";

const LOGOUT_FALLBACK_PATHS = new Set([
  "/cuenta-pendiente",
  "/acceso-restringido",
]);

function getLogoutFallback(request: Request): URL {
  const requestUrl = new URL(request.url);
  const requestedReturnTo = requestUrl.searchParams.get("returnTo");
  if (!requestedReturnTo) return new URL("/", requestUrl.origin);

  try {
    const target = new URL(requestedReturnTo, requestUrl.origin);
    const configuredOrigin = new URL(
      process.env.APP_BASE_URL ?? requestUrl.origin,
    ).origin;
    const isTrustedOrigin =
      target.origin === requestUrl.origin ||
      target.origin === configuredOrigin;
    const isAllowedPath = LOGOUT_FALLBACK_PATHS.has(target.pathname);

    if (isTrustedOrigin && isAllowedPath && !target.search && !target.hash) {
      return new URL(target.pathname, requestUrl.origin);
    }
  } catch {
    // Ignore malformed return targets and fall back to the application root.
  }

  return new URL("/", requestUrl.origin);
}

async function handleAuthRequest(request: Request): Promise<Response> {
  const response = await auth0.middleware(request);
  const requestUrl = new URL(request.url);

  if (requestUrl.pathname !== "/auth/logout" || response.status < 500) {
    return response;
  }

  const fallback = new Response(null, {
    status: 303,
    headers: { Location: getLogoutFallback(request).href },
  });
  for (const cookie of response.headers.getSetCookie()) {
    fallback.headers.append("Set-Cookie", cookie);
  }
  return fallback;
}

/**
 * Proxies requests to the authentication middleware.
 * @param request The request to proxy.
 * @returns The response from the authentication middleware.
 */
export async function proxy(request: Request) {
  return handleAuthRequest(request);
}

/**
 * Middleware function to handle authentication and authorization.
 * @param request The request to handle.
 * @returns The response.
 */
export default async function middleware(request: Request) {
  return handleAuthRequest(request);
}

/**
 * Configuration for the middleware.
 */
export const config = {
  matcher: [
    "/((?!_next/static|_next/image|favicon.ico|sitemap.xml|robots.txt).*)",
  ],
};
