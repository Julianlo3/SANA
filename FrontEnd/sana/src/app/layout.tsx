import type { Metadata } from "next";
import type { ReactNode } from "react";
import { Suspense } from "react";
import { Montserrat } from "next/font/google";
import { Auth0Provider } from "@auth0/nextjs-auth0/client";
import { auth0 } from "@/lib/auth0";
import GlobalLoadingIndicator from "@/components/feedback/global-loading-indicator";
import LoadingScreen from "@/components/feedback/loading-screen";
import "@/styles/globals.css";

/*
  Montserrat en toda la aplicación, como indica el manual de marca:
  ExtraBold (800) para títulos y destacados, Regular (400) para el cuerpo.
*/
/**
 * Defines the montserrat.
 */
const montserrat = Montserrat({
  variable: "--font-brand",
  subsets: ["latin"],
  weight: ["400", "500", "600", "700", "800"],
});

/**
 * Defines page metadata.
 */
export const metadata: Metadata = {
  title: "SANA — Fundación Dejando Huellas Felices",
  description: "Plataforma de gestión de la fundación",
};

/**
 * Renders the root layout page.
 * @param props Component properties.
 * @returns Rendered component.
 */
async function AuthenticatedApplication({
  children,
}: {
  readonly children: ReactNode;
}) {
  const session = await auth0.getSession();

  return (
    <Auth0Provider user={session?.user}>
      <GlobalLoadingIndicator />
      {children}
    </Auth0Provider>
  );
}

export default function RootLayout({
  children,
}: {
  readonly children: ReactNode;
}) {
  return (
    <html lang="es" className={`${montserrat.variable} h-full antialiased`}>
      <body className="min-h-full flex flex-col bg-background text-text">
        <Suspense fallback={<LoadingScreen label="Cargando aplicación..." />}>
          <AuthenticatedApplication>{children}</AuthenticatedApplication>
        </Suspense>
      </body>
    </html>
  );
}