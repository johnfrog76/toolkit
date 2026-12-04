/**
 * The Modules panel is a grid of tiles (#688): one per add-on, named as the nav
 * names it, in three states -- on, off, not configured -- with a switch that
 * writes through the one config writer and a body that opens Settings at the flag.
 */
jest.mock("../../shell/registry", () => ({
  modules: [
    { id: "ado", routes: [], nav: [{ label: "Home" }] },
    { id: "growth", feature: "growth", routes: [], nav: [{ label: "Growth" }] },
    { id: "communication", feature: "communication", routes: [], nav: [{ label: "Meetings" }] },
    { id: "lounge", feature: "lounge", routes: [], nav: [{ label: "Lounge" }] },
    { id: "deck", feature: "deck", routes: [], nav: [{ label: "Decks" }] },
    { id: "solitaireAgile", feature: "solitaireAgile", routes: [], nav: [{ label: "Team Agile" }] },
  ],
}));
const openSettings = jest.fn();
jest.mock("../../shell/cards", () => ({ useOpenSettings: () => openSettings }));
let envState: { data?: unknown; isLoading: boolean } = {
  data: { features: { growth: true, communication: true, lounge: false, solitaireAgile: false } },
  isLoading: false,
};
jest.mock("../../shell/api", () => ({ useGetEnvQuery: () => envState }));
const unwrap = jest.fn();
const writeConfig = jest.fn(() => ({ unwrap }));
jest.mock("./api.ado", () => ({ useWriteConfigMutation: () => [writeConfig, {}] }));

import { render, screen, fireEvent, waitFor, act } from "@testing-library/react";
import { ModulesCard, surfaceState } from "./ModulesCard";

const tile = (id: string) => document.querySelector(`[data-module-tile="${id}"]`) as HTMLElement;

beforeEach(() => {
  jest.clearAllMocks();
  envState = {
    data: { features: { growth: true, communication: true, lounge: false, solitaireAgile: false } },
    isLoading: false,
  };
});

describe("the Modules panel", () => {
  it("draws one tile per add-on, named as the nav names it, never the core", () => {
    render(<ModulesCard />);
    expect(screen.getByText("Modules")).toBeTruthy();
    const titles = Array.from(document.querySelectorAll("[data-module-tile]")).map((t) =>
      t.querySelector("button")!.getAttribute("aria-label"),
    );
    expect(titles).toEqual([
      "Open Growth settings",
      "Open Meetings settings",
      "Open Lounge settings",
      "Open Decks settings",
      "Open Team Agile settings",
    ]);
    expect(screen.queryByText("Communication")).toBeNull();
    expect(screen.queryByText("SolitaireAgile")).toBeNull();
    expect(screen.queryByText("Home")).toBeNull();
  });

  it("says each state in its subtitle: on, off, not configured", () => {
    render(<ModulesCard />);
    expect(tile("growth").textContent).toContain("Growth tab");
    expect(tile("deck").textContent).toContain("Not configured · off until set");
    expect(tile("lounge").textContent).toContain("No tab, no verbs");
    expect(tile("growth").dataset.state).toBe("on");
    expect(tile("lounge").dataset.state).toBe("off");
    expect(tile("deck").dataset.state).toBe("not configured");
    const sw = (name: string) => screen.getByRole("switch", { name }) as HTMLInputElement;
    expect(sw("Growth").checked).toBe(true);
    expect(sw("Lounge").checked).toBe(false);
    expect(sw("Decks").checked).toBe(false);
  });

  it("the header chip counts what is on, with an accessible name", () => {
    render(<ModulesCard />);
    const chip = screen.getByLabelText("2 of 5 modules on");
    expect(chip.textContent).toBe("2 of 5 on");
    expect(chip.hasAttribute("data-panel-count")).toBe(true);
  });

  it("the body is one button that opens Settings at the flag, in every state", () => {
    render(<ModulesCard />);
    for (const [name, key] of [
      ["Decks", "features.deck"],
      ["Lounge", "features.lounge"],
      ["Growth", "features.growth"],
    ]) {
      fireEvent.click(screen.getByRole("button", { name: `Open ${name} settings` }));
      expect(openSettings).toHaveBeenLastCalledWith(key);
    }
    // the switch is a sibling of the button, never inside it
    expect(tile("growth").querySelector("button input")).toBeNull();
  });

  it("the switch writes features.<id> through the config writer, dimmed and disabled while it saves", async () => {
    let finish!: (v: unknown) => void;
    unwrap.mockReturnValue(new Promise((r) => (finish = r)));
    render(<ModulesCard />);
    const sw = screen.getByRole("switch", { name: "Lounge" }) as HTMLInputElement;
    fireEvent.click(sw);
    expect(writeConfig).toHaveBeenCalledWith({ set: { "features.lounge": true }, unset: [] });
    expect(sw.checked).toBe(true);
    expect(sw.disabled).toBe(true);
    await act(async () => finish({ result: { status: "success" } }));
    await waitFor(() => expect(sw.disabled).toBe(false));
  });

  it("a refusal puts the switch back and its sentence is the subtitle until the next change", async () => {
    unwrap.mockResolvedValueOnce({ result: { status: "error", error: "Refused: not that." } });
    render(<ModulesCard />);
    const sw = screen.getByRole("switch", { name: "Lounge" }) as HTMLInputElement;
    fireEvent.click(sw);
    await waitFor(() => expect(tile("lounge").textContent).toContain("Refused: not that."));
    expect(sw.checked).toBe(false);
    expect(sw.disabled).toBe(false);
    unwrap.mockResolvedValueOnce({ result: { status: "success" } });
    fireEvent.click(sw);
    await waitFor(() => expect(tile("lounge").textContent).not.toContain("Refused"));
  });

  it("the switch off writes false", () => {
    unwrap.mockReturnValue(new Promise(() => undefined));
    render(<ModulesCard />);
    fireEvent.click(screen.getByRole("switch", { name: "Growth" }));
    expect(writeConfig).toHaveBeenCalledWith({ set: { "features.growth": false }, unset: [] });
  });

  it("reads the add-ons while /env loads, with no tiles", () => {
    envState = { data: undefined, isLoading: true };
    render(<ModulesCard />);
    expect(screen.getByText("Reading the add-ons...")).toBeTruthy();
    expect(document.querySelector("[data-module-tile]")).toBeNull();
  });

  it("off and not configured are different answers", () => {
    expect(surfaceState({ features: { x: false } } as never, "x")).toBe("off");
    expect(surfaceState({ features: {} } as never, "x")).toBe("not configured");
    expect(surfaceState(undefined, "x")).toBe("not configured");
    expect(surfaceState({ features: { x: true } } as never, "x")).toBe("on");
  });
});
