import fs from "node:fs";
import path from "node:path";
import { useEffect, useState } from "react";
import {
  MemoryRouter,
  NavigationType,
  useLocation,
  useNavigate,
  useNavigationType,
} from "react-router";
import type { NavigateFunction } from "react-router";
import { act, fireEvent, render, screen, within } from "@testing-library/react";
import { FilterBar, focusFilterButton } from "./FilterBar";
import type { FilterAxis } from "./filterAxes";
import { NO_FILTERS } from "./filterAxes";
import { ArrowRight, Space } from "@fluentui/keyboard-keys";
import { useUrlFilters } from "./useUrlFilters";
import type { UrlAxis } from "./useUrlFilters";
import { pressKey, pressTab, tabStops } from "./keyboardPath.testHelper";

const focused = () => document.activeElement?.textContent;

// The frame, driven with axes as data: a page hands it data, and the radio groups,
// the chips, the count and Clear all are the frame's.
const AXES: FilterAxis[] = [
  {
    key: "state",
    label: "Status",
    default: "open",
    choices: [
      { value: "all", label: "all issues" },
      { value: "open", label: "open" },
      { value: "closed", label: "closed" },
    ],
  },
  {
    key: "kind",
    label: "Type",
    default: "all",
    choices: [
      { value: "all", label: "any kind" },
      { value: "bug", label: "bug" },
      { value: "feat", label: "feat" },
    ],
    count: (v) => (v === "all" ? 5 : v === "bug" ? 2 : 0),
  },
  {
    key: "sev",
    label: "Severity",
    default: "all",
    choices: [
      { value: "all", label: "any sev" },
      { value: "sev2", label: "sev2" },
    ],
  },
];

/** The frame with its choices held the way a page holds them. */
function Page({
  initial = {},
  initialText = "",
  onAxis,
}: {
  initial?: Record<string, string>;
  initialText?: string;
  onAxis?: (k: string, v: string) => void;
}) {
  const [values, setValues] = useState<Record<string, string>>(initial);
  const [text, setText] = useState(initialText);
  return (
    <>
      <FilterBar
        search={{ value: text, onChange: setText, placeholder: "Issue number, title or label" }}
        axes={AXES}
        values={values}
        onAxisChange={(k, v) => {
          onAxis?.(k, v);
          setValues((p) => ({ ...p, [k]: v }));
        }}
        onClearAll={() => {
          setValues({});
          setText("");
        }}
      />
      <div data-testid="values">{JSON.stringify(values)}</div>
    </>
  );
}

/** The frame over the address, as a page holds it (useUrlFilters), with the history it writes
 *  counted: a PUSH is a new entry, a REPLACE is not. */
const URL_AXES: readonly UrlAxis[] = AXES.map((a) => ({ key: a.key, default: a.default }));
const history = { pushes: 0, where: "", navigate: (() => {}) as NavigateFunction };
function UrlPage() {
  const url = useUrlFilters(URL_AXES);
  const loc = useLocation();
  const type = useNavigationType();
  const navigate = useNavigate();
  useEffect(() => {
    history.navigate = navigate;
    history.where = loc.search;
  });
  // Once per history entry rendered: a new key under PUSH is a new entry.
  useEffect(() => {
    if (type === NavigationType.Push) history.pushes += 1;
  }, [loc.key, type]);
  return (
    <FilterBar
      search={{ value: url.text, onChange: url.setText, placeholder: "Title" }}
      axes={AXES}
      values={url.values}
      onAxisChange={url.set}
    />
  );
}

const filtersButton = () => screen.getByRole("button", { name: /^Filters\b/ });
const chips = () =>
  screen.queryByRole("toolbar", { name: "Filters in force" })
    ? within(screen.getByRole("toolbar", { name: "Filters in force" }))
        .queryAllByRole("button")
        .map((b) => b.textContent)
    : [];

