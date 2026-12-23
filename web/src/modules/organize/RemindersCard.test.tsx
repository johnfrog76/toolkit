import { Input } from "@fluentui/react-components";
import { fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { RemindersCard } from "./RemindersCard";
import type { Reminder } from "./api.organize";
import { rulesOf } from "../../shell/kinds/panelShapeAssert";

// A reminder's ref, as the panel draws it: a ref the agent resolved to a card in
// current/ is named on the item and opens from its menu; one resolved to an
// archived card is named and has nothing to open (the card page reads
// current/); any other ref stays in the tag as written. And both dialogs carry
// a Ref field with Source.

const navigate = jest.fn();
jest.mock("react-router", () => ({
  ...jest.requireActual("react-router"),
  useNavigate: () => navigate,
}));

const runReminders = jest.fn();
const runNewReminder = jest.fn();
let items: Reminder[] = [];
let readFails = false;

// The card's hub-sync foot line reads /env from the shell's cache; these cases
// are about reminders, so the env says nothing about sync and the line is absent.
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({ data: undefined }),
}));

jest.mock("./api.organize", () => ({
  useGetRemindersQuery: () => ({
    data: {
      count: items.length,
      buckets: { overdue: 0, today: 0, upcoming: items.length },
      items,
      asOf: "2026-09-23T10:00",
    },
    isLoading: false,
    isError: readFails,
    isFetching: false,
    refetch: jest.fn(),
  }),
  useRunRemindersMutation: () => [runReminders, { isLoading: false }],
  useRunNewReminderMutation: () => [runNewReminder, { isLoading: false }],
}));

function reminder(id: string, extra: Partial<Reminder> = {}): Reminder {
  return {
    id,
    filename: `${id}-x.md`,
    title: `Reminder ${id}`,
    due: "",
    bucket: "upcoming",
    source: "ado",
    ref: "",
    created: "2026-09-20",
    card: null,
    ...extra,
  };
}

const ok = (command: string) => ({
  unwrap: () =>
    Promise.resolve({
      command,
      status: "success",
      exit_code: 0,
      output: "",
      error: null,
      duration: 0,
    }),
});

function draw() {
  return render(
    <MemoryRouter>
      <RemindersCard />
    </MemoryRouter>,
  );
}

beforeEach(() => {
  runReminders.mockReset().mockImplementation(() => ok("Reminders"));
  runNewReminder.mockReset().mockImplementation(() => ok("NewReminder"));
  items = [];
  readFails = false;
});

// A failed read and a failed write are different facts: the reminders not
// loading loses nothing and is said in the neutral tone; an Archive refused is
// an act that did not happen, and keeps the red.
describe("a failure's tone", () => {
  const RED_TEXT = /colorPaletteRedForeground1/;
  const RED_BACK = /colorPaletteRedBackground1/;

  it("could not load: announced, the words as before, no red", () => {
    readFails = true;
    draw();
    const alert = screen.getByRole("alert");
    expect(within(alert).getByText("Could not load your reminders")).toBeTruthy();
    expect(within(alert).getByText("The agent did not answer. Nothing was read.")).toBeTruthy();
    expect(rulesOf(alert)).not.toMatch(RED_TEXT);
    expect(alert.getAttribute("style") ?? "").not.toMatch(RED_BACK);
  });

  it("an Archive refused: the error tone, red", async () => {
    items = [reminder("Q4TN")];
    runReminders.mockImplementation(() => ({
      unwrap: () =>
        Promise.resolve({
          command: "Reminders",
          status: "error",
          exit_code: 2,
          output: "",
          error: "No reminder Q4TN.",
          duration: 0,
        }),
    }));
    draw();
    fireEvent.click(screen.getByRole("button", { name: /Archive/ }));
    const alert = await screen.findByRole("alert");
    expect(alert.getAttribute("style") ?? "").toMatch(RED_BACK);
  });
});

