import { BRIDGE } from "../../shell/consts";
import { act, fireEvent, render, screen } from "@testing-library/react";
import { SpaceLifecycleDialog } from "./SpaceLifecycleDialog";
import type { SpaceInfo } from "../../shell/api";

// Retire and Remove from a Space's row: the house confirm over
// RetireSpace / RemoveSpace through the bridge. It asks "Are you sure?", then
// "Retire Space "<name>"?" or "Remove Space "<name>"?" and one sentence, with
// Cancel and the act's own verb. The verb's -WhatIf is shown before that verb
// can be pressed; a confirmed Remove carries -Force (the bridge
// cannot answer the verb's own question); a refusal stays in the dialog in the
// verb's words. The verbs themselves are tkTestToolkit -NewSpace's.
type Reply = {
  status: string;
  output: string | null;
  error: string | null;
  exit_code?: number;
};
let previewReply: Reply = { status: "success", output: "", error: null };
let runReply: Reply = { status: "success", output: "", error: null };
const previews: { verb: string; params: string[] }[] = [];
const runs: { verb: string; params: string[] }[] = [];
// Stable triggers, as RTK Query's are: the preview runs once, on open.
function mockPreview(arg: { verb: string; params: string[] }) {
  previews.push(arg);
  return {
    unwrap: () =>
      Promise.resolve({ command: arg.verb, exit_code: 0, duration: 1, ...previewReply }),
  };
}
function mockRun(arg: { verb: string; params: string[] }) {
  runs.push(arg);
  return {
    unwrap: () => Promise.resolve({ command: arg.verb, exit_code: 0, duration: 1, ...runReply }),
  };
}
jest.mock("./api.studio", () => ({
  usePreviewSpaceLifecycleMutation: () => [mockPreview, { isLoading: false }],
  useRunSpaceLifecycleMutation: () => [mockRun, { isLoading: false }],
}));

const ACME: SpaceInfo = { slug: "acme", name: "Acme", status: "active" };

async function mount(verb: "RetireSpace" | "RemoveSpace", onDone = jest.fn(), onClose = jest.fn()) {
  await act(async () => {
    render(
      <SpaceLifecycleDialog target={{ space: ACME, verb }} onClose={onClose} onDone={onDone} />,
    );
  });
  return { onDone, onClose };
}

const submit = (label: string) => screen.getByRole("button", { name: label }) as HTMLButtonElement;

beforeEach(() => {
  previews.length = 0;
  runs.length = 0;
  previewReply = { status: "success", output: "", error: null };
  runReply = { status: "success", output: "", error: null };
});

describe("retiring or removing a Space from its row", () => {
  it("Remove shows the verb's -WhatIf -- the key that goes, the folder that stays -- then runs with -Force", async () => {
    previewReply = {
      status: "success",
      output:
        "[WhatIf] tkConfig -Unset spaces.acme -Hub\n[WhatIf] its folder stays as it is: /hub/acme -- 3 cards (2 current, 1 archive)",
      error: null,
    };
    const { onDone } = await mount("RemoveSpace");
    expect(previews).toEqual([{ verb: "RemoveSpace", params: ["acme", "-WhatIf"] }]);
    expect(screen.getByTestId("space-lifecycle-preview").textContent).toContain(
      "3 cards (2 current, 1 archive)",
    );
    const dialog = screen.getByRole("dialog");
    expect(dialog.textContent).toMatch(/^Are you sure\?/);
    expect(dialog.textContent).toMatch(/Remove Space "Acme"\? Its cards stay in the hub\./);
    expect(screen.getByRole("button", { name: "Cancel" })).toBeTruthy();
    await act(async () => {
      fireEvent.click(submit("Remove"));
    });
    expect(runs).toEqual([{ verb: "RemoveSpace", params: ["acme", "-Force"] }]);
    expect(onDone).toHaveBeenCalledWith(`Removed Space "Acme". Its cards stay in the hub.`);
  });

  it("Retire runs the verb with the slug alone", async () => {
    previewReply = {
      status: "success",
      output: "[WhatIf] tkConfig -Set spaces.acme.status=archive -Hub",
      error: null,
    };
    const { onDone } = await mount("RetireSpace");
    const dialog = screen.getByRole("dialog");
    expect(dialog.textContent).toMatch(/^Are you sure\?/);
    expect(dialog.textContent).toMatch(
      /Retire Space "Acme"\? It moves under Archive, and its cards stay\./,
    );
    await act(async () => {
      fireEvent.click(submit("Retire"));
    });
    expect(runs).toEqual([{ verb: "RetireSpace", params: ["acme"] }]);
    expect(onDone).toHaveBeenCalledWith(
      `Retired Space "Acme". It is under Archive, and its cards stay.`,
    );
  });

  it("a refused preview is said in the verb's words, and Remove stays shut while Cancel works", async () => {
    previewReply = {
      status: "error",
      exit_code: BRIDGE.refusalExitCode,
      output: null,
      error:
        "Azure demo (azure-demo) ships in config.default.json, so it is the team's and cannot be removed -- only hidden or retired.",
    };
    const { onClose } = await mount("RemoveSpace");
    // A stated refusal is told plainly, not as an alert.
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("status").textContent).toContain("cannot be removed");
    expect(submit("Remove").disabled).toBe(true);
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    expect(onClose).toHaveBeenCalled();
    expect(runs).toEqual([]);
  });

  it("a refused run stays in the dialog, and nothing is said on the card", async () => {
    previewReply = { status: "success", output: "[WhatIf] x", error: null };
    runReply = {
      status: "error",
      exit_code: BRIDGE.refusalExitCode,
      output: null,
      error: "Acme (acme) is the Space you are in; switch to another before removing it.",
    };
    const { onDone } = await mount("RemoveSpace");
    await act(async () => {
      fireEvent.click(submit("Remove"));
    });
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByRole("status").textContent).toContain("the Space you are in");
    expect(onDone).not.toHaveBeenCalled();
  });

  it("closed, it draws nothing and asks nothing", async () => {
    await act(async () => {
      render(<SpaceLifecycleDialog target={null} onClose={jest.fn()} onDone={jest.fn()} />);
    });
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(previews).toEqual([]);
  });
});
