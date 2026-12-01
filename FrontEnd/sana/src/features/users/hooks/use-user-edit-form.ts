"use client";

import { useCallback, useEffect, useMemo, useState } from "react";
import { useRouter } from "next/navigation";
import { findRoleById, requiresProfessionalData } from "@/config/roles";
import { useForm } from "@/hooks/use-form";
import { ApiError } from "@/types/api-types";
import { getUserMutationErrorMessage } from "../lib/user-error-message";
import { getUserById, updateUser } from "../services/users-service";
import type {
  AssignedRole,
  UpdateUserPayload,
  User,
} from "../types/user-types";
import {
  validateUserEditForm,
  type UserFormValues,
} from "../validation/user-validation";

/**
 * Defines the editable form values type.
 */

export type EditableFormValues = UserFormValues & {
  /** Assigned roles that are currently inactive. */
  inactiveRoleIds: number[];
};

/**
 * Defines the empty values.
 */
const EMPTY_VALUES: EditableFormValues = {
  fullName: "",
  identityDocument: "",
  confirmIdentityDocument: "",
  email: "",
  confirmEmail: "",
  contactNumber: "",
  roleIds: [],
  inactiveRoleIds: [],
  licenseNumber: "",
  speciality: "",
};

/** User-facing field labels used in the change summary. */
const FIELD_LABELS: Record<string, string> = {
  fullName: "Nombre completo",
  contactNumber: "Número de contacto",
  roleIds: "Roles asignados",
  inactiveRoleIds: "Roles activos",
  licenseNumber: "Número de licencia",
  speciality: "Especialidad",
};

/**
 * Converts the value to form values.
 * @param user User data.
 * @returns Result of the operation.
 */
function toFormValues(user: User): EditableFormValues {
  const editableRoles = user.roles.filter((role) => findRoleById(role.id));

  return {
    fullName: user.fullName,
    identityDocument: user.identityDocument,
    confirmIdentityDocument: user.identityDocument,
    email: user.email,
    confirmEmail: user.email,
    contactNumber: user.contactNumber,
    roleIds: editableRoles.map((role) => role.id),
    inactiveRoleIds: editableRoles
      .filter((role) => !role.isActive)
      .map((role) => role.id),
    licenseNumber: user.professionalData?.licenseNumber ?? "",
    speciality: user.professionalData?.speciality ?? "",
  };
}

/**
 * Manages user editing state and submission.
 * Fields remain locked until the editor explicitly enables changes, preventing
 * accidental updates while reviewing an account.
 * @param userId Resource identifier.
 */