describe("a reminder's ref", () => {
  it("names the card and opens it from the menu when it names a card in current/", async () => {
    items = [
      reminder("T6RA", {
        ref: "401",
        card: {
          id: "401",
          title: "Add retry",
          folder: "current",
          file: "Task401-add-retry.prompt.md",
        },
      }),
    ];
    draw();
    // An item's text is never a link: the card opens from the menu.
    expect(screen.queryByRole("link")).toBeNull();
    expect(screen.getByText("401 Add retry")).toBeTruthy();
    // The tag keeps the source; the ref is the card, not repeated in the tag.
    expect(screen.getByText("ado")).toBeTruthy();
    expect(screen.queryByText("ado 401")).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Reminder T6RA" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Open the card" }));
    expect(navigate).toHaveBeenCalledWith("/prompts/Task401-add-retry.prompt.md");
  });

  it("names an archived card and offers nothing to open", async () => {
    items = [
      reminder("T6RA", {
        ref: "388",
        card: {
          id: "388",
          title: "Old work",
          folder: "archive",
          file: "Task388-old-work.prompt.md",
        },
      }),
    ];
    draw();
    expect(screen.queryByRole("link")).toBeNull();
    expect(screen.getByText("388 Old work (done)")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Reminder T6RA" }));
    await screen.findByRole("menuitem", { name: "Edit" });
    expect(screen.queryByRole("menuitem", { name: "Open the card" })).toBeNull();
  });

  it("stays the plain tag it always was when it names no card", () => {
    items = [
      reminder("Q4TN", { ref: "41" }),
      reminder("W3X7", { ref: "daily at 09:00", source: "standup" }),
    ];
    draw();
    expect(screen.queryByRole("link")).toBeNull();
    expect(screen.getByText("ado 41")).toBeTruthy();
    expect(screen.getByText("standup daily at 09:00")).toBeTruthy();
  });

  it("is read as plain from an older agent that sends no card", () => {
    const older = reminder("Q4TN", { ref: "41" });
    delete older.card;
    items = [older];
    draw();
    expect(screen.getByText("ado 41")).toBeTruthy();
  });
});

// Fluent puts no size marker on an Input's root, only atomic style classes, so a
// dialog's Input is compared with a bare default one: same classes, same size.
function expectDefaultSizeInputs(dialog: HTMLElement) {
  const probe = render(
    <>
      <Input data-testid="bare" />
      <Input data-testid="off" disabled />
    </>,
  );
  const classOf = (id: string) => (probe.getByTestId(id).parentElement as HTMLElement).className;
  const [enabled, disabled] = [classOf("bare"), classOf("off")];
  probe.unmount();
  const inputs = Array.from(dialog.querySelectorAll<HTMLElement>(".fui-Input"));
  expect(inputs.length).toBeGreaterThan(0);
  for (const input of inputs) {
    const off = input.querySelector("input")?.disabled;
    expect(input.className).toBe(off ? disabled : enabled);
  }
}

// The open reminder dialog, once it can be used: its textboxes reachable by
// role, so every query after this one can stay synchronous. Why a Fluent
// dialog could stay aria-hidden under jsdom, and what stops it, is in
// web/tests/jest.layout.cjs.
async function openedDialog(): Promise<HTMLElement> {
  const dialog = await screen.findByRole("dialog");
  await within(dialog).findAllByRole("textbox");
  return dialog;
}

