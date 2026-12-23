import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter, useLocation } from "react-router";
import { PromptStatus } from "./PromptStatus";
import type { PromptInfo } from "./api.ado";
import { expectListPanelShape } from "../../shell/kinds/panelShapeAssert";

// Active Cards as a list panel: each prompt file is a card item -- its name,
// its kind and id, and its facts in the meta band with the checklist's
// progress -- one page of four, and Open the way into the card.
jest.mock("./ActionDialog", () => ({ ActionDialog: () => null }));
jest.mock("./useRemindAbout", () => ({
  useRemindAbout: () => ({ open: jest.fn(), dialog: null, added: null, clearAdded: jest.fn() }),
}));
jest.mock("./PlanCardDialog", () => ({
  usePlanCard: () => ({ open: jest.fn(), dialog: null, done: null, clearDone: jest.fn() }),
}));
jest.mock("./useBillableToggle", () => ({
  billableOutcomeMessage: () => "",
  useBillableToggle: () => ({
    toggle: jest.fn(),
    busyFile: null,
    outcome: null,
    clearOutcome: jest.fn(),
  }),
}));
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: { tracker: "github", cliPrefix: "tk", features: {} } }),
}));

let prompts: PromptInfo[] = [];
let failed = false;
const archive = jest.fn();
const preview = jest.fn();
const land = jest.fn();
const move = jest.fn();
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({
    data: failed ? undefined : { count: prompts.length, prompts },
    isLoading: false,
    isFetching: false,
    isError: failed,
    refetch: jest.fn(),
  }),
  useArchivePromptMutation: () => [archive],
  usePreviewLandMutation: () => [preview],
  useLandCardMutation: () => [land],
  useMoveCardMutation: () => [move],
}));

function card(n: number, over: Partial<PromptInfo> = {}): PromptInfo {
  return {
    file: `Task${n}-card.prompt.md`,
    name: `Card ${n}`,
    title: `Card ${n}`,
    type: "Task",
    id: String(n),
    status: "Active",
    sprint: "S1",
    modified: "2026-10-01",
    progress: "0/0",
    checked: 0,
    total: 0,
    billable: true,
    pr_url: null,
    ado_url: null,
    tracker: "none",
    cover: null,
    ...over,
  } as PromptInfo;
}

function Where() {
  return <span data-testid="where">{useLocation().pathname}</span>;
}

function mount(props: Parameters<typeof PromptStatus>[0] = {}) {
  return render(
    <MemoryRouter initialEntries={["/"]}>
      <PromptStatus {...props} />
      <Where />
    </MemoryRouter>,
  );
}

const panel = (container: HTMLElement) =>
  container.querySelector<HTMLElement>("[data-panel-kind]")!;

beforeEach(() => {
  prompts = [];
  failed = false;
  archive.mockReset();
  preview.mockReset();
  land.mockReset();
  move.mockReset();
});

describe("Active Cards, as a list panel", () => {
  it("four card items a page, the pager at the foot, the count the whole list", () => {
    prompts = Array.from({ length: 7 }, (_, i) => card(i + 1));
    const { container } = mount();
    expectListPanelShape(panel(container), {
      titles: ["Card 1", "Card 2", "Card 3", "Card 4"],
      total: 7,
    });
    expect(panel(container).querySelector("[data-panel-count]")!.textContent).toBe("7");
    fireEvent.click(screen.getByRole("button", { name: "Next page" }));
    expectListPanelShape(panel(container), {
      titles: ["Card 5", "Card 6", "Card 7"],
      total: 7,
    });
  });

  it("an item says what kind of thing it is and its id, and carries its facts in the meta band", () => {
    prompts = [
      card(141, {
        type: "Bug",
        status: "Code Review",
        tracker: "github",
        billable: false,
        checked: 3,
        total: 4,
        progress: "3/4",
        cover: "/api/cover/141.png",
      }),
    ];
    const { container } = mount();
    const [item] = expectListPanelShape(panel(container), { titles: ["Card 141"], total: 1 });
    expect(item.querySelector("[data-row-description]")!.textContent).toBe("Bug 141");
    const meta = item.querySelector("[data-row-meta]")!;
    expect(meta.textContent).toBe("3/4ghSprint: S1Modified: 2026-10-01Code ReviewNot billable");
    // The checklist's progress is the item's own slot: a bar and its count.
    expect(meta.querySelector("[role='progressbar']")).not.toBeNull();
    expect(screen.getByRole("img", { name: "Cover of Card 141" })).toBeTruthy();
  });

  it("a card with no checklist draws no bar", () => {
    prompts = [card(1)];
    mount();
    expect(screen.queryByRole("progressbar")).toBeNull();
  });

  it("Open is the way into the card; the title is text", () => {
    prompts = [card(1)];
    mount();
    fireEvent.click(screen.getByText("Card 1"));
    expect(screen.getByTestId("where").textContent).toBe("/");
    fireEvent.click(screen.getByRole("button", { name: "Open the card" }));
    expect(screen.getByTestId("where").textContent).not.toBe("/");
  });

  it("the page's Card lane narrows the list, says x of y, and a lane with no card says which", () => {
    prompts = [card(1), card(2, { status: "In Progress" })];
    const first = mount({ globalState: "In Progress" });
    expectListPanelShape(panel(first.container), { titles: ["Card 2"], total: 1 });
    expect(first.container.querySelector("[data-panel-count]")?.textContent).toBe("1 of 2");
    first.unmount();
    mount({ globalState: "Code Review" });
    expect(screen.getByText('No cards with Card lane "Code Review"')).toBeTruthy();
    expect(screen.getByText("2 hidden by the filter.")).toBeTruthy();
  });

  it("unnarrowed, the count is the number alone", () => {
    prompts = [card(1), card(2)];
    const { container } = mount();
    expect(container.querySelector("[data-panel-count]")?.textContent).toBe("2");
  });

  it("no cards, and a failed read, are two different sentences", () => {
    const first = mount();
    expect(screen.getByText("No cards in progress")).toBeTruthy();
    first.unmount();
    failed = true;
    mount();
    expect(screen.getByRole("alert").textContent).toContain("Could not load your cards");
  });
});

