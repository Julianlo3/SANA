import { describe, expect, it } from "vitest";
import { ApiError } from "@/types/api-types";
import { getUserMutationErrorMessage } from "@/features/users/lib/user-error-message";

describe("user mutation error messages", () => {
  it("explains that another administrator must manage self roles", () => {
    const error = new ApiError(
      "Backend message",
      403,
      {},
      "ADMIN_CANNOT_MODIFY_OWN_ROLES",
    );

    expect(getUserMutationErrorMessage(error, "Fallback")).toBe(
      "Por seguridad, otro administrador debe gestionar los roles de tu propia cuenta.",
    );
  });

  it("preserves other API messages and uses the fallback for unexpected errors", () => {
    expect(
      getUserMutationErrorMessage(
        new ApiError("Permiso denegado.", 403),
        "Fallback",
      ),
    ).toBe("Permiso denegado.");
    expect(getUserMutationErrorMessage(new Error("failure"), "Fallback")).toBe(
      "Fallback",
    );
  });
});
