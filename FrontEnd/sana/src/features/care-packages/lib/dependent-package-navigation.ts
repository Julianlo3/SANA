/** Event name for opening a dependent care package */
export const OPEN_DEPENDENT_CARE_PACKAGE_EVENT =
  "sana:open-dependent-care-package";

/** Props for the dependent care package navigation */
export type DependentCarePackageNavigation = {
  dependentId: number;
  dependentName: string;
  bookingMode: "active" | "follow-up";
};

/**
 * Opens the care package for a dependent.
 * @param dependent the dependent for whom to open the care package
 */
export function openDependentCarePackage(
  dependent: DependentCarePackageNavigation,
) {
  window.dispatchEvent(
    new CustomEvent<DependentCarePackageNavigation>(
      OPEN_DEPENDENT_CARE_PACKAGE_EVENT,
      { detail: dependent },
    ),
  );
}
