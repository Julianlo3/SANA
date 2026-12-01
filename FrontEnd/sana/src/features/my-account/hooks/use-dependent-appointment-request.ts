"use client";

import { useCallback, useMemo, useState } from "react";
import { getDepartmentFromResidenceZone } from "@/config/residence-zones";
import { useConsultantAvailability } from "@/features/consultation-requests/hooks/use-consultant-availability";
import { useGuardianRelationships } from "@/features/consultation-requests/hooks/use-guardian-relationships";
import { buildSlotDateTime } from "@/lib/date/slot-datetime";
import {
  validateAppointmentMode,
  validateAdultBirthDate,
  validateDataPolicy,
  validateDistinctIdentityDocuments,
  validateEmail,
  validateFullName,
  validateGender,
  validateIdentityDocument,
  validateMinorBirthDate,
  validateMinorIdentityDocument,
  validatePhone,
  validateRelationship,
} from "@/features/consultation-requests/validation/consultation-request-validation";
import type {
  AppointmentMode,
  ConsultantAvailabilitySlot,
  Gender,
} from "@/features/consultation-requests/types/consultation-request-types";
import { ApiError } from "@/types/api-types";
import {
  registerMyDependent,
  requestDependentAppointment,
} from "../services/my-account-service";
import { appointmentRequestErrorMessage } from "../lib/appointment-request-errors";
import type {
  MyDependent,
  OwnProfile,
  RegisterDependentPayload,
} from "../types/my-account-types";

/** Type for the mode of the dependent request */
export type DependentRequestMode = "existing" | "new";

/** Type for the registration values of a new dependent */
export type RegistrationValues = {
  name: string;
  identityDocument: string;
  birthdate: string;
  gender: Gender | "";
  relationshipId: number | "";
};

/** An empty registration object */
const EMPTY_REGISTRATION: RegistrationValues = {
  name: "",
  identityDocument: "",
  birthdate: "",
  gender: "",
  relationshipId: "",
};

/** Set of valid card types */
const CARD_TYPES = new Set(["CC", "TI", "CE"]);
/** Set of valid genders */
const GENDERS = new Set(["F", "M", "O", "P"]);

/**
 * Gets the list of missing profile data fields.
 * @param profile The user's profile
 * @returns List of missing fields
 */
function getMissingProfileData(profile: OwnProfile | null): string[] {
  if (!profile) return ["información del perfil"];

  const missing: string[] = [];
  if (validateFullName(profile.fullName)) missing.push("nombre completo");
  if (
    validateIdentityDocument(profile.identityDocument ?? "") ||
    !CARD_TYPES.has(profile.cardType ?? "")
  ) {
    missing.push("tipo y número de documento");
  }
  if (validatePhone(profile.phone ?? "")) missing.push("teléfono");
  if (
    validateAdultBirthDate(profile.birthdate?.slice(0, 10) ?? "")
  ) {
    missing.push("fecha de nacimiento (mayor de edad)");
  }
  if (
    !profile.gender ||
    validateGender(profile.gender) ||
    !GENDERS.has(profile.gender)
  ) {
    missing.push("género");
  }
  if (validateEmail(profile.email)) missing.push("correo válido");
  return missing;
}

export function getDependentBlockingMessage(
  dependent: MyDependent | null,
): string | null {
  if (!dependent || dependent.eligibility.canRequestValuation) return null;

  const messages: Record<string, string> = {
    DEPENDENT_MUST_BE_MINOR:
      "Solo puedes solicitar valoraciones para dependientes menores de edad.",
    ACTIVE_CARE_PACKAGE_EXISTS:
      "Este dependiente tiene un paquete activo. Agenda sus sesiones desde «Mis paquetes».",
    SUGGESTED_CARE_PACKAGE_PENDING:
      "Hay una sugerencia de paquete pendiente de revisión por secretaría.",
    FOLLOW_UP_VALUATION_REQUIRED_WITH_TREATING_PSYCHOLOGIST:
      "La valoración de continuidad debe agendarse desde «Mis paquetes» con el psicólogo tratante.",
    VALUATION_ALREADY_IN_PROGRESS:
      "Este dependiente ya tiene una valoración en curso.",
  };

  return (
    messages[dependent.eligibility.blockingReason ?? ""] ??
    "Este dependiente no puede solicitar una valoración en este momento."
  );
}

function hasRequestValidationErrors(
  hasFieldErrors: boolean,
  canSelectFirstSlot: boolean,
  canRequestWithoutSlot: boolean,
  hasSelectedSlot: boolean,
  hasAvailableSelectedSlot: boolean,
): boolean {
  return (
    hasFieldErrors ||
    (canSelectFirstSlot &&
      !canRequestWithoutSlot &&
      (!hasSelectedSlot || !hasAvailableSelectedSlot))
  );
}

function selectedSlotHasExpired(
  slot: ConsultantAvailabilitySlot | null,
): boolean {
  if (!slot) return false;
  return Date.parse(buildSlotDateTime(slot.date, slot.startTime)) <= Date.now();
}

