"use client";

import { useCallback, useEffect, useState } from "react";
import { ApiError } from "@/types/api-types";
import { listMyDependents } from "../services/my-account-service";
import type { MyDependent } from "../types/my-account-types";

/**
 * Hook for managing the list of the user's dependents.
 * @returns Object containing the dependents list and loading state.
 */
export function useMyDependents() {
  const [dependents, setDependents] = useState<MyDependent[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [reloadKey, setReloadKey] = useState(0);

  useEffect(() => {
    const controller = new AbortController();

    listMyDependents(controller.signal)
      .then((result) => {
        if (controller.signal.aborted) return;
        setDependents(result);
        setLoadError(null);
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        setLoadError(
          error instanceof ApiError
            ? error.message
            : "No pudimos cargar tus dependientes. Intenta de nuevo.",
        );
      })
      .finally(() => {
        if (!controller.signal.aborted) setIsLoading(false);
      });

    return () => controller.abort();
  }, [reloadKey]);

  const reload = useCallback(() => {
    setIsLoading(true);
    setLoadError(null);
    setReloadKey((current) => current + 1);
  }, []);

  return { dependents, isLoading, loadError, reload };
}
