import { ApiError } from "@/types/api-types";

const OWN_ROLE_MODIFICATION_MESSAGE =
  "Por seguridad, otro administrador debe gestionar los roles de tu propia cuenta.";

/**
 * Converts a user-management error into its user-facing message.
 * @param error Error returned by the attempted operation.
 * @param fallback Message used for unexpected errors.
 * @returns A specific API error message or the supplied fallback.
 */
export function getUserMutationErrorMessage(
  error: unknown,
  fallback: string,
): string {
  if (!(error instanceof ApiError)) return fallback;
  if (error.code === "ADMIN_CANNOT_MODIFY_OWN_ROLES") {
    return OWN_ROLE_MODIFICATION_MESSAGE;
  }
  return error.message;
}
