import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter, Route, Routes, useLocation } from "react-router";
import { MyWork } from "./MyWork";
import { buttonClassFor } from "./fluentAppearance.testUtil";
import { PageFilterBar } from "./PageFilterBar";
import type { PromptInfo, WorkItemInfo } from "./api.ado";
import cardTable from "./fixtures/card-for-item.json";
import { workItemsPath } from "./issueAxes";
import { expectListPanelShape } from "../../shell/kinds/panelShapeAssert";

/** A chip's accessible name is its label then its count, where it has one. */
const chipName = (label: string) =>
  new RegExp(`^${label.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\s*\\d*$`);

// The Issues row wears the house row: the title is text, the one exposed
// action goes somewhere, the menu holds the rest. On a gh space the exposed
// action is the reading room and github.com is a menu item; on ADO
// there is no reading room, so the row still opens the board.
// The dialog is drawn for real only where a test asks (`realDialog`): the
// pairing of My Work's create button with the dialog it opens.
let realDialog = false;
jest.mock("./ActionDialog", () => {
  const actual = jest.requireActual("./ActionDialog");
  return {
    ...actual,
    ActionDialog: (props: Parameters<typeof actual.ActionDialog>[0]) =>
      realDialog ? actual.ActionDialog(props) : null,
  };
});

let tracker = "github";
let triageSeverities: string[] | undefined;
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { tracker, triageSeverities } }),
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
}));

const ITEM: WorkItemInfo = {
  id: 28,
  title: "Feature: Lounge M1 and M2",
  type: "Feature",
  state: "open",
  project: "toolkit",
  sprint: "",
  updated: "2026-09-27",
  url: "https://github.com/johnfrog76/toolkit/issues/28",
  labels: [],
};
let workAnswer: {
  data?: { count: number; items: WorkItemInfo[]; reason?: string | null; ok?: boolean };
  error?: unknown;
} = {
  data: { count: 1, items: [ITEM] },
};
let lastArg: unknown;
// The card list the app already holds (GET /api/status): none, unless a test says.
let statusPrompts: PromptInfo[] = [];
const editCalls: unknown[] = [];
let editAnswer: { status: string; error?: string; output?: string | null } = { status: "success" };
jest.mock("./api.ado", () => ({
  useEditWorkItemMutation: () => [
    (fields: unknown) => {
      editCalls.push(fields);
      return {
        unwrap: () =>
          Promise.resolve({
            command: "EditItem",
            exit_code: 0,
            duration: 0,
            output: null,
            ...editAnswer,
          }),
      };
    },
    { isLoading: false },
  ],
  useGetStatusQuery: () => ({ data: { count: statusPrompts.length, prompts: statusPrompts } }),
  useCreatePromptMutation: () => [jest.fn()],
  useUploadAssetMutation: () => [jest.fn()],
  useResolveBugMutation: () => [jest.fn()],
  useCreatePRMutation: () => [jest.fn()],
  useCreateAdoItemMutation: () => [jest.fn()],
  useGetWorkItemsQuery: (arg: unknown) => {
    lastArg = arg;
    return {
      isLoading: false,
      isFetching: false,
      error: undefined,
      ...workAnswer,
      refetch: jest.fn(),
    };
  },
}));
beforeEach(() => {
  workAnswer = { data: { count: 1, items: [ITEM] } };
  lastArg = undefined;
  statusPrompts = [];
  editCalls.length = 0;
  editAnswer = { status: "success" };
  realDialog = false;
  window.localStorage.clear();
});

function Where() {
  const loc = useLocation();
  return <div data-testid="where">{loc.pathname + loc.search}</div>;
}

// The Issues tab as Home draws it on a GitHub Space: the page's search-and-filters
// bar above the list, the two reading one set of choices from the address, with
// the panel opened so its groups can be reached. On ADO there is no bar.
// On ADO the rows' tests are about rows, not the state My Work opens on (its own
// describe, below), so they read every state unless a path says otherwise.
/** The page's bar, as far as a panel's Show all reaches it: the Filters button the focus
 *  goes to (shared/FilterBar.tsx's focusFilterButton). */
function BarStub() {
  return (
    <div data-filter-bar="">
      <button type="button" data-filter-button="">
        Filters
      </button>
    </div>
  );
}

function mount(
  props: Parameters<typeof MyWork>[0] = {},
  path = tracker === "ado" ? "/backlog?workState=All" : "/backlog",
) {
  const drawer =
    tracker === "github" ? (
      <PageFilterBar value="" onChange={() => {}} sections={["search", "issues"]} />
    ) : (
      <BarStub />
    );
  const r = render(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route
          path="*"
          element={
            <>
              {drawer}
              <MyWork {...props} />
              <Where />
            </>
          }
        />
      </Routes>
    </MemoryRouter>,
  );
  if (drawer) fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
  return r;
}