describe("the toolbar", () => {
  it("is the search, then Filters with its chevron, closed, with no count at the default", () => {
    render(<Page />);
    const bar = screen.getByRole("toolbar", { name: "Search and filters" });
    const search = within(bar).getByRole("searchbox");
    expect(search.getAttribute("placeholder")).toBe("Issue number, title or label");
    const button = filtersButton();
    expect(search.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(button.textContent).toBe("Filters");
    expect(button.getAttribute("aria-expanded")).toBe("false");
    expect(button.querySelector("[data-filter-count-badge]")).toBeNull();
    expect(screen.queryByRole("region")).toBeNull(); // hidden while closed
  });

  it("opens and closes the panel it controls; the chevron turns", () => {
    render(<Page />);
    const button = filtersButton();
    expect(button.querySelector("[data-chevron]")?.getAttribute("data-chevron")).toBe("down");
    fireEvent.click(button);
    expect(button.getAttribute("aria-expanded")).toBe("true");
    const panel = screen.getByRole("region", { name: "Filters" });
    expect(button.getAttribute("aria-controls")).toBe(panel.id);
    expect(button.querySelector("[data-chevron]")?.getAttribute("data-chevron")).toBe("up");
    fireEvent.click(button);
    expect(screen.queryByRole("region")).toBeNull();
  });

  it("counts the choices off their default as 'Filters n active', and never the search", () => {
    render(<Page initial={{ kind: "bug", sev: "sev2" }} initialText="auth" />);
    const button = screen.getByRole("button", { name: "Filters 2 active" });
    expect(button.querySelector("[data-filter-count-badge]")?.textContent).toBe("2");
  });

  it("words in the search alone draw no count: the box shows them", () => {
    render(<Page initialText="auth" />);
    expect(filtersButton().textContent).toBe("Filters");
  });

  it("uses a page's own count where it gives one", () => {
    render(
      <FilterBar search={{ value: "", onChange: () => {}, placeholder: "Title" }} activeCount={2}>
        <div>rows</div>
      </FilterBar>,
    );
    expect(screen.getByRole("button", { name: "Filters 2 active" })).toBeTruthy();
  });
});

describe("the active chips", () => {
  it("are one per choice off its default, named by its value, after the button", () => {
    render(<Page initial={{ kind: "bug", sev: "sev2", state: "open" }} />);
    expect(chips()).toEqual(["bug", "sev2"]);
    const group = screen.getByRole("toolbar", { name: "Filters in force" });
    expect(
      filtersButton().compareDocumentPosition(group) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(screen.getByRole("button", { name: "Clear all" })).toBeTruthy();
  });

  it("show whether the panel is open or closed", () => {
    render(<Page initial={{ kind: "bug" }} />);
    expect(chips()).toEqual(["bug"]);
    fireEvent.click(filtersButton());
    expect(chips()).toEqual(["bug"]);
  });

  it("are absent at the default, and so is Clear all", () => {
    render(<Page />);
    expect(screen.queryByRole("toolbar", { name: "Filters in force" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Clear all" })).toBeNull();
  });

  it("× resets that one axis to its default", () => {
    const onAxis = jest.fn();
    render(<Page initial={{ kind: "bug", sev: "sev2" }} onAxis={onAxis} />);
    const bug = within(screen.getByRole("toolbar", { name: "Filters in force" })).getByRole(
      "button",
      { name: /^bug/ },
    );
    fireEvent.click(bug);
    expect(onAxis).toHaveBeenCalledWith("kind", "all");
    expect(chips()).toEqual(["sev2"]);
  });

  it("Delete and Backspace remove a chip, and focus moves to the next", () => {
    render(<Page initial={{ state: "closed", kind: "bug", sev: "sev2" }} />);
    const group = screen.getByRole("toolbar", { name: "Filters in force" });
    const first = within(group).getByRole("button", { name: /^closed/ });
    act(() => first.focus());
    fireEvent.keyDown(first, { key: "Delete" });
    expect(chips()).toEqual(["bug", "sev2"]);
    expect(document.activeElement?.textContent).toBe("bug");
    fireEvent.keyDown(document.activeElement!, { key: "Backspace" });
    expect(chips()).toEqual(["sev2"]);
    expect(document.activeElement?.textContent).toBe("sev2");
    // The last one gone takes the row with it; focus goes back to Filters.
    fireEvent.keyDown(document.activeElement!, { key: "Delete" });
    expect(screen.queryByRole("toolbar", { name: "Filters in force" })).toBeNull();
    expect(document.activeElement).toBe(filtersButton());
  });

  it("Clear all resets every axis and empties the search, and focus goes to Filters", () => {
    render(<Page initial={{ kind: "bug", sev: "sev2" }} initialText="auth" />);
    fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    expect(screen.getByTestId("values").textContent).toBe("{}");
    expect((screen.getByRole("searchbox") as HTMLInputElement).value).toBe("");
    expect(screen.queryByRole("button", { name: "Clear all" })).toBeNull();
    expect(filtersButton().textContent).toBe("Filters");
    expect(document.activeElement).toBe(filtersButton());
  });

  it("with only words searched there is no chip, but Clear all is offered", () => {
    render(<Page initialText="auth" />);
    expect(chips()).toEqual([]);
    expect(screen.getByRole("button", { name: "Clear all" })).toBeTruthy();
  });
});

describe("the panel", () => {
  it("draws each axis as a radio group named by its label, the default checked", () => {
    render(<Page />);
    fireEvent.click(filtersButton());
    const names = screen.getAllByRole("radiogroup").map((g) => g.getAttribute("aria-labelledby"));
    expect(names.map((id) => document.getElementById(id!)?.textContent)).toEqual([
      "Status",
      "Type",
      "Severity",
    ]);
    const status = screen.getByRole("radiogroup", { name: "Status" });
    expect(
      within(status)
        .getAllByRole("radio")
        .map((r) => [r.textContent, r.getAttribute("aria-checked")]),
    ).toEqual([
      ["all issues", "false"],
      ["open", "true"],
      ["closed", "false"],
    ]);
    // A count function draws its counts; an axis without one draws none.
    const type = screen.getByRole("radiogroup", { name: "Type" });
    expect(
      within(type)
        .getAllByRole("radio")
        .map((r) => r.textContent),
    ).toEqual(["any kind5", "bug2", "feat0"]);
  });

  it("a radio sets its axis, and the chip appears on the toolbar", () => {
    render(<Page />);
    fireEvent.click(filtersButton());
    fireEvent.click(
      within(screen.getByRole("radiogroup", { name: "Severity" })).getByRole("radio", {
        name: "sev2",
      }),
    );
    expect(chips()).toEqual(["sev2"]);
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
  });

  // Enter or Space on a native button fires its click, so a click on the focused toggle
  // is what the keyboard does (jsdom has no key-to-click, and no user-event here).
  // The first group's one tab stop is its selected chip (Status opens on "open"), so that is
  // where the focus lands -- where Tab into the group would put it.
  it("opened from the toggle with the focus on it, moves the focus to the first group's selected chip", () => {
    render(<Page />);
    act(() => filtersButton().focus());
    fireEvent.click(filtersButton());
    const selected = within(screen.getByRole("radiogroup", { name: "Status" })).getByRole("radio", {
      checked: true,
    });
    expect(selected.textContent).toContain("open");
    expect(document.activeElement).toBe(selected);
  });

  it("opened again after closing, moves the focus to the first group's selected chip again", () => {
    render(<Page />);
    fireEvent.click(filtersButton());
    fireEvent.click(screen.getByRole("button", { name: "Close" }));
    expect(document.activeElement).toBe(filtersButton());
    fireEvent.click(filtersButton());
    expect(document.activeElement?.getAttribute("role")).toBe("radio");
    expect(document.activeElement?.getAttribute("aria-checked")).toBe("true");
    expect(document.activeElement?.textContent).toBe("open");
  });

  it("closed from the toggle itself, keeps the focus on the toggle", () => {
    render(<Page />);
    act(() => filtersButton().focus());
    fireEvent.click(filtersButton());
    act(() => filtersButton().focus());
    fireEvent.click(filtersButton());
    expect(screen.queryByRole("region")).toBeNull();
    expect(document.activeElement).toBe(filtersButton());
  });

  it("with only a page's slot, moves the focus to the slot's first control", () => {
    render(
      <FilterBar search={{ value: "", onChange: () => {}, placeholder: "Title" }} axes={[]}>
        <button type="button">Slot control</button>
      </FilterBar>,
    );
    fireEvent.click(filtersButton());
    expect(document.activeElement).toBe(screen.getByRole("button", { name: "Slot control" }));
  });

  // Each axis is one radio group and one tab stop: Tab walks the panel group by group, never
  // chip by chip, and the arrow keys move within a group, choosing as they go.
  it("Tab stops once per axis, on its selected chip; the arrow keys move and choose within it", () => {
    const onAxis = jest.fn();
    render(<Page initial={{ kind: "bug" }} onAxis={onAxis} />);
    fireEvent.click(filtersButton());
    const panel = screen.getByRole("region", { name: "Filters" });
    const stops = tabStops(panel).filter((el) => el.getAttribute("role") === "radio");
    expect(stops.map((el) => el.textContent)).toEqual(["open", "bug2", "any sev"]);
    expect(within(panel).getAllByRole("radio")).toHaveLength(8);
    expect(focused()).toBe("open");
    expect(pressTab().textContent).toBe("bug2");
    expect(pressTab().textContent).toBe("any sev");
    expect(pressTab(true).textContent).toBe("bug2");
    pressKey(ArrowRight);
    expect(focused()).toBe("feat0");
    expect(onAxis).toHaveBeenLastCalledWith("kind", "feat");
    pressKey(ArrowRight);
    expect(focused()).toBe("any kind5");
    expect(onAxis).toHaveBeenLastCalledWith("kind", "all");
    // The choice landed, and the group's one stop moved with it.
    expect(screen.getByTestId("values").textContent).toBe(JSON.stringify({ kind: "all" }));
    expect(
      tabStops(panel)
        .filter((el) => el.getAttribute("role") === "radio")
        .map((el) => el.textContent),
    ).toEqual(["open", "any kind5", "any sev"]);
  });

  // An address-backed bar: a run of arrows is one Back step -- the first arrow pushes, the rest
  // take its place -- while a press (Space, Enter, a click) pushes as it always has.
  it("a run of arrows is one history entry; a press then pushes one more", () => {
    render(
      <MemoryRouter initialEntries={["/start"]}>
        <UrlPage />
      </MemoryRouter>,
    );
    fireEvent.click(filtersButton());
    pressTab(); // Status -> Type
    expect(focused()).toBe("any kind5");
    const start = history.pushes;
    for (let i = 0; i < 5; i++) pressKey(ArrowRight);
    // any kind -> bug -> feat -> any kind -> bug -> feat
    expect(focused()).toBe("feat0");
    expect(history.where).toBe("?kind=feat");
    expect(history.pushes - start).toBe(1);
    // Five arrows, one entry: history grew by at most one. Space on a chip is a press, and
    // pushes one more; so does a click.
    act(() => screen.getByRole("radio", { name: "bug 2" }).focus());
    pressKey(Space);
    expect(history.where).toBe("?kind=bug");
    expect(history.pushes - start).toBe(2);
    fireEvent.click(screen.getByRole("radio", { name: "sev2" }));
    expect(history.pushes - start).toBe(3);
    // Back: past the click, past the Space, and past the whole run, to where it started.
    act(() => history.navigate(-1));
    expect(history.where).toBe("?kind=bug");
    act(() => history.navigate(-1));
    expect(history.where).toBe("?kind=feat");
    act(() => history.navigate(-1));
    expect(history.where).toBe("");
  });

  it("Close and Escape both close it and return focus to Filters", () => {
    render(<Page />);
    fireEvent.click(filtersButton());
    fireEvent.click(screen.getByRole("button", { name: "Close" }));
    expect(screen.queryByRole("region")).toBeNull();
    expect(document.activeElement).toBe(filtersButton());
    fireEvent.click(filtersButton());
    const radio = within(screen.getByRole("radiogroup", { name: "Type" })).getAllByRole("radio")[1];
    act(() => radio.focus());
    fireEvent.keyDown(radio, { key: "Escape" });
    expect(screen.queryByRole("region")).toBeNull();
    expect(filtersButton().getAttribute("aria-expanded")).toBe("false");
    expect(document.activeElement).toBe(filtersButton());
  });

  it("holds a page's slot, under the axes", () => {
    render(
      <FilterBar
        search={{ value: "", onChange: () => {}, placeholder: "Title" }}
        axes={AXES}
        values={{}}
      >
        <div data-testid="slot">kind row</div>
      </FilterBar>,
    );
    fireEvent.click(filtersButton());
    const panel = screen.getByRole("region", { name: "Filters" });
    expect(within(panel).getByTestId("slot")).toBeTruthy();
  });
});

describe("a tab with nothing to filter", () => {
  it("can disable the search too: it keeps its place, says why and takes no words", () => {
    const onChange = jest.fn();
    render(<FilterBar search={{ value: "old", onChange, placeholder: "Title", disabled: true }} />);
    const box = screen.getByRole("searchbox") as HTMLInputElement;
    expect(box.disabled).toBe(true);
    expect(box.value).toBe("");
    expect(box.placeholder).toBe(NO_FILTERS);
    fireEvent.change(box, { target: { value: "x" } });
    expect(onChange).not.toHaveBeenCalled();
  });

  it("keeps the bar; Filters is disabled but focusable, with the tooltip", async () => {
    render(<FilterBar search={{ value: "", onChange: () => {}, placeholder: "Title" }} />);
    expect(screen.getByRole("searchbox")).toBeTruthy();
    const button = filtersButton();
    expect(button.getAttribute("aria-disabled")).toBe("true");
    expect(button.hasAttribute("disabled")).toBe(false);
    expect(button.getAttribute("aria-expanded")).toBeNull();
    fireEvent.click(button);
    expect(screen.queryByRole("region")).toBeNull();
    act(() => button.focus());
    fireEvent.focus(button);
    expect((await screen.findByText(NO_FILTERS)).textContent).toBe("No filters on this tab");
  });
});

// A control that sets a choice and then goes (an empty state's Show all) hands the focus
// to the page's Filters button, on the next frame, so it is never lost to the page.
describe("focusFilterButton", () => {
  it("moves the focus to the bar's Filters button", async () => {
    render(<FilterBar search={{ value: "", onChange: () => {}, placeholder: "Find" }} />);
    await act(async () => {
      focusFilterButton();
      await new Promise((r) => requestAnimationFrame(() => r(null)));
    });
    expect(document.activeElement).toBe(screen.getByRole("button", { name: /^Filters/ }));
  });

  it("leaves the focus where it is on a page with no bar", async () => {
    render(<button>Here</button>);
    const here = screen.getByRole("button", { name: "Here" });
    here.focus();
    await act(async () => {
      focusFilterButton();
      await new Promise((r) => requestAnimationFrame(() => r(null)));
    });
    expect(document.activeElement).toBe(here);
  });
});

describe("the bar's room below it", () => {
  it("is added on a wide page only, at the panels' breakpoint, and nowhere else", () => {
    const text = fs.readFileSync(path.join(__dirname, "FilterBar.tsx"), "utf8");
    const code = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
    expect(code).toMatch(
      /root: \{[^}]*\[`@media \(min-width: \$\{PANEL_GRID_MIN_WIDTH_PX\}px\)`\]: \{\s*paddingBottom: tokens\.spacingVerticalL,?\s*\}/,
    );
    expect(code.match(/@media/g)).toHaveLength(1);
    expect(code.match(/paddingBottom/g)).toHaveLength(1);
  });
});