describe("the Ref field", () => {
  it("is in the New Reminder dialog, and what is typed there goes to NewReminder as -Ref", async () => {
    draw();
    fireEvent.click(screen.getByRole("button", { name: "New Reminder" }));
    const dialog = await openedDialog();
    fireEvent.change(within(dialog).getByRole("textbox", { name: /What/ }), {
      target: { value: "Chase the review" },
    });
    fireEvent.change(within(dialog).getByRole("textbox", { name: /Ref/ }), {
      target: { value: "K7M2" },
    });
    fireEvent.click(within(dialog).getByRole("button", { name: "Add reminder" }));
    await waitFor(() =>
      expect(runNewReminder).toHaveBeenCalledWith({
        params: ["-Title", "Chase the review", "-Ref", "K7M2"],
      }),
    );
  });

  it("is as wide as the New Reminder dialog's other inputs: a field of its own, not half a row", async () => {
    draw();
    fireEvent.click(screen.getByRole("button", { name: "New Reminder" }));
    const dialog = await openedDialog();
    const fieldOf = (name: RegExp) =>
      within(dialog).getByRole("textbox", { name }).closest(".fui-Field") as HTMLElement;
    const what = fieldOf(/What/);
    // Siblings of What in one column; a field inside a shared row would be half as wide.
    for (const name of [/Source/, /Ref/]) {
      expect(fieldOf(name).parentElement).toBe(what.parentElement);
    }
  });

  it("keeps the Edit dialog's Source and Ref in the same column as What: a field each, not half a row", async () => {
    items = [reminder("Q4TN", { ref: "41" })];
    draw();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Reminder Q4TN" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Edit" }));
    const dialog = await openedDialog();
    const fieldOf = (name: RegExp) =>
      within(dialog).getByRole("textbox", { name }).closest(".fui-Field") as HTMLElement;
    const what = fieldOf(/What/);
    for (const name of [/Source/, /Ref/]) {
      expect(fieldOf(name).parentElement).toBe(what.parentElement);
    }
  });

  it("draws every input in both reminder dialogs at the default size, like the app's other dialogs", async () => {
    items = [reminder("Q4TN", { ref: "41" })];
    draw();
    fireEvent.click(screen.getByRole("button", { name: "New Reminder" }));
    let dialog = await openedDialog();
    expect(dialog.querySelectorAll(".fui-Input").length).toBeGreaterThan(0);
    expectDefaultSizeInputs(dialog);
    fireEvent.click(within(dialog).getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    fireEvent.click(screen.getByRole("button", { name: "Actions for Reminder Q4TN" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Edit" }));
    dialog = await openedDialog();
    expect(dialog.querySelectorAll(".fui-Input").length).toBeGreaterThan(0);
    expectDefaultSizeInputs(dialog);
    // Two real dialogs, and every wait a by-role query: the suite's testTimeout
    // (jest.config.mjs) gives it the time a loaded runner needs.
  });

  // Closing New Reminder queues a pass of Fluent's focus layer (Tabster)
  // that hides whatever is outside the active modal, 250 ms on. The Edit
  // dialog opened inside that window must be the active modal by then: its
  // focus on a control inside it, and its fields still reachable once the
  // pass has run. Under jsdom without web/tests/jest.layout.cjs the dialog
  // focused its own surface, never became active, and the pass hid it.
  it("keeps the Edit dialog reachable when it opens just after New Reminder closes", async () => {
    items = [reminder("Q4TN", { ref: "41" })];
    draw();
    fireEvent.click(screen.getByRole("button", { name: "New Reminder" }));
    const added = await openedDialog();
    fireEvent.click(within(added).getByRole("button", { name: "Cancel" }));
    await waitFor(() => expect(screen.queryByRole("dialog")).toBeNull());
    fireEvent.click(screen.getByRole("button", { name: "Actions for Reminder Q4TN" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Edit" }));
    const dialog = await openedDialog();
    expect(document.activeElement).not.toBe(dialog);
    expect(dialog.contains(document.activeElement)).toBe(true);
    await new Promise((settled) => setTimeout(settled, 300));
    expect(dialog.getAttribute("aria-hidden")).toBeNull();
    expect(within(dialog).getAllByRole("textbox").length).toBeGreaterThan(0);
  });

  it("is in the Edit dialog, filled in, and an emptied ref is sent as an empty -Ref", async () => {
    items = [reminder("Q4TN", { ref: "41" })];
    draw();
    fireEvent.click(screen.getByRole("button", { name: "Actions for Reminder Q4TN" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Edit" }));
    const dialog = await openedDialog();
    const ref = within(dialog).getByRole("textbox", { name: /Ref/ }) as HTMLInputElement;
    expect(ref.value).toBe("41");
    fireEvent.change(ref, { target: { value: "" } });
    fireEvent.click(within(dialog).getByRole("button", { name: "Save" }));
    await waitFor(() =>
      expect(runReminders).toHaveBeenCalledWith({ params: ["-Id", "Q4TN", "-Ref", ""] }),
    );
  });
});