describe("an Issues row", () => {
  it("on gh: the title is text, the exposed action opens the reading room", () => {
    tracker = "github";
    mount();
    const title = screen.getByText(ITEM.title);
    expect(title.closest("a")).toBeNull();
    expect(screen.queryByRole("link", { name: "Open on GitHub" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Open the issue" }));
    expect(screen.getByTestId("where").textContent).toBe("/issue/28?repo=toolkit");
  });

  it("on gh: github.com is in the menu, last, after the in-app actions", async () => {
    tracker = "github";
    mount();
    fireEvent.click(screen.getByRole("button", { name: `Actions for ${ITEM.title}` }));
    const items = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
    expect(items).toEqual(["Make a card", "Close issue", "Pin on GitHub", "Open on GitHub"]);
  });

  it("on ADO: no reading room, the exposed action opens the board", () => {
    tracker = "ado";
    mount();
    expect(screen.queryByRole("button", { name: "Open the issue" })).toBeNull();
    expect(screen.getByRole("link", { name: "Open on Azure DevOps" }).getAttribute("href")).toBe(
      ITEM.url,
    );
  });
});

// The tracker's own pin: pinned rows first within what the filters
// show, the row says so naming the tracker, and what is pinned can be
// unpinned from the same menu -- a closed issue still pinned included.
describe("a pinned issue", () => {
  const rows: WorkItemInfo[] = [
    { ...ITEM, id: 1, title: "open, newest" },
    { ...ITEM, id: 2, title: "open, pinned", pinned: true },
    {
      ...ITEM,
      id: 3,
      title: "closed, pinned",
      state: "closed",
      closed: "2026-09-20",
      pinned: true,
    },
    { ...ITEM, id: 4, title: "pinned but routed to opus", worker: "opus", pinned: true },
    { ...ITEM, id: 5, title: "for sonnet", worker: "sonnet" },
  ];
  const titles = () => Array.from(document.querySelectorAll("strong")).map((s) => s.textContent);

  it("sorts first, keeping the agent's order inside each half", () => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    mount();
    expect(titles()).toEqual([
      "open, pinned",
      "closed, pinned",
      "pinned but routed to opus",
      "open, newest",
      "for sonnet",
    ]);
  });

  it("a filter still answers its question: a pin routed to Opus is not under Sonnet", () => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    mount({}, "/backlog?worker=sonnet");
    expect(titles()).toEqual(["for sonnet"]);
  });

  it("says Pinned on GitHub, and an unpinned row does not", () => {
    tracker = "github";
    workAnswer = { data: { count: 2, items: [rows[0], rows[1]] } };
    mount();
    expect(screen.getAllByText("Pinned on GitHub")).toHaveLength(1);
  });

  it.each([
    ["open", rows[1]],
    ["closed", rows[2]],
  ])("the menu reads Unpin on a pinned %s row, and Unpin runs EditItem -Unpin", async (_s, row) => {
    tracker = "github";
    workAnswer = { data: { count: 1, items: [row] } };
    mount();
    fireEvent.click(screen.getByRole("button", { name: `Actions for ${row.title}` }));
    const items = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
    expect(items).toContain("Unpin");
    expect(items).not.toContain("Pin on GitHub");
    expect(items[items.length - 1]).toBe("Open on GitHub");
    fireEvent.click(screen.getByRole("menuitem", { name: "Unpin" }));
    expect(editCalls).toEqual([{ id: row.id, pinned: false }]);
    // The write settles; the refetch (the mutation's invalidation) moves the row.
    await act(async () => {});
  });

  it("Pin on GitHub runs EditItem -Pin; GitHub's refusal is said in the verb's sentence", async () => {
    tracker = "github";
    editAnswer = {
      status: "error",
      error: "GitHub pins three issues per repository; unpin one first. Issue 28 was not pinned.",
    };
    mount();
    fireEvent.click(screen.getByRole("button", { name: `Actions for ${ITEM.title}` }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Pin on GitHub" }));
    expect(editCalls).toEqual([{ id: 28, pinned: true }]);
    expect(
      await screen.findByText(/GitHub pins three issues per repository; unpin one first/),
    ).toBeTruthy();
  });

  it("on ADO there is no pin", async () => {
    tracker = "ado";
    workAnswer = { data: { count: 1, items: [{ ...ITEM, pinned: true }] } };
    mount();
    expect(screen.queryByText(/Pinned on/)).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: `Actions for ${ITEM.title}` }));
    const items = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
    expect(items).not.toContain("Unpin");
  });
});

// The footer + names what it makes in the tracker's own words: on gh
// it said "New ADO Item" once. It makes an item on the tracker, not a card,
// so the word is drawn beside the +, not only on hover -- Active Cards'
// bare + sits beside it and opens the card dialog.
describe("the Issues tab's footer +", () => {
  it("on gh: New GitHub issue, as a visible word", () => {
    tracker = "github";
    mount();
    const button = screen.getByRole("button", { name: "New GitHub issue" });
    expect(button.textContent).toBe("New GitHub issue");
    expect(button.hasAttribute("data-create-labelled")).toBe(true);
    expect(screen.queryByRole("button", { name: /New ADO item/i })).toBeNull();
  });

  it("on ADO: New ADO item, as a visible word", () => {
    tracker = "ado";
    mount();
    const button = screen.getByRole("button", { name: "New ADO item" });
    expect(button.textContent).toBe("New ADO item");
    expect(screen.queryByRole("button", { name: /New GitHub issue/i })).toBeNull();
  });

  // The button shows the dialog's title in sentence case; the dialog keeps its
  // title case. The same words, so the button promises what opens.
  it.each([
    ["ado", "New ADO item", "New ADO Item"],
    ["github", "New GitHub issue", "New GitHub Issue"],
  ])("on %s: %s opens the dialog of the same words", (tr, word, title) => {
    tracker = tr;
    realDialog = true;
    mount();
    fireEvent.click(screen.getByRole("button", { name: word }));
    const heading = within(screen.getByRole("dialog")).getByRole("heading").textContent ?? "";
    expect(heading).toBe(title);
    expect(heading.toLowerCase()).toBe(word.toLowerCase());
  });
});

