import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import type { HubSync } from "../../shell/api";
import { HubSyncRow, SYNC_VERB } from "./HubSyncRow";
import { OFF_WORDS } from "./hubSync";

// The Environment panel's Store sync card: under git it fetches once when the
// page opens, offers Sync the hub beside (never inside) the card's own button,
// and shows what the verb said; under none it reads Off and draws no button and
// no numbers. Its `›` opens Settings at storeSync.

const check = jest.fn();
const runCommand = jest.fn();
jest.mock("../../shell/api", () => ({
  useCheckHubSyncMutation: () => [check, { isLoading: false }],
}));
jest.mock("./api.ado", () => ({
  useRunCommandMutation: () => [runCommand, { isLoading: false }],
}));
const openSettings = jest.fn();
jest.mock("../../shell/cards", () => ({
  useOpenSettings: () => openSettings,
}));

function block(over: Partial<HubSync>): HubSync {
  return {
    storeSync: "git",
    state: "on",
    ahead: 1,
    behind: null,
    checkedAt: null,
    checkFailed: null,
    checking: false,
    error: null,
    ...over,
  };
}

function draw(sync: HubSync) {
  return render(
    <MemoryRouter>
      <HubSyncRow sync={sync} />
    </MemoryRouter>,
  );
}

beforeEach(() => {
  check.mockReset();
  runCommand.mockReset();
});

describe("under storeSync git", () => {
  it("fetches once when the page opens, not again on a re-render", () => {
    const { rerender } = draw(block({}));
    rerender(
      <MemoryRouter>
        <HubSyncRow sync={block({ checking: true })} />
      </MemoryRouter>,
    );
    expect(check).toHaveBeenCalledTimes(1);
    expect(check).toHaveBeenCalledWith();
  });

  it("shows ahead at once, and has not checked yet before the fetch answers", () => {
    draw(block({ ahead: 2 }));
    expect(screen.getByTestId("hub-sync-row").textContent).toMatch(
      /git · ahead by 2 and not checked against the remote yet/,
    );
  });

  it("its › opens Settings at storeSync, and Sync the hub is a sibling of that button", () => {
    draw(block({}));
    const open = screen.getByRole("button", { name: "Open Store sync settings" });
    const sync = screen.getByRole("button", { name: "Sync the hub" });
    expect(open.contains(sync)).toBe(false);
    fireEvent.click(open);
    expect(openSettings).toHaveBeenCalledWith("storeSync");
    expect(runCommand).not.toHaveBeenCalled();
  });

  it("names nothing a failure: a behind hub is drawn in the plain colour", () => {
    draw(block({ ahead: 0, behind: 2, checkedAt: "2026-12-04T13:36:00Z" }));
    const row = screen.getByTestId("hub-sync-row");
    expect(row.textContent).toMatch(/git · behind by 2, checked \d\d:\d\d/);
    expect(row.textContent).not.toContain("✗");
  });

  it("runs the Sync verb and shows its answer in its own words, then checks past the cache", async () => {
    runCommand.mockReturnValue({
      unwrap: () =>
        Promise.resolve({
          command: SYNC_VERB,
          status: "success",
          exit_code: 0,
          output:
            "Syncing prompts repo (/hub)...\nRebase failed - aborting to leave repo unchanged.\n",
          error: null,
          duration: 10,
        }),
    });
    draw(block({}));
    fireEvent.click(screen.getByText("Sync the hub"));
    await waitFor(() => expect(screen.getByTestId("hub-sync-answer")).toBeTruthy());
    expect(runCommand).toHaveBeenCalledWith({ name: "Sync" });
    expect(screen.getByTestId("hub-sync-answer").textContent).toBe(
      "Syncing prompts repo (/hub)...\nRebase failed - aborting to leave repo unchanged.",
    );
    expect(check).toHaveBeenLastCalledWith({ refresh: true });
  });

  it("says the agent did not answer when the bridge call itself fails", async () => {
    runCommand.mockReturnValue({ unwrap: () => Promise.reject(new Error("network")) });
    draw(block({}));
    fireEvent.click(screen.getByText("Sync the hub"));
    await waitFor(() =>
      expect(screen.getByTestId("hub-sync-answer").textContent).toMatch(/agent did not answer/),
    );
  });
});

describe("under storeSync none", () => {
  it("says what carries the folder, and draws no button and no numbers", () => {
    draw({ ...block({}), state: "off", storeSync: "none", ahead: null });
    const row = screen.getByTestId("hub-sync-row");
    // The drawn line is Off; the whole sentence is the description.
    expect(row.querySelector("[title]")?.textContent).toBe("Off");
    expect(row.textContent).toContain(`none -- ${OFF_WORDS}`);
    expect(screen.queryByText("Sync the hub")).toBeNull();
    expect(screen.queryByText(/ahead|behind/)).toBeNull();
    expect(check).not.toHaveBeenCalled();
  });
});