/** Manages dependent registration, eligibility, and valuation requests. */
export function useDependentAppointmentRequest(
  profile: OwnProfile | null,
  dependents: readonly MyDependent[],
  initialMode: DependentRequestMode,
  initialDependentId: number | null,
  onDependentRegistered: () => void,
  onCreated: () => void,
) {
  const availability = useConsultantAvailability();
  const reloadConsultantAvailability = availability.reload;
  const relationshipCatalog = useGuardianRelationships();
  const [mode, setMode] = useState<DependentRequestMode>(initialMode);
  const [selectedDependentId, setSelectedDependentId] = useState<number | null>(
    initialDependentId ?? dependents[0]?.depId ?? null,
  );
  const [registeredDependent, setRegisteredDependent] =
    useState<MyDependent | null>(null);
  const [registration, setRegistration] =
    useState<RegistrationValues>(EMPTY_REGISTRATION);
  const [appointmentMode, setAppointmentMode] = useState<AppointmentMode | "">(
    "",
  );
  const [reason, setReason] = useState("");
  const [accepted, setAccepted] = useState(false);
  const [selectedSlot, setSelectedSlot] =
    useState<ConsultantAvailabilitySlot | null>(null);
  const [wasSubmitted, setWasSubmitted] = useState(false);
  const [isSaving, setIsSaving] = useState(false);
  const [submitError, setSubmitError] = useState<string | null>(null);
  const [registrationNotice, setRegistrationNotice] = useState<string | null>(
    null,
  );

  const availableDependents = useMemo(() => {
    if (
      !registeredDependent ||
      dependents.some((dependent) => dependent.depId === registeredDependent.depId)
    ) {
      return dependents;
    }
    return [...dependents, registeredDependent];
  }, [dependents, registeredDependent]);

  const selectedDependent =
    availableDependents.find(
      (dependent) => dependent.depId === selectedDependentId,
    ) ?? null;
  const missingProfileData = useMemo(
    () => getMissingProfileData(profile),
    [profile],
  );
  const residenceDepartment = getDepartmentFromResidenceZone(
    profile?.residenceZone ?? null,
  );
  const registrationErrors = useMemo(
    () => ({
      name: validateFullName(registration.name),
      identityDocument:
        validateMinorIdentityDocument(registration.identityDocument) ??
        validateDistinctIdentityDocuments(
          registration.identityDocument,
          profile?.identityDocument ?? "",
        ),
      birthdate: validateMinorBirthDate(registration.birthdate),
      gender: validateGender(registration.gender),
      relationshipId: validateRelationship(registration.relationshipId),
    }),
    [registration, profile?.identityDocument],
  );
  const hasAvailableSelectedSlot = Boolean(
    selectedSlot &&
      !availability.isLoading &&
      !availability.error &&
      availability
        .slotsForDay(selectedSlot.date)
        .some((slot) => slot.startTime === selectedSlot.startTime),
  );
  const canRequestWithoutSlot =
    selectedDependent?.eligibility.canSelectFirstSlot === true &&
    !availability.isLoading &&
    !availability.error &&
    availability.availableDays.size === 0;
  const requestErrors = useMemo(
    () => ({
      appType: validateAppointmentMode(appointmentMode, residenceDepartment),
      accepted: validateDataPolicy(accepted),
      appDate:
        wasSubmitted &&
        selectedDependent?.eligibility.canSelectFirstSlot &&
        !canRequestWithoutSlot &&
        !hasAvailableSelectedSlot
          ? "Selecciona un horario disponible para la valoración."
          : undefined,
    }),
    [
      appointmentMode,
      residenceDepartment,
      accepted,
      wasSubmitted,
      selectedDependent?.eligibility.canSelectFirstSlot,
      canRequestWithoutSlot,
      hasAvailableSelectedSlot,
    ],
  );

  const setRegistrationField = useCallback(
    <K extends keyof RegistrationValues>(
      field: K,
      value: RegistrationValues[K],
    ) => {
      setRegistration((current) => ({ ...current, [field]: value }));
    },
    [],
  );

  const changeMode = useCallback((nextMode: DependentRequestMode) => {
    setMode(nextMode);
    setWasSubmitted(false);
    setSubmitError(null);
    setRegistrationNotice(null);
  }, []);

  const reloadAvailability = useCallback(() => {
    setSelectedSlot(null);
    reloadConsultantAvailability();
  }, [reloadConsultantAvailability]);

  const registerDependent = useCallback(async () => {
    setWasSubmitted(true);
    setSubmitError(null);
    setRegistrationNotice(null);

    if (
      Object.values(registrationErrors).some(Boolean) ||
      relationshipCatalog.relationships.length === 0
    ) {
      if (relationshipCatalog.error) setSubmitError(relationshipCatalog.error);
      return;
    }

    if (typeof registration.relationshipId !== "number") return;
    const relationshipId = registration.relationshipId;
    if (
      typeof relationshipId !== "number" ||
      registration.gender === ""
    ) {
      return;
    }
    const payload: RegisterDependentPayload = {
      name: registration.name.trim(),
      identityDocument: registration.identityDocument.trim(),
      birthdate: registration.birthdate,
      gender: registration.gender,
      relationshipId,
    };

    setIsSaving(true);
    try {
      const created = await registerMyDependent(payload);
      setRegisteredDependent(created);
      setSelectedDependentId(created.depId);
      setMode("existing");
      setRegistration(EMPTY_REGISTRATION);
      setWasSubmitted(false);
      setRegistrationNotice(
        "Dependiente registrado. Revisa su elegibilidad y continúa con la solicitud.",
      );
      onDependentRegistered();
    } catch (error: unknown) {
      setSubmitError(
        appointmentRequestErrorMessage(
          error,
          error instanceof ApiError
            ? error.message
            : "No pudimos registrar al dependiente. Intenta de nuevo.",
        ),
      );
    } finally {
      setIsSaving(false);
    }
  }, [
    registration,
    registrationErrors,
    relationshipCatalog.relationships.length,
    relationshipCatalog.error,
    onDependentRegistered,
  ]);

  const submitRequest = useCallback(async () => {
    setWasSubmitted(true);
    setSubmitError(null);
    setRegistrationNotice(null);

    const blockedMessage = getDependentBlockingMessage(selectedDependent);
    if (!selectedDependent) {
      setSubmitError("Selecciona un dependiente para continuar.");
      return;
    }
    if (missingProfileData.length > 0) {
      setSubmitError(
        `Completa tus datos en «Editar mis datos»: ${missingProfileData.join(", ")}.`,
      );
      return;
    }
    if (blockedMessage) {
      setSubmitError(blockedMessage);
      return;
    }
    if (appointmentMode === "") return;
    if (
      hasRequestValidationErrors(
        Object.values(requestErrors).some(Boolean),
        selectedDependent.eligibility.canSelectFirstSlot,
        canRequestWithoutSlot,
        selectedSlot !== null,
        hasAvailableSelectedSlot,
      )
    ) {
      return;
    }

    if (selectedSlotHasExpired(selectedSlot)) {
      setSelectedSlot(null);
      return;
    }

    setIsSaving(true);
    try {
      await requestDependentAppointment(selectedDependent.depId, {
        appType: appointmentMode,
        ...(selectedDependent.eligibility.canSelectFirstSlot &&
        selectedSlot &&
        hasAvailableSelectedSlot
          ? {
              appDate: buildSlotDateTime(
                selectedSlot.date,
                selectedSlot.startTime,
              ),
            }
          : {}),
        ...(reason.trim() ? { appReason: reason.trim() } : {}),
        dependentTermsAccepted: true,
      });
      onCreated();
    } catch (error: unknown) {
      if (error instanceof ApiError && error.code === "AVAILABILITY_EXISTS") {
        reloadAvailability();
      }
      setSubmitError(
        appointmentRequestErrorMessage(
          error,
          error instanceof ApiError
            ? error.message
            : "No pudimos enviar la solicitud. Intenta de nuevo.",
        ),
      );
    } finally {
      setIsSaving(false);
    }
  }, [
    selectedDependent,
    missingProfileData,
    requestErrors,
    selectedSlot,
    hasAvailableSelectedSlot,
    canRequestWithoutSlot,
    appointmentMode,
    reason,
    onCreated,
    reloadAvailability,
  ]);

  return {
    mode,
    changeMode,
    dependents: availableDependents,
    selectedDependent,
    residenceDepartment,
    selectedDependentId,
    setSelectedDependentId,
    registration,
    setRegistrationField,
    registrationErrors:
      wasSubmitted && mode === "new"
        ? registrationErrors
        : {
            name: undefined,
            identityDocument: undefined,
            birthdate: undefined,
            gender: undefined,
            relationshipId: undefined,
          },
    relationships: relationshipCatalog.relationships.map((relationship) => ({
      value: relationship.relId,
      label: relationship.relDescription,
    })),
    isRelationshipsLoading: relationshipCatalog.isLoading,
    relationshipsError: relationshipCatalog.error,
    reloadRelationships: relationshipCatalog.reload,
    isAvailabilityLoading: availability.isLoading,
    availabilityError: availability.error,
    availableDays: availability.availableDays,
    slotsForDay: availability.slotsForDay,
    canRequestWithoutSlot,
    reloadAvailability,
    selectedSlot,
    setSelectedSlot,
    appointmentMode,
    setAppointmentMode,
    reason,
    setReason,
    accepted,
    setAccepted,
    requestErrors,
    missingProfileData,
    blockingMessage: getDependentBlockingMessage(selectedDependent),
    isSaving,
    submitError,
    registrationNotice,
    registerDependent,
    submitRequest,
  };
}