// The string pass: every state names the tracker and the thing, and no
// ADO word stands on gh soil (D-G13). A table, one row per state x tracker.
describe("the Issues tab's states say where and what", () => {
  const cases: [string, string, typeof workAnswer, string, string][] = [
    [
      "github",
      "unset",
      { error: { status: 503 } },
      "GitHub is not set up",
      "This Space has no repo to ask. Give it one in Settings.",
    ],
    [
      "github",
      "failed",
      { error: { status: 500 } },
      "Could not load the GitHub issues",
      "GitHub did not answer. Nothing was read.",
    ],
    [
      "github",
      "empty",
      { data: { count: 0, items: [] } },
      "No open GitHub issues",
      "The repo's open issues show up here, ready to become a card.",
    ],
    [
      "ado",
      "unset",
      { error: { status: 503 } },
      "Azure DevOps is not set up",
      "This Space has no address to ask. Give it one in Settings.",
    ],
    [
      "ado",
      "failed",
      { error: { status: 500 } },
      "Could not load the ADO work items",
      "Azure DevOps did not answer. Nothing was read.",
    ],
    [
      "ado",
      "empty",
      { data: { count: 0, items: [] } },
      "No ADO work items assigned to you",
      "Work items assigned to you in Azure DevOps show up here, ready to become a card.",
    ],
  ];
  it.each(cases)("%s, %s", (tr, state, answer, title, detail) => {
    tracker = tr;
    workAnswer = answer;
    mount();
    expect(screen.getByText(title)).toBeTruthy();
    expect(screen.getByText(detail)).toBeTruthy();
    // A missing setting is drawn plainly on either tracker: no alert, no status.
    // An agent that did not answer is still announced as an alert.
    if (state === "unset") {
      expect(screen.queryByRole("alert")).toBeNull();
      expect(screen.queryByRole("status")).toBeNull();
    } else if (state === "failed") {
      expect(screen.getByRole("alert").textContent).toContain(title);
    }
    if (tr === "github") {
      expect(document.body.textContent).not.toMatch(/Azure DevOps|work item/i);
    }
  });

  // The card is headed for what it holds -- "GitHub Issues", the collection
  // -- not "Backlog", which is what it was called
  // while the board was assumed to be its next stop.
  it("on gh, all: the header names the collection, GitHub Issues", () => {
    tracker = "github";
    mount();
    expect(screen.getByText("GitHub Issues")).toBeTruthy();
  });

  it("on gh, assigned to me: the header and the empty state name the issues", () => {
    tracker = "github";
    workAnswer = { data: { count: 0, items: [] } };
    mount();
    fireEvent.click(
      within(screen.getByRole("radiogroup", { name: "Assignee" })).getByRole("radio", {
        name: chipName("me"),
      }),
    );
    expect(screen.getByText("GitHub issues assigned to me")).toBeTruthy();
    expect(screen.getByText("No GitHub issues assigned to you")).toBeTruthy();
    expect(
      screen.getByText("Issues assigned to you in GitHub show up here, ready to become a card."),
    ).toBeTruthy();
  });

  it("on ADO the row's pickup says Make a card, as it does on gh", async () => {
    tracker = "ado";
    mount();
    fireEvent.click(screen.getByRole("button", { name: `Actions for ${ITEM.title}` }));
    const items = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
    expect(items).toEqual(["Make a card", "Resolve work item"]);
  });
});

