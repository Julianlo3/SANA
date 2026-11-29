import type { Metadata } from "next";
import MyRequestsSection from "@/features/my-account/components/my-requests-section";
import MyDependentsSection from "@/features/my-account/components/my-dependents-section";
import MyCarePackagesSection from "@/features/care-packages/components/my-care-packages-section";

/**
 * Defines page metadata.
 */
export const metadata: Metadata = {
  title: "Mis citas personales | SANA",
};

/**
 * Page for viewing the authenticated user's appointments.
 * Accessible to any staff member who also has a consultant role.
 * Displays only the user's personal appointments.
 * @returns The user's appointments page.
 */
export default function StaffMyAppointmentsPage() {
  return (
    <div className="space-y-10">
      <MyRequestsSection />
      <MyDependentsSection />
      <MyCarePackagesSection />
    </div>
  );
}
