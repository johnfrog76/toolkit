/**
 * The Modules panel is a grid of tiles (#688): one per add-on, named as the nav
 * names it, in three states -- on, off, not configured -- with a switch that
 * writes through the one config writer and a body that opens Settings at the flag.
 */
jest.mock("../../shell/registry", () => ({
  modules: [
    { id: "ado", routes: [], nav: [{ label: "Home" }] },
    { id: "growth", feature: "growth", routes: [], nav: [{ label: "Growth" }] },
    {
      id: "communication",
      feature: "communication",
      routes: [],
      nav: [
        {
          label: "Meetings",
          hidden: (ctx: { env?: { features?: Record<string, boolean> } }) =>
            ctx.env?.features?.organize === true,
        },
      ],
    },
    { id: "lounge", feature: "lounge", routes: [], nav: [{ label: "Lounge" }] },
    {
      id: "deck",
      feature: "deck",
      routes: [],
      nav: [
        {
          label: "Decks",
          hidden: (ctx: { env?: { features?: Record<string, boolean> } }) =>
            ctx.env?.features?.growth === true,
        },
      ],
    },
    { id: "solitaireAgile", feature: "solitaireAgile", routes: [], nav: [{ label: "Team Agile" }] },
  ],
}));
const openSettings = jest.fn();
jest.mock("../../shell/cards", () => ({ useOpenSettings: () => openSettings }));
let envState: { data?: unknown; isLoading: boolean } = { isLoading: false };
jest.mock("../../shell/api", () => ({ useGetEnvQuery: () => envState }));
const unwrap = jest.fn();
const writeConfig = jest.fn(() => ({ unwrap }));
jest.mock("./api.ado", () => ({ useWriteConfigMutation: () => [writeConfig, {}] }));

