// @vitest-environment jsdom

import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import HeroBand from "@/features/content/components/hero-band";

afterEach(cleanup);

describe("HeroBand", () => {
  it("muestra el título del banner con el texto nuevo", () => {
    render(<HeroBand />);

    expect(
      screen.getByRole("heading", {
        level: 1,
        name: "Únete a quienes ayudan a transformar la vida de nuestra población vulnerable",
      }),
    ).toBeTruthy();
    expect(screen.queryByText(/las niñas y los niños/i)).toBeNull();
  });

  it("muestra el eslogan oficial y ya no el texto pendiente", () => {
    render(<HeroBand />);

    expect(
      screen.getByText("Seguimos generando tejido para la construcción social"),
    ).toBeTruthy();
    expect(screen.queryByText(/Texto pendiente/i)).toBeNull();
  });

  it("ofrece donar y solicitar atención psicológica con sus enlaces", () => {
    render(<HeroBand />);

    expect(
      screen.getByRole("link", { name: "Quiero donar" }).getAttribute("href"),
    ).toBe("/donaciones");
    expect(
      screen
        .getByRole("link", { name: "Solicitar atención psicológica" })
        .getAttribute("href"),
    ).toBe("/solicitar-cita");
    expect(screen.queryByText("Solicitar una cita")).toBeNull();
  });
});
