import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { NotFound } from "./ShellStates";

// The page for an address nothing answers to: its way home is a single
// control, a link that the router follows without a page load.
function renderAt(path: string, dormant?: { id: string; feature?: string }) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route path="/" element={<p>Home page</p>} />
        <Route
          path="*"
          element={<NotFound pathname={path} dormant={dormant} onOpenSettings={() => {}} />}
        />
      </Routes>
    </MemoryRouter>,
  );
}

describe("NotFound: Go to Home is a single control", () => {
  it.each([
    ["an unknown address", undefined],
    ["a page that is switched off", { id: "growth", feature: "growth" }],
  ])("%s: a link with a name, holding no button, nested in no link", (_label, dormant) => {
    renderAt("/nowhere", dormant);
    const home = screen.getByRole("link", { name: "Go to Home" });
    expect(home.getAttribute("href")).toBe("/");
    expect(home.querySelector("a, button")).toBeNull();
    expect(home.parentElement?.closest("a")).toBeNull();
    expect(screen.queryByRole("button", { name: "Go to Home" })).toBeNull();
  });

  it("a plain click goes home through the router", () => {
    renderAt("/nowhere");
    fireEvent.click(screen.getByRole("link", { name: "Go to Home" }));
    expect(screen.getByText("Home page")).toBeTruthy();
  });
});