// The ledger, both halves of it. Three chip groups, three controls:
// state and assignee are asked of the agent, worked-by filters the list.
describe("the Issues tab's chip groups", () => {
  const group = (name: string) => screen.getByRole("radiogroup", { name });
  const chip = (g: string, name: string) =>
    within(group(g)).getByRole("radio", { name: chipName(name) });

  it("opens on today's view -- open issues, assigned to all -- and asks for nothing closed", () => {
    tracker = "github";
    mount();
    expect(chip("Status", "open").getAttribute("aria-checked")).toBe("true");
    expect(chip("Assignee", "assigned to all").getAttribute("aria-checked")).toBe("true");
    expect(lastArg).toEqual({ all: true, state: "open" });
  });

  it("state and assignee are two controls, and each choice is asked of the agent", () => {
    tracker = "github";
    mount();
    fireEvent.click(chip("Status", "closed"));
    expect(lastArg).toEqual({ all: true, state: "closed" });
    fireEvent.click(chip("Assignee", "me"));
    expect(lastArg).toEqual({ all: false, state: "closed" });
    fireEvent.click(chip("Status", "all issues"));
    expect(lastArg).toEqual({ all: false, state: "all" });
  });

  it("the choice is kept in the address, and read back from it", () => {
    tracker = "github";
    const first = mount();
    fireEvent.click(chip("Status", "closed"));
    fireEvent.click(chip("Assignee", "me"));
    expect(screen.getByTestId("where").textContent).toBe("/backlog?state=closed&assignee=me");
    first.unmount();
    mount({}, "/backlog?state=closed&assignee=me");
    expect(chip("Status", "closed").getAttribute("aria-checked")).toBe("true");
    expect(chip("Assignee", "me").getAttribute("aria-checked")).toBe("true");
    expect(lastArg).toEqual({ all: false, state: "closed" });
  });

  it("the path carries each axis only when it is not the default", () => {
    expect(workItemsPath()).toBe("work-items");
    expect(workItemsPath({ all: true, state: "open" })).toBe("work-items?all=1");
    expect(workItemsPath({ all: true, state: "closed" })).toBe("work-items?all=1&state=closed");
    expect(workItemsPath({ all: false, state: "all" })).toBe("work-items?state=all");
  });

  it("a closed row wears its state and still opens the reading room", () => {
    tracker = "github";
    workAnswer = {
      data: {
        count: 1,
        items: [{ ...ITEM, id: 12, title: "an old one", state: "closed", closed: "2026-09-20" }],
      },
    };
    mount();
    expect(screen.getByText("closed 2026-09-20")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Open the issue" }));
    expect(screen.getByTestId("where").textContent).toBe("/issue/12?repo=toolkit");
  });

  it("an empty closed view says so, names the filter, and the chips stay reachable", () => {
    tracker = "github";
    workAnswer = { data: { count: 0, items: [] } };
    mount({}, "/backlog?state=closed");
    expect(screen.getByText("No closed GitHub issues")).toBeTruthy();
    expect(screen.getByText("closed issues · assigned to all")).toBeTruthy();
    expect(chip("Status", "open")).toBeTruthy();
  });

  describe("worked by", () => {
    const items: WorkItemInfo[] = [
      { ...ITEM, id: 1, title: "one for sonnet", worker: "sonnet" },
      { ...ITEM, id: 2, title: "one for haiku", worker: "haiku" },
      { ...ITEM, id: 3, title: "one for opus", worker: "opus" },
      { ...ITEM, id: 4, title: "one for fable", worker: "fable" },
      { ...ITEM, id: 5, title: "one for nobody" },
    ];

    it("the chips are the labels present: opus, fable, sonnet lead, a fourth follows", () => {
      tracker = "github";
      workAnswer = { data: { count: items.length, items } };
      mount();
      const labels = within(group("Model"))
        .getAllByRole("radio")
        .map((r) => r.textContent);
      expect(labels).toEqual(["all5", "opus1", "fable1", "sonnet1", "haiku1"]);
    });

    it("every row wears its worker, so the list shows who gets what", () => {
      tracker = "github";
      workAnswer = { data: { count: 3, items: items.slice(0, 3) } };
      mount();
      for (const w of ["sonnet", "haiku", "opus"]) {
        // one chip in the group, one on the row
        expect(screen.getAllByText(w).length).toBe(2);
      }
    });

    it("choosing one filters the list and is kept in the address", () => {
      tracker = "github";
      workAnswer = { data: { count: items.length, items } };
      const first = mount();
      fireEvent.click(chip("Model", "fable"));
      expect(screen.getByText("one for fable")).toBeTruthy();
      expect(screen.queryByText("one for opus")).toBeNull();
      expect(screen.getByTestId("where").textContent).toBe("/backlog?worker=fable");
      first.unmount();
      mount({}, "/backlog?worker=fable");
      expect(chip("Model", "fable").getAttribute("aria-checked")).toBe("true");
      expect(screen.queryByText("one for opus")).toBeNull();
    });

    it("no worker labels, no group -- and a worker in the address the list lost reads as all", () => {
      tracker = "github";
      mount({}, "/backlog?worker=opus");
      expect(screen.queryByRole("radiogroup", { name: "Model" })).toBeNull();
      expect(screen.getByText(ITEM.title)).toBeTruthy();
    });
  });

  it("on ADO there are no chip groups", () => {
    tracker = "ado";
    mount();
    expect(screen.queryByRole("radiogroup")).toBeNull();
    expect(lastArg).toBeUndefined();
  });
});

// The Issues filters live in the filter drawer; the tab says what they
// are set to in one line, and search reaches the issues.
describe("the Issues filters, in the bar", () => {
  const rows: WorkItemInfo[] = [
    {
      ...ITEM,
      id: 12,
      title: "Bug: the drawer hides the search",
      type: "Bug",
      labels: ["bug", "p2"],
      sprint: "Next three",
    },
    {
      ...ITEM,
      id: 112,
      title: "Feature: milestones on Stats",
      type: "Feature",
      labels: ["enhancement"],
      worker: "opus",
    },
    { ...ITEM, id: 7, title: "A plain one", type: "Issue", labels: [] },
  ];
  const shown = () => Array.from(document.querySelectorAll("strong")).map((s) => s.textContent);
  const chip = (g: string, name: string) =>
    within(screen.getByRole("radiogroup", { name: g })).getByRole("radio", {
      name: chipName(name),
    });

  // A severity badge wears its rank's colour, whatever the name: the ceremony's list
  // is /env's triageSeverities, the shipped names when an older agent sends none.
  describe("the severity badges", () => {
    const sevBadge = (name: string) =>
      screen.getAllByText(name).find((el) => el.classList.contains("fui-Badge"))?.className;
    const withLabel = (label: string): WorkItemInfo[] => [{ ...rows[0], labels: ["bug", label] }];

    afterEach(() => {
      triageSeverities = undefined;
    });

    it.each<[string, string[] | undefined]>([
      ["the shipped ceremony", ["p1", "p2", "p3", "p4"]],
      ["an older agent", undefined],
    ])("%s: p2 is the second rank, as it always was", (_n, sent) => {
      tracker = "github";
      triageSeverities = sent;
      workAnswer = { data: { count: 1, items: withLabel("p2") } };
      mount();
      const shipped = sevBadge("p2");
      expect(shipped).toBeTruthy();
      cleanup();
      triageSeverities = ["crit", "high", "med", "low"];
      workAnswer = { data: { count: 1, items: withLabel("high") } };
      mount();
      expect(sevBadge("high")).toBe(shipped);
    });

    it("a label the list does not name wears no severity badge", () => {
      tracker = "github";
      triageSeverities = ["crit", "high", "med", "low"];
      workAnswer = { data: { count: 1, items: withLabel("p2") } };
      mount();
      expect(
        screen.queryAllByText("p2").filter((el) => el.classList.contains("fui-Badge")),
      ).toEqual([]);
    });
  });

  it("the list itself holds no chip: one summary line says what the drawer shows", () => {
    tracker = "github";
    render(
      <MemoryRouter>
        <MyWork />
      </MemoryRouter>,
    );
    expect(screen.queryByRole("radiogroup")).toBeNull();
    expect(screen.getByText("open issues · assigned to all")).toBeTruthy();
  });

  it("a choice made in the drawer is the list's, and the summary names it", () => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    mount();
    fireEvent.click(chip("Priority", "p2"));
    expect(shown()).toEqual(["Bug: the drawer hides the search"]);
    expect(screen.getByText("open issues · assigned to all · p2")).toBeTruthy();
    fireEvent.click(chip("Priority", "any priority"));
    fireEvent.click(chip("Type", "feat"));
    expect(shown()).toEqual(["Feature: milestones on Stats"]);
    fireEvent.click(chip("Type", "any kind"));
    fireEvent.click(chip("Milestone", "Next three"));
    expect(shown()).toEqual(["Bug: the drawer hides the search"]);
  });

  it("the label choices are kept in the address, like the chip groups", () => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    const first = mount();
    fireEvent.click(chip("Type", "bug"));
    expect(screen.getByTestId("where").textContent).toBe("/backlog?kind=bug");
    first.unmount();
    mount({}, "/backlog?kind=bug");
    expect(chip("Type", "bug").getAttribute("aria-checked")).toBe("true");
    expect(shown()).toEqual(["Bug: the drawer hides the search"]);
  });

  it.each([
    ["12", ["Bug: the drawer hides the search"]],
    ["#112", ["Feature: milestones on Stats"]],
    ["1", []], // a number is an id, never a substring
    ["drawer search", ["Bug: the drawer hides the search"]], // words, any order
    ["p2", ["Bug: the drawer hides the search"]], // a label is searchable
    ["opus", ["Feature: milestones on Stats"]], // so is the worker
  ])("search %s reaches the issues", (text, want) => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    mount({}, `/backlog?q=${encodeURIComponent(text)}`);
    expect(shown()).toEqual(want);
  });

  // While the list is narrowed in the browser, its count says so: "1 of 3", the second
  // number what the agent's query returned. The agent's own axes narrow nothing here.
  it.each([
    ["/backlog", "3"],
    ["/backlog?state=closed", "3"],
    ["/backlog?assignee=me", "3"],
    ["/backlog?kind=bug", "1 of 3"],
    ["/backlog?sev=p2&kind=bug", "1 of 3"],
    ["/backlog?q=feature", "1 of 3"],
    ["/backlog?kind=bogus", "3"],
    ["/backlog?worker=opus&kind=issue", "0 of 3"],
  ])("at %s the header count reads %s", (path, want) => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    const { container } = mount({}, path);
    expect(container.querySelector("[data-panel-count]")?.textContent).toBe(want);
  });

  it("on ADO the Issues' choices do not reach it: its search narrows it, said as x of y", () => {
    tracker = "ado";
    workAnswer = { data: { count: rows.length, items: rows } };
    const { container } = mount({ filter: "Bug" }, "/backlog?kind=bug&workState=All");
    expect(container.querySelector("[data-panel-count]")?.textContent).toBe(`1 of ${rows.length}`);
  });

  it("a lane or repo chosen for the cards never empties the Issues", () => {
    tracker = "github";
    workAnswer = { data: { count: rows.length, items: rows } };
    mount({ activeRepo: "somewhere-else" }, "/backlog?workState=New");
    expect(shown()).toHaveLength(3);
  });
});