import { render, screen, fireEvent, waitFor, act } from "@testing-library/react";
import { ModulesCard, RELOADING_LABEL, surfaceState } from "./ModulesCard";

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
    // Named by its content, not an aria-label, so the name holds what the tile shows (WCAG 2.5.3).
    const buttons = Array.from(document.querySelectorAll("[data-module-tile]")).map((t) =>
      t.querySelector("button")!,
    );
    for (const b of buttons) expect(b.hasAttribute("aria-label")).toBe(false);
    const names = [
      "Open Growth settings",
      "Open Meetings settings",
      "Open Lounge settings",
      "Open Decks settings",
      "Open Team Agile settings",
    ];
    expect(buttons.length).toBe(names.length);
    names.forEach((name, i) => expect(screen.getByRole("button", { name })).toBe(buttons[i]));
    expect(screen.queryByText("Communication")).toBeNull();
    expect(screen.queryByText("SolitaireAgile")).toBeNull();
    expect(screen.queryByText("Home")).toBeNull();
  });

  it("says each state in its subtitle: on, off, not configured", () => {
    render(<ModulesCard />);
    expect(tile("growth").textContent).toContain("Growth tab");
    expect(tile("deck").textContent).toContain("Not configured · off until set");
    expect(tile("solitaireAgile").textContent).toContain("No tab, no verbs");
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

  it("the switch writes features.<id>, and the grid gives way to the loader until /env shows it", async () => {
    unwrap.mockResolvedValue({ result: { status: "success" } });
    const view = render(<ModulesCard />);
    fireEvent.click(screen.getByRole("switch", { name: "Lounge" }));
    expect(writeConfig).toHaveBeenCalledWith({ set: { "features.lounge": true }, unset: [] });
    // While the write runs: no tiles, no switch to flip, the loader announced.
    expect(document.querySelector("[data-module-tile]")).toBeNull();
    expect(screen.queryAllByRole("switch")).toHaveLength(0);
    expect(screen.getByRole("status").textContent).toContain(RELOADING_LABEL);
    // The write answered, /env is still the old one: still loading.
    await act(async () => undefined);
    expect(document.querySelector("[data-module-tile]")).toBeNull();
    expect(screen.getByRole("status").textContent).toContain(RELOADING_LABEL);
    // The header stays: the title and the chip, still counting what /env says.
    expect(screen.getByText("Modules")).toBeTruthy();
    expect(screen.getByText("2 of 5 on")).toBeTruthy();
    // /env catches up: the grid comes back at the new value, focus on that switch.
    envState = {
      data: {
        features: { growth: true, communication: true, lounge: true, solitaireAgile: false },
      },
      isLoading: false,
    };
    view.rerender(<ModulesCard />);
    const sw = (await screen.findByRole("switch", { name: "Lounge" })) as HTMLInputElement;
    expect(sw.checked).toBe(true);
    expect(sw.disabled).toBe(false);
    await waitFor(() => expect(document.activeElement).toBe(sw));
    expect(screen.queryByRole("status")).toBeNull();
    expect(screen.getByText("3 of 5 on")).toBeTruthy();
    // Every other switch comes back where it was: none drawn from a state in between.
    const at = (name: string) => (screen.getByRole("switch", { name }) as HTMLInputElement).checked;
    expect([at("Growth"), at("Meetings"), at("Team Agile")]).toEqual([true, true, false]);
  });

  it("a refusal brings the grid back with the switch where it was, its sentence the subtitle in the danger tone", async () => {
    unwrap.mockResolvedValueOnce({ result: { status: "error", error: "Refused: not that." } });
    render(<ModulesCard />);
    fireEvent.click(screen.getByRole("switch", { name: "Lounge" }));
    await waitFor(() => expect(tile("lounge").textContent).toContain("Refused: not that."));
    const sw = screen.getByRole("switch", { name: "Lounge" }) as HTMLInputElement;
    expect(sw.checked).toBe(false);
    expect(sw.disabled).toBe(false);
    await waitFor(() => expect(document.activeElement).toBe(sw));
    expect(tile("lounge").querySelector("[data-tone='danger']")).not.toBeNull();
    unwrap.mockReturnValueOnce(new Promise(() => undefined));
    fireEvent.click(sw);
    expect(screen.getByRole("status").textContent).toContain(RELOADING_LABEL);
  });

  it("Team Agile's switch reads the flag as set, and says so when the Space's answer holds it off", () => {
    envState = {
      data: {
        features: { growth: true, solitaireAgile: false },
        howIWork: {
          answer: "alone",
          source: "default",
          tracker: "github",
          locked: false,
          switch: true,
        },
      },
      isLoading: false,
    };
    unwrap.mockReturnValue(new Promise(() => undefined));
    render(<ModulesCard />);
    const sw = screen.getByRole("switch", { name: "Team Agile" }) as HTMLInputElement;
    expect(sw.checked).toBe(true);
    // The line drawn is short; the whole sentence is the description and the tooltip.
    const drawn = tile("solitaireAgile").querySelector(
      "[aria-hidden='true'][title]",
    ) as HTMLElement;
    expect(drawn.textContent).toBe("Waits on how you work");
    expect(drawn.getAttribute("title")).toBe("Waits on how you work in this Space");
    const described = tile("solitaireAgile").querySelector("[aria-live='polite']") as HTMLElement;
    expect(described.textContent).toBe("Waits on how you work in this Space");
    expect(sw.getAttribute("aria-describedby")).toBe(described.id);
    expect(screen.getByLabelText("1 of 5 modules on")).toBeTruthy();
    fireEvent.click(sw);
    expect(writeConfig).toHaveBeenCalledWith({
      set: { "features.solitaireAgile": false },
      unset: [],
    });
  });

  it("the subtitle follows the nav's own hidden rule, and Decks and Lounge have no verbs to name", () => {
    envState = {
      data: {
        features: { growth: true, communication: true, organize: true, deck: true, lounge: false },
      },
      isLoading: false,
    };
    render(<ModulesCard />);
    expect(tile("deck").textContent).toContain("Decks, under Growth");
    expect(tile("communication").textContent).toContain("Meetings, under Organize");
    expect(tile("lounge").textContent).toContain("No tab");
    expect(tile("lounge").textContent).not.toContain("no verbs");
  });

  it("the body button and the switch are both described by the subtitle, which is polite live", () => {
    render(<ModulesCard />);
    const sub = tile("growth").querySelector("[aria-live='polite']") as HTMLElement;
    expect(sub.id).toBeTruthy();
    const button = screen.getByRole("button", { name: "Open Growth settings" });
    expect(button.getAttribute("aria-describedby")).toBe(sub.id);
    expect(screen.getByRole("switch", { name: "Growth" }).getAttribute("aria-describedby")).toBe(
      sub.id,
    );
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

  describe("Team Agile where the Space's answer holds it off", () => {
    const base = { growth: true, communication: true, deck: true, lounge: true };
    const cases: Array<[string, Record<string, unknown>, string, string]> = [
      [
        "an Azure DevOps Space",
        { answer: "team", source: "derived", tracker: "ado", locked: true, switch: true },
        "Off in this Space, where you work as a team",
        "You work as a team in this Space, so it is off here.",
      ],
      [
        "a Space with no tracker",
        { answer: "alone", source: "derived", tracker: "none", locked: true, switch: true },
        "Off in this Space, where you work alone",
        "You work alone in this Space, so it is off here.",
      ],
      [
        "a GitHub Space answered alone",
        { answer: "alone", source: "chosen", tracker: "github", locked: false, switch: true },
        "Off in this Space, where you work alone",
        "You work alone in this Space, so it is off here.",
      ],
    ];
    it.each(cases)(
      "%s: disabled, drawn off, the reason described, the counter leaves it out",
      (_n, how, full, why) => {
        envState = {
          data: { features: { ...base, solitaireAgile: false }, howIWork: how },
          isLoading: false,
        };
        render(<ModulesCard />);
        const sw = screen.getByRole("switch", { name: "Team Agile" }) as HTMLInputElement;
        expect(sw.disabled).toBe(true);
        expect(sw.checked).toBe(false);
        const drawn = tile("solitaireAgile").querySelector(
          "[aria-hidden='true'][title]",
        ) as HTMLElement;
        expect(drawn.textContent).toBe("Off in this Space");
        expect(drawn.getAttribute("title")).toBe(full);
        const described = tile("solitaireAgile").querySelector(
          "[aria-live='polite']",
        ) as HTMLElement;
        expect(described.textContent).toBe(full);
        expect(sw.getAttribute("aria-describedby")).toBe(described.id);
        // The four others are on, the sixth tile is still drawn: the count is of this Space.
        expect(screen.getByLabelText("4 of 5 modules on")).toBeTruthy();
        expect(document.body.textContent).toContain("4 of 5 on");
        fireEvent.click(sw);
        expect(writeConfig).not.toHaveBeenCalled();
        const icon = screen.getByRole("img", { name: "About Modules" });
        const tip = document.getElementById(icon.getAttribute("aria-describedby") as string);
        expect(tip?.textContent).toBe(
          `Add-ons for ToolKit. Off means absent: no tab, no verb, nothing fetched. Team Agile runs only in a Space where you work with agents. ${why}`,
        );
      },
    );

    it("a GitHub Space answered agents is as it was: live, on, counted", () => {
      envState = {
        data: {
          features: { ...base, solitaireAgile: true },
          howIWork: {
            answer: "agents",
            source: "chosen",
            tracker: "github",
            locked: false,
            switch: true,
          },
        },
        isLoading: false,
      };
      render(<ModulesCard />);
      const sw = screen.getByRole("switch", { name: "Team Agile" }) as HTMLInputElement;
      expect(sw.disabled).toBe(false);
      expect(sw.checked).toBe(true);
      expect(screen.getByLabelText("5 of 5 modules on")).toBeTruthy();
    });
  });
});