// The lane is the page's filter (Focus's bar, Card lane): the panel has no control of its own.
describe("Active Cards' lane", () => {
  it("has no dropdown in the panel", () => {
    prompts = [card(1)];
    failed = false;
    mount();
    expect(screen.queryByRole("combobox")).toBeNull();
  });
});

describe("Archive, from a card's menu", () => {
  const linked = () =>
    card(141, {
      name: "Add example export option",
      linked: true,
      tracker: "ado",
      ado_url: "https://dev.azure.com/o/p/_workitems/edit/141",
    });

  async function askArchive() {
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Add example export option" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: /^Archive/ }));
    return screen.findByRole("dialog");
  }

  it('asks Are you sure?, then Archive card "<title>"?, with Cancel and Archive', async () => {
    prompts = [linked()];
    const dialog = await askArchive();
    expect(dialog.textContent).toMatch(/Are you sure\?/);
    expect(dialog.textContent).toMatch(/Archive card "Add example export option"\?/);
    expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Archive" })).toBeTruthy();
    expect(screen.queryByRole("button", { name: /^(Submit|OK|Yes|Confirm)$/ })).toBeNull();
    expect(archive).not.toHaveBeenCalled();
  });

  it("the result line says what happened, in the question's words", async () => {
    prompts = [linked()];
    archive.mockReturnValue({
      unwrap: () =>
        Promise.resolve({
          command: "Archive",
          status: "success",
          exit_code: 0,
          output: null,
          error: null,
          duration: 1,
        }),
    });
    await askArchive();
    fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    await waitFor(() => expect(archive).toHaveBeenCalledWith({ file: "Task141-card.prompt.md" }));
    expect(
      await screen.findByText(`Archived "Add example export option". Work item #141 stays open.`),
    ).toBeTruthy();
  });

  const ok = (command: string) => ({
    unwrap: () =>
      Promise.resolve({
        command,
        status: "success",
        exit_code: 0,
        output: null,
        error: null,
        duration: 1,
      }),
  });

  it("a Code Review card offers no Land; its Archive lands it when the pull request merged", async () => {
    prompts = [{ ...linked(), status: "Code Review", pr_url: "https://example.test/pr/1" }];
    preview.mockReturnValue(ok("Land"));
    land.mockReturnValue({
      unwrap: async () => ({ ...(await ok("Land").unwrap()), output: "[RESULT] close=closed\n" }),
    });
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Add example export option" }));
    const items = (await screen.findAllByRole("menuitem")).map((m) => m.textContent ?? "");
    expect(items.some((t) => /^Land/.test(t))).toBe(false);
    fireEvent.click(screen.getByRole("menuitem", { name: /^Archive/ }));
    fireEvent.click(await screen.findByRole("button", { name: "Archive" }));
    await waitFor(() => expect(land).toHaveBeenCalledWith({ file: "Task141-card.prompt.md" }));
    expect(archive).not.toHaveBeenCalled();
    expect(
      await screen.findByText(`Archived "Add example export option". Work item #141 closed.`),
    ).toBeTruthy();
  });

  it("a later Move replaces the Archive's line rather than hiding behind it", async () => {
    prompts = [linked(), card(7, { name: "Other card" })];
    archive.mockReturnValue(ok("Archive"));
    move.mockReturnValue(ok("Move"));
    await askArchive();
    fireEvent.click(screen.getByRole("button", { name: "Archive" }));
    expect(await screen.findByText(/^Archived "Add example export option"/)).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Other card" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: /^Move to In Progress/ }));
    expect(await screen.findByText(/Moved Task7-card\.prompt\.md/)).toBeTruthy();
    expect(screen.queryByText(/^Archived "Add example export option"/)).toBeNull();
  });
});