export function useUserEditForm(userId: number, actorPersonId: number) {
  const router = useRouter();

  const [user, setUser] = useState<User | null>(null);
  const isEditingOwnAccount = user?.id === actorPersonId;
  const [isLoading, setIsLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [isEditingEnabled, setIsEditingEnabled] = useState(false);
  const [isSaving, setIsSaving] = useState(false);
  const [submitError, setSubmitError] = useState<string | null>(null);
  const [wasSaved, setWasSaved] = useState(false);

  const initialValues = useMemo(
    () => (user ? toFormValues(user) : EMPTY_VALUES),
    [user],
  );

  const form = useForm<EditableFormValues>({
    initialValues,
    validate: validateUserEditForm,
  });

  const { reset, values, setValue, submit, changedFields } = form;

  useEffect(() => {
    const controller = new AbortController();

    getUserById(userId, controller.signal)
      .then((found) => {
        if (controller.signal.aborted) return;
        setUser(found);
        if (found) reset(toFormValues(found));
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        setLoadError(
          error instanceof ApiError
            ? error.message
            : "No pudimos cargar la información del usuario.",
        );
      })
      .finally(() => {
        if (!controller.signal.aborted) setIsLoading(false);
      });

    return () => controller.abort();
  }, [userId, reset]);

  const toggleEditing = useCallback(
    (enabled: boolean) => {
      setIsEditingEnabled(enabled);
      setWasSaved(false);
      setSubmitError(null);
      // Restore initial values when editing is disabled.
      if (!enabled) reset(initialValues);
    },
    [initialValues, reset],
  );

  const toggleRole = useCallback(
    (roleId: number) => {
      if (isEditingOwnAccount) return;

      const isAssigned = values.roleIds.includes(roleId);

      setValue(
        "roleIds",
        isAssigned
          ? values.roleIds.filter((id) => id !== roleId)
          : [...values.roleIds, roleId],
      );

      if (isAssigned) {
        setValue(
          "inactiveRoleIds",
          values.inactiveRoleIds.filter((id) => id !== roleId),
        );
      }

      setWasSaved(false);
    },
    [isEditingOwnAccount, values.roleIds, values.inactiveRoleIds, setValue],
  );

  const toggleRoleActive = useCallback(
    (roleId: number) => {
      if (isEditingOwnAccount) return;

      const isInactive = values.inactiveRoleIds.includes(roleId);

      setValue(
        "inactiveRoleIds",
        isInactive
          ? values.inactiveRoleIds.filter((id) => id !== roleId)
          : [...values.inactiveRoleIds, roleId],
      );

      setWasSaved(false);
    },
    [isEditingOwnAccount, values.inactiveRoleIds, setValue],
  );

  const needsProfessionalData = requiresProfessionalData(values.roleIds);

  const changedFieldLabels = useMemo(
    () =>
      changedFields
        .filter(
          (field) =>
            !isEditingOwnAccount ||
            (field !== "roleIds" && field !== "inactiveRoleIds"),
        )
        .map((field) => FIELD_LABELS[field as string])
        .filter(Boolean),
    [changedFields, isEditingOwnAccount],
  );

  const save = useCallback(async () => {
    if (!user) return;

    const submitted = submit();
    if (!submitted) return;

    const editableChangedFields = changedFields.filter(
      (field) =>
        !isEditingOwnAccount ||
        (field !== "roleIds" && field !== "inactiveRoleIds"),
    );
    if (editableChangedFields.length === 0) {
      setSubmitError("No cambiaste ningún dato todavía.");
      return;
    }

    setIsSaving(true);
    setSubmitError(null);

    // Include only fields whose values changed.
    const payload: UpdateUserPayload = {};
    const changed = new Set(editableChangedFields as string[]);

    if (changed.has("fullName")) payload.fullName = submitted.fullName.trim();
    if (changed.has("contactNumber")) {
      payload.contactNumber = submitted.contactNumber.trim();
    }
    if (
      !isEditingOwnAccount &&
      (changed.has("roleIds") || changed.has("inactiveRoleIds"))
    ) {
      payload.roles = submitted.roleIds.map<AssignedRole>((id) => ({
        id,
        isActive: !submitted.inactiveRoleIds.includes(id),
      }));
    }
    if (
      needsProfessionalData &&
      (changed.has("licenseNumber") || changed.has("speciality"))
    ) {
      payload.professionalData = {
        licenseNumber: submitted.licenseNumber.trim(),
        speciality: submitted.speciality.trim(),
      };
    }

    try {
      const updated = await updateUser(user.id, payload);

      setUser(updated);
      reset(toFormValues(updated));
      setIsEditingEnabled(false);
      setWasSaved(true);
    } catch (error: unknown) {
      setSubmitError(
        getUserMutationErrorMessage(error, "No pudimos guardar los cambios."),
      );
    } finally {
      setIsSaving(false);
    }
  }, [
    submit,
    changedFields,
    isEditingOwnAccount,
    needsProfessionalData,
    reset,
    user,
  ]);

  return {
    ...form,
    user,
    isEditingOwnAccount,
    isLoading,
    loadError,
    isEditingEnabled,
    toggleEditing,
    toggleRole,
    toggleRoleActive,
    needsProfessionalData,
    changedFieldLabels,
    isSaving,
    submitError,
    wasSaved,
    save,
    cancel: () => router.push("/usuarios"),
  };
}
