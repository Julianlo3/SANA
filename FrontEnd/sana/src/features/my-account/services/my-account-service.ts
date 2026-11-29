import { httpClient } from "@/services/api/http-client";
import type {
  MyRequest,
  MyDependent,
  RegisterDependentPayload,
  DependentAppointmentRequestPayload,
  DependentAppointmentRequestReceipt,
  OwnProfile,
  UpdateOwnProfilePayload,
} from "../types/my-account-types";
import { ENDPOINTS } from "@/services/api/endpoints";

/**
 * Retrieves own profile.
 * @param signal Optional. Request cancellation signal.
 * @returns A promise resolving to the operation result.
 */

export async function getOwnProfile(signal?: AbortSignal): Promise<OwnProfile> {
  return httpClient.get<OwnProfile>("/users/me", signal);
}

/**
 * Updates the signed-in user's profile; email and identity document are immutable.
 * @param payload Data submitted to the operation.
 */
export async function updateOwnProfile(
  payload: UpdateOwnProfilePayload,
): Promise<void> {
  await httpClient.patch<unknown>("/users/me", payload);
}

/**
 * Lists my requests.
 * @param signal Optional. Request cancellation signal.
 * @returns A promise resolving to the operation result.
 */
export async function listMyRequests(signal?: AbortSignal): Promise<MyRequest[]> {
  return httpClient.get<MyRequest[]>("/appointments/my-requests", signal);
}

/**
 * Lists my dependents.
 * @param signal Optional. Request cancellation signal.
 * @returns A promise resolving to the operation result.
 */
export async function listMyDependents(
  signal?: AbortSignal,
): Promise<MyDependent[]> {
  return httpClient.get<MyDependent[]>(ENDPOINTS.myDependents, signal);
}

/**
 * Registers a dependent under the signed-in consultant's account.
 * @param payload Data for registering the dependent.
 * @returns A promise resolving to the operation result.
 */
export async function registerMyDependent(
  payload: RegisterDependentPayload,
): Promise<MyDependent> {
  return httpClient.post<MyDependent>(ENDPOINTS.myDependents, payload);
}

/**
 * Requests a valuation for one of the signed-in consultant's dependents.
 * @param dependentId The ID of the dependent.
 * @param payload The appointment request payload.
 * @returns A promise resolving to the operation result.
 */
export async function requestDependentAppointment(
  dependentId: number,
  payload: DependentAppointmentRequestPayload,
): Promise<DependentAppointmentRequestReceipt> {
  return httpClient.post<DependentAppointmentRequestReceipt>(
    ENDPOINTS.myDependentRequest(dependentId),
    payload,
  );
}

/**
 * Withdraws a pending or assigned request, or cancels a confirmed appointment.
 * The backend applies the action allowed for the appointment state and account.
 * @param appId Resource identifier.
 */
export async function cancelMyRequest(appId: number): Promise<void> {
  await httpClient.patch<unknown>(`/appointments/${appId}/cancel`, {});
}