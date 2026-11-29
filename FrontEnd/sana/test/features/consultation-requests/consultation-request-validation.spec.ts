import { describe, expect, it } from "vitest";
import { getDepartmentFromResidenceZone } from "../../../src/config/residence-zones";
import {
  validateDistinctIdentityDocuments,
  validateAppointmentMode,
  validateGuardianRequest,
  type RequestFormValues,
} from "../../../src/features/consultation-requests/validation/consultation-request-validation";

describe("public appointment mode validation", () => {
  it("allows in-person appointments for Huila residents", () => {
    expect(validateAppointmentMode("presencial", "Huila")).toBeUndefined();
  });

  describe("dependent identity validation", () => {
    it("rejects a dependent document matching the guardian document", () => {
      expect(validateDistinctIdentityDocuments("12345678", "12345678")).toContain(
        "distinto",
      );
    });

    it("allows different dependent and guardian documents", () => {
      expect(validateDistinctIdentityDocuments("12345678", "87654321")).toBe(
        undefined,
      );
    });

    it("reports matching documents on the public guardian form", () => {
      const values: RequestFormValues = {
        fullName: "Ana Ejemplo",
        documentType: "CC",
        identityDocument: "12345678",
        confirmIdentityDocument: "12345678",
        birthDate: "1990-01-01",
        gender: "F",
        email: "ana@example.com",
        confirmEmail: "ana@example.com",
        phone: "3001234567",
        appType: "virtual",
        relationship: 1,
        minorFullName: "Lucía Ejemplo",
        minorBirthDate: "2015-04-04",
        minorGender: "F",
        minorIdentityDocument: "12345678",
        confirmMinorIdentityDocument: "12345678",
        department: "",
        municipality: "",
        consultationReason: "",
        vulnerablePopulation: "",
        hasAcceptedDataPolicy: false,
        hasAcceptedGuardianDataPolicy: false,
        hasAcceptedMinorDataPolicy: false,
        appDate: "2099-01-05T14:00:00-05:00",
      };

      expect(validateGuardianRequest(values).minorIdentityDocument).toContain(
        "distinto",
      );
    });
  });

  it("allows Huila department names regardless of case and surrounding spaces", () => {
    expect(validateAppointmentMode("presencial", "  HUILA ")).toBeUndefined();
  });

  it("preserves in-person mode when no department rule is supplied", () => {
    expect(validateAppointmentMode("presencial")).toBeUndefined();
  });

  it("rejects in-person appointments outside Huila", () => {
    expect(validateAppointmentMode("presencial", "Tolima")).toContain(
      "solo está disponible",
    );
  });

  it("rejects in-person appointments when no department is selected", () => {
    expect(validateAppointmentMode("presencial", "")).toContain(
      "solo está disponible",
    );
  });

  it("allows virtual appointments outside Huila", () => {
    expect(validateAppointmentMode("virtual", "Tolima")).toBeUndefined();
  });
});

describe("account residence-based appointment mode validation", () => {
  it("extracts Huila from the stored municipality and department", () => {
    const department = getDepartmentFromResidenceZone("Neiva, Huila");

    expect(department).toBe("Huila");
    expect(validateAppointmentMode("presencial", department)).toBeUndefined();
  });

  it("rejects in-person appointments when the stored residence is outside Huila", () => {
    const department = getDepartmentFromResidenceZone("Ibagué, Tolima");

    expect(validateAppointmentMode("presencial", department)).toContain(
      "solo está disponible",
    );
  });

  it("does not allow in-person appointments when the profile has no department", () => {
    const department = getDepartmentFromResidenceZone(null);

    expect(validateAppointmentMode("presencial", department)).toContain(
      "solo está disponible",
    );
  });
});
