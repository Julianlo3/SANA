import { ApiError } from "@/types/api-types";

/**
 * Converts appointment request business errors into guidance for the patient.
 * @param error Error returned by the appointment request API.
 * @param fallback Message used when the error has no API code.
 * @returns A user-facing message describing the request failure.
 */
export function appointmentRequestErrorMessage(
  error: unknown,
  fallback: string,
): string {
  if (!(error instanceof ApiError)) return fallback;

  const messages: Record<string, string> = {
    DEPENDENT_NOT_FOUND:
      "No encontramos este dependiente en tu cuenta. Actualiza la lista e inténtalo de nuevo.",
    DEPENDENT_MUST_BE_MINOR:
      "Solo puedes solicitar valoraciones para dependientes menores de edad.",
    DEPENDENT_SAME_DOCUMENT_AS_REQUESTER:
      "El documento del dependiente debe ser distinto al documento de tu cuenta.",
    DEPENDENT_BELONGS_TO_ANOTHER_REQUESTER:
      "Este dependiente ya está asociado a otra cuenta.",
    REQUESTER_PROFILE_INCOMPLETE:
      "Completa tu información personal antes de solicitar una valoración.",
    REQUESTER_MUST_BE_ADULT:
      "Debes ser mayor de edad para solicitar una valoración.",
    DEPENDENT_TERMS_NOT_ACCEPTED:
      "Debes aceptar el tratamiento de datos del dependiente para continuar.",
    SCHEDULE_SLOT_TAKEN:
      "Ese horario acaba de ser reservado. Selecciona otro horario disponible.",
    AVAILABILITY_EXISTS:
      "Ahora hay horarios disponibles. Actualizamos el calendario; selecciona una franja.",
    ACTIVE_CARE_PACKAGE_EXISTS:
      "Este paciente tiene un paquete activo. Agenda sus sesiones desde «Mis paquetes».",
    FOLLOW_UP_VALUATION_REQUIRED_WITH_TREATING_PSYCHOLOGIST:
      "La valoración de continuidad debe agendarse desde «Mis paquetes» con el psicólogo tratante.",
    SUGGESTED_CARE_PACKAGE_PENDING:
      "Hay una sugerencia de paquete pendiente de revisión por secretaría.",
    VALUATION_ALREADY_IN_PROGRESS:
      "Este paciente ya tiene una valoración en curso.",
    NEWER_CARE_PACKAGE_EXISTS:
      "Solicita la valoración desde el paquete finalizado más reciente.",
    DEPENDENT_ALREADY_REGISTERED:
      "Este dependiente ya está registrado en tu cuenta.",
  };

  return messages[error.code ?? ""] ?? error.message;
}
