// @vitest-environment jsdom

import type { ImgHTMLAttributes } from "react";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import DonationCallout from "@/features/content/components/donation-callout";

vi.mock("next/image", () => ({
  default: (props: ImgHTMLAttributes<HTMLImageElement> & { fill?: boolean }) => {
    const imageProps = { ...props };
    delete imageProps.fill;
    // eslint-disable-next-line @next/next/no-img-element
    return <img {...imageProps} alt={props.alt ?? ""} />;
  },
}));

afterEach(cleanup);

const PARAGRAPHS = [
  "Cada gesto de solidaridad, por pequeño que parezca, tiene el poder de generar grandes cambios. Con tu apoyo llevamos esperanza, oportunidades y sonrisas a nuestros niños, niñas y adolescentes.",
  "¡Súmate a esta causa! Juntos podemos dejar huellas de amor que perduren para siempre.",
];

describe("DonationCallout", () => {
  it("muestra el título y el texto resumido de la invitación a donar", () => {
    render(<DonationCallout />);

    expect(
      screen.getByRole("heading", { level: 2, name: "Tu aporte transforma vidas" }),
    ).toBeTruthy();
    for (const paragraph of PARAGRAPHS) {
      expect(screen.getByText(paragraph)).toBeTruthy();
    }
  });

  it("ya no muestra el texto pendiente anterior", () => {
    render(<DonationCallout />);

    expect(screen.queryByText(/Texto pendiente/i)).toBeNull();
  });

  it("mantiene el enlace hacia la página de donaciones", () => {
    render(<DonationCallout />);

    expect(
      screen.getByRole("link", { name: "Quiero donar" }).getAttribute("href"),
    ).toBe("/donaciones");
  });
});
