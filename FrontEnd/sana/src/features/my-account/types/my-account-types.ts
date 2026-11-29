import type {
  AppointmentMode,
  AppointmentKind,
  AppointmentState,
  PatientType,
} from "@/features/appointments/types/appointment-types";
import type { Gender } from "@/features/consultation-requests/types/consultation-request-types";

/**
 * Type response for GET /users/me.
 */
export type OwnProfile = {
  fullName: string;
  cardType: string | null;
  identityDocument: string | null;
  email: string;
  phone: string | null;
  birthdate: string | null;
  gender: string | null;
  residenceZone: string | null;
  vulnerabilities: string[] | null;
  canEditConsultantFields: boolean;
};

/**
 * Type for updating the current user's profile.
 * Email and document cannot be updated.
 */
export type UpdateOwnProfilePayload = {
  fullName: string;
  phone: string;
  birthdate?: string | null;
  gender?: Gender | null;
  residenceZone?: string | null;
};

/**
 * Type for GET /appointments/my-requests.
 */
export type MyRequest = {
  appId: number;
  appState: AppointmentState;
  /** Distinguishes initial assessments from package sessions. */
  appKind: AppointmentKind;
  /** Linked package identifier, or null for an assessment. */
  carePackageId: number | null;
  appType: AppointmentMode;
  appDate: string | null;
  appDuration: number | null;
  appCreatedAt: string;
  patientType: PatientType;
  patientName: string;
  patientDependentId?: number | null;
  psychologistName: string | null;
  referredToPsychologistId?: number | null;
};

/** Eligibility details returned for a registered dependent. */
export type DependentEligibility = {
  isMinor: boolean;
  hasPriorAppointments: boolean;
  hasOpenValuation: boolean;
  carePackageState: "activo" | "sugerido" | "finalizado" | null;
  canRequestValuation: boolean;
  canSelectFirstSlot: boolean;
  blockingReason:
    | "DEPENDENT_MUST_BE_MINOR"
    | "ACTIVE_CARE_PACKAGE_EXISTS"
    | "SUGGESTED_CARE_PACKAGE_PENDING"
    | "FOLLOW_UP_VALUATION_REQUIRED_WITH_TREATING_PSYCHOLOGIST"
    | "VALUATION_ALREADY_IN_PROGRESS"
    | null;
};

/** Registered dependent returned by the consultant account endpoints. */
export type MyDependent = {
  depId: number;
  name: string;
  identityDocument: string;
  birthdate: string;
  gender: Gender | null;
  relationshipId: number | null;
  relationshipDescription: string | null;
  assignedAt: string;
  eligibility: DependentEligibility;
};

/** Payload for registering a dependent under the signed-in consultant. */
export type RegisterDependentPayload = {
  name: string;
  identityDocument: string;
  birthdate: string;
  gender: Gender;
  relationshipId: number;
};

/** Payload for requesting a valuation for a registered dependent. */
export type DependentAppointmentRequestPayload = {
  appType: "presencial" | "virtual";
  appDate?: string;
  appReason?: string;
  dependentTermsAccepted: true;
};

/** Result returned after creating a dependent appointment request. */
export type DependentAppointmentRequestReceipt = {
  appId: number;
  message: string;
};