// The Issues list has no description to show, so the panel is compact: every
// item is the title line and the meta band, with no empty band between. The
// panel is one fixed height on both trackers, so a page is what fits: five.
describe("the Issues list, as a compact list panel", () => {
  const many: WorkItemInfo[] = Array.from({ length: 12 }, (_, i) => ({
    ...ITEM,
    id: i + 1,
    title: `Issue ${i + 1}`,
  }));
  const panel = (container: HTMLElement) =>
    container.querySelector<HTMLElement>("[data-panel-kind]")!;

  it.each(["github", "ado"])("on %s: five compact items a page, the pager at the foot", (t) => {
    tracker = t;
    workAnswer = { data: { count: many.length, items: many } };
    const { container } = mount();
    expect(panel(container).getAttribute("data-panel-density")).toBe("compact");
    expectListPanelShape(panel(container), {
      titles: many.slice(0, 5).map((i) => i.title),
      total: 12,
    });
    expect(panel(container).querySelector("[data-row-description]")).toBeNull();
    expect(screen.getByText("Page 1 of 3")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Next page" }));
    expectListPanelShape(panel(container), {
      titles: many.slice(5, 10).map((i) => i.title),
      total: 12,
    });
  });

  it("a short list is the same panel: two items, the same height bounds, no pager", () => {
    tracker = "github";
    workAnswer = { data: { count: 2, items: many.slice(0, 2) } };
    const { container } = mount();
    expectListPanelShape(panel(container), { titles: ["Issue 1", "Issue 2"], total: 2 });
  });
});

// The agent answered, and what it said is that Azure DevOps did not: `ok`
// false. A failed read is drawn as unanswered, a polite status with the agent's
// one sentence, never as "nothing assigned to you" with tool output under it;
// an answer with nothing in it is the plain empty state.
describe("on ADO, a read that failed is a failure, and an empty answer is empty", () => {
  // The agent's sentence is the agent's; the panel draws whatever it says.
  const SIGN_IN = "The tracker did not answer: a stand-in sentence, then `some-tool --flag`.";

  it("ok false: a status, not an alert, the agent's sentence, no tool output", () => {
    tracker = "ado";
    workAnswer = { data: { count: 0, items: [], reason: SIGN_IN, ok: false } };
    mount();
    expect(screen.queryByRole("alert")).toBeNull();
    const state = screen.getByRole("status");
    expect(within(state).getByText("Could not load the ADO work items")).toBeTruthy();
    // The backtick span is inline code: the words are there, the backticks are not.
    const code = state.querySelector("code");
    expect(code?.textContent).toBe("some-tool --flag");
    expect(state.textContent).toContain("a stand-in sentence, then some-tool --flag.");
    expect(state.textContent).not.toContain("`");
    expect(screen.queryByText("No ADO work items assigned to you")).toBeNull();
    expect(document.body.textContent).not.toMatch(/boards query|exit code/);
  });

  it("ok false: no count reads 0", () => {
    tracker = "ado";
    workAnswer = { data: { count: 0, items: [], reason: SIGN_IN, ok: false } };
    mount();
    expect(document.querySelector("[data-panel-count]")).toBeNull();
  });

  it("an agent that did not answer: no count reads 0 either", () => {
    tracker = "ado";
    workAnswer = { error: { status: 500 } };
    mount();
    expect(document.querySelector("[data-panel-count]")).toBeNull();
  });

  it("an empty answer keeps its count", () => {
    tracker = "ado";
    workAnswer = { data: { count: 0, items: [], reason: null, ok: true } };
    mount();
    expect(document.querySelector("[data-panel-count]")?.textContent).toBe("0");
  });

  it("ok false with no sentence still reads as a failure", () => {
    tracker = "ado";
    workAnswer = { data: { count: 0, items: [], ok: false } };
    mount();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(
      within(screen.getByRole("status")).getByText("Could not load the ADO work items"),
    ).toBeTruthy();
  });

  it("no address to ask: the plain empty state, neither an alert nor a status", () => {
    tracker = "ado";
    workAnswer = { error: { status: 503 } };
    mount();
    expect(screen.getByText("Azure DevOps is not set up")).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.queryByRole("status")).toBeNull();
  });

  it("an agent that did not answer is still announced as an alert", () => {
    tracker = "ado";
    workAnswer = { error: { status: 500 } };
    mount();
    expect(
      within(screen.getByRole("alert")).getByText("Could not load the ADO work items"),
    ).toBeTruthy();
  });

  it("an empty answer: the plain empty state, no error tone", () => {
    tracker = "ado";
    workAnswer = { data: { count: 0, items: [], reason: null, ok: true } };
    mount();
    expect(screen.getByText("No ADO work items assigned to you")).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("an explained empty answer keeps its reason under the empty state", () => {
    tracker = "ado";
    const why = "No projects configured for demo: add `projects` to the org in hub.json.";
    workAnswer = { data: { count: 0, items: [], reason: why, ok: true } };
    mount();
    expect(screen.getByText("No ADO work items assigned to you")).toBeTruthy();
    expect(screen.getByText(why)).toBeTruthy();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("on gh, ok false keeps the stated reason under the empty state, as before", () => {
    tracker = "github";
    const why = "o/r: gh did not answer (TimeoutExpired)";
    workAnswer = { data: { count: 0, items: [], reason: why, ok: false } };
    mount();
    expect(screen.getByText("No open GitHub issues")).toBeTruthy();
    expect(screen.getByText(why)).toBeTruthy();
  });
});

// A row whose item already has a card says so, and its menu opens the card
// instead of offering to make one. The match is by id, over the shared table
// (fixtures/card-for-item.json, which cardForItem.test.ts holds row by row).
describe("a row whose item has a card", () => {
  const CARDS = cardTable.cards as unknown as PromptInfo[];
  const chips = () =>
    Array.from(document.querySelectorAll("[title^='Has a card:']")).map((b) => b.textContent);
  const rowsFor = (ids: number[]): WorkItemInfo[] =>
    ids.map((id) => ({
      ...ITEM,
      id,
      title: `Item ${id}`,
      url: `https://github.com/johnfrog76/toolkit/issues/${id}`,
    }));
  // On GitHub a card matches only through its issue URL, as NewPrompt writes it:
  // the table's cards, each linked to its id's issue in the rows' repo.
  const withIssueUrls = (cards: PromptInfo[]): PromptInfo[] =>
    cards.map((c) => ({
      ...c,
      ado_url: c.id ? `https://github.com/johnfrog76/toolkit/issues/${c.id}` : null,
    }));

  it.each(["github", "ado"])(
    "on %s: of five assigned items, the two with a card show the chip and offer Open card",
    async (t) => {
      tracker = t;
      statusPrompts = withIssueUrls(CARDS);
      // 141 and 402 have cards; 1411 contains 141, 14 is inside it, 139 is a slug's number.
      const rows = rowsFor([141, 1411, 14, 402, 139]);
      workAnswer = { data: { count: rows.length, items: rows } };
      mount();
      expect(chips()).toEqual(["card", "card"]);
      const menuOf = async (title: string) => {
        fireEvent.click(screen.getByRole("button", { name: `Actions for ${title}` }));
        const words = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
        fireEvent.keyDown(document.activeElement ?? document.body, { key: "Escape" });
        return words;
      };
      for (const id of [141, 402]) {
        const words = await menuOf(`Item ${id}`);
        expect(words).toContain("Open card");
        expect(words).not.toContain("Make a card");
      }
      for (const id of [1411, 14, 139]) {
        const words = await menuOf(`Item ${id}`);
        expect(words).toContain("Make a card");
        expect(words).not.toContain("Open card");
      }
    },
  );

  it("the chip wears Open card's document icon, decorative, so its text is still just card", () => {
    tracker = "ado";
    statusPrompts = CARDS;
    workAnswer = { data: { count: 1, items: rowsFor([141]) } };
    mount();
    const chip = document.querySelector("[title^='Has a card:']")!;
    expect(chip.textContent).toBe("card");
    const svg = chip.querySelector("svg");
    expect(svg).not.toBeNull();
    expect(svg!.getAttribute("aria-hidden")).toBe("true");
  });

  it("Open card opens the card's page, by its filename", async () => {
    tracker = "github";
    statusPrompts = withIssueUrls(CARDS);
    workAnswer = { data: { count: 1, items: rowsFor([144]) } };
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Item 144" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Open card" }));
    expect(screen.getByTestId("where").textContent).toBe("/prompts/US-144-sign-up-flow.md");
  });

  it("every row of the table: the chip where the table names a card, none where it names none", () => {
    tracker = "ado";
    statusPrompts = CARDS;
    for (const r of cardTable.rows) {
      workAnswer = { data: { count: 1, items: rowsFor([r.item]) } };
      const { unmount } = mount();
      expect([r.item, chips().length]).toEqual([r.item, r.card ? 1 : 0]);
      unmount();
    }
  });

  it("a Space reading two repos: a's card marks a's #12 only, and b's #12 keeps Make a card", async () => {
    tracker = "github";
    statusPrompts = cardTable.github.cards as unknown as PromptInfo[];
    const rows: WorkItemInfo[] = ["a", "b"].map((repo) => ({
      ...ITEM,
      id: 12,
      title: `Issue ${repo}#12`,
      project: repo,
      url: `https://github.com/owner/${repo}/issues/12`,
    }));
    workAnswer = { data: { count: 2, items: rows } };
    mount();
    expect(chips()).toEqual(["card"]);
    fireEvent.click(screen.getByRole("button", { name: "Actions for Issue b#12" }));
    const words = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
    expect(words[0]).toBe("Make a card");
    fireEvent.keyDown(document.activeElement ?? document.body, { key: "Escape" });
    fireEvent.click(screen.getByRole("button", { name: "Actions for Issue a#12" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Open card" }));
    expect(screen.getByTestId("where").textContent).toBe("/prompts/12-fix-a.md");
  });

  it("with no card list yet, every row keeps Make a card", async () => {
    tracker = "github";
    statusPrompts = [];
    mount();
    expect(chips()).toEqual([]);
    fireEvent.click(screen.getByRole("button", { name: `Actions for ${ITEM.title}` }));
    const items = (await screen.findAllByRole("menuitem")).map((m) => m.textContent);
    expect(items[0]).toBe("Make a card");
  });
});

// On an Azure DevOps Space My Work opens on Active -- the tracker's own word for
// work being worked on -- with every other state one click away. The choice is
// the address's: never written while it is the default, read back on a reload.
describe("on ADO, My Work opens on Active", () => {
  const wi = (id: number, state: string): WorkItemInfo => ({
    ...ITEM,
    id,
    title: `Item ${id}`,
    state,
    type: "Bug",
    url: `https://dev.azure.com/o/p/_workitems/edit/${id}`,
  });
  const count = () => document.querySelector("[data-panel-count]")?.textContent;

  it("shows the active items, says x of y, has no dropdown, and writes nothing", () => {
    tracker = "ado";
    workAnswer = { data: { count: 2, items: [wi(1, "Active"), wi(2, "New")] } };
    mount({}, "/");
    expect(screen.getByText("Item 1")).toBeTruthy();
    expect(screen.queryByText("Item 2")).toBeNull();
    expect(count()).toBe("1 of 2");
    expect(screen.queryByRole("combobox")).toBeNull();
    expect(screen.getByTestId("where").textContent).toBe("/");
  });

  it("reads the Work state from the address: All, or another state", () => {
    tracker = "ado";
    workAnswer = { data: { count: 2, items: [wi(1, "Active"), wi(2, "New")] } };
    const r = mount({}, "/?workState=All");
    expect(screen.getByText("Item 2")).toBeTruthy();
    expect(count()).toBe("2");
    r.unmount();
    mount({}, "/?workState=New");
    expect(screen.queryByText("Item 1")).toBeNull();
    expect(screen.getByText("Item 2")).toBeTruthy();
  });

  it("nothing active: says so, how many are in all states, and Show all states sets the axis", async () => {
    tracker = "ado";
    workAnswer = { data: { count: 5, items: [1, 2, 3, 4, 5].map((n) => wi(n, "New")) } };
    mount({}, "/");
    expect(screen.getByText("Nothing active right now")).toBeTruthy();
    expect(screen.getByText("5 work items in all states.")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Show all states" }).className).toBe(
      buttonClassFor({ appearance: "outline", size: "small" }),
    );
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Show all states" }));
      await new Promise((r) => requestAnimationFrame(() => r(null)));
    });
    expect(screen.getByTestId("where").textContent).toBe("/?workState=All");
    expect(screen.getByText("Item 3")).toBeTruthy();
    // The button that was clicked is gone; the focus is on the bar's Filters button.
    expect(document.activeElement).toBe(screen.getByRole("button", { name: "Filters" }));
  });

  it("one work item is singular", () => {
    tracker = "ado";
    workAnswer = { data: { count: 1, items: [wi(1, "New")] } };
    mount({}, "/");
    expect(screen.getByText("1 work item in all states.")).toBeTruthy();
  });

  it("a project filter that empties it first is the filter's state, as before", () => {
    tracker = "ado";
    workAnswer = { data: { count: 2, items: [wi(1, "Active"), wi(2, "New")] } };
    mount({ activeRepo: "elsewhere" }, "/");
    expect(
      screen.getByText('No work items with Project "elsewhere" and Work state "Active"'),
    ).toBeTruthy();
    expect(screen.getByText("2 hidden by the filters.")).toBeTruthy();
    expect(screen.queryByText("Nothing active right now")).toBeNull();
    expect(screen.queryByRole("button", { name: "Show all states" })).toBeNull();
  });

  // The empty state names every filter that hides a row the search would show
  // (filteredEmpty.ts): with a search alone it reads as it always did.
  it("a search and a state that both hide rows are both named", () => {
    tracker = "ado";
    workAnswer = {
      data: { count: 2, items: [wi(1, "Active"), { ...wi(2, "New"), title: "login fails" }] },
    };
    mount({ filter: "login" }, "/?workState=Resolved");
    // The query reads any whitespace as one space; the drawn text holds the pair together.
    const title = screen.getByText('No work items matching "login" with Work state "Resolved"');
    expect(title.textContent).toBe(
      'No work items matching "login" with Work\u00A0state\u00A0"Resolved"',
    );
    expect(screen.getByText("2 hidden by the filter.")).toBeTruthy();
  });

  it("a search that matches nothing is named alone, in the words it always had", () => {
    tracker = "ado";
    workAnswer = { data: { count: 2, items: [wi(1, "Active"), wi(2, "New")] } };
    mount({ filter: "login" }, "/?workState=Resolved");
    expect(screen.getByText('No work items matching "login"')).toBeTruthy();
    expect(screen.getByText("2 hidden by the filter.")).toBeTruthy();
  });

  it("a process with no Active state still opens on Active (a known gap)", () => {
    tracker = "ado";
    workAnswer = { data: { count: 1, items: [wi(1, "Committed")] } };
    mount({}, "/");
    expect(screen.getByText("Nothing active right now")).toBeTruthy();
  });
});
