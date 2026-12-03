// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { useState } from "react";
import ListPagination from "@/components/ui/list-pagination";

function PaginationHarness() {
  const [page, setPage] = useState(0);

  return (
    <>
      <ListPagination
        page={page}
        pageSize={6}
        totalItems={13}
        itemLabel="solicitudes"
        onPageChange={setPage}
      />
      <span>{page}</span>
    </>
  );
}

describe("ListPagination", () => {
  afterEach(cleanup);

  it("navigates through bounded item ranges with previous and next arrows", () => {
    render(<PaginationHarness />);

    expect(screen.getByText("Mostrando 1–6 de 13 solicitudes")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Página siguiente" }));
    expect(screen.getByText("Mostrando 7–12 de 13 solicitudes")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Página siguiente" }));
    expect(screen.getByText("Mostrando 13–13 de 13 solicitudes")).toBeTruthy();
    expect(
      (screen.getByRole("button", { name: "Página siguiente" }) as HTMLButtonElement)
        .disabled,
    ).toBe(true);

    fireEvent.click(screen.getByRole("button", { name: "Página anterior" }));
    expect(screen.getByText("Mostrando 7–12 de 13 solicitudes")).toBeTruthy();
  });
});
