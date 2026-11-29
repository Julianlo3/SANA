"use client";

import { useCallback, useEffect, useState } from "react";
import { ApiError } from "@/types/api-types";
import { listGuardianRelationships } from "../services/consultation-requests-service";
import type { GuardianRelationship } from "../types/consultation-request-types";

/** Loads the relationship catalog and exposes a retry handler. */
export function useGuardianRelationships(enabled = true) {
  const [relationships, setRelationships] = useState<GuardianRelationship[]>(
    [],
  );
  const [isLoading, setIsLoading] = useState(enabled);
  const [error, setError] = useState<string | null>(null);
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    if (!enabled) return;

    const controller = new AbortController();

    listGuardianRelationships(controller.signal)
      .then((result) => {
        if (controller.signal.aborted) return;
        setRelationships(result);
        setError(null);
      })
      .catch((cause: unknown) => {
        if (controller.signal.aborted) return;
        setError(
          cause instanceof ApiError
            ? cause.message
            : "No pudimos cargar los parentescos. Intenta de nuevo.",
        );
      })
      .finally(() => {
        if (!controller.signal.aborted) setIsLoading(false);
      });

    return () => controller.abort();
  }, [enabled, reloadKey]);

  const reload = useCallback(() => {
    setIsLoading(true);
    setError(null);
    setReloadKey((current) => current + 1);
  }, []);

  return { relationships, isLoading, error, reload };
}
