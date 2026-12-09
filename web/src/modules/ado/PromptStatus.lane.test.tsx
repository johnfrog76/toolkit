import { render, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { PromptStatus } from "./PromptStatus";
import type { PromptInfo } from "./api.ado";
import { STATUS } from "../../shell/consts";

// An item's lane badge names the lane the Board draws the card in, by the Board's
// own placement rule (laneFor): an Azure DevOps Space draws no Backlog lane, so a
// card whose file says Backlog sits in Active there and its badge says so -- by
// the Space's own name for that lane when it has one. A GitHub Space draws a
// Backlog lane, and the badge reads Backlog.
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

let env: { tracker: string; laneNames?: Record<string, string> } = { tracker: "github" };
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({
    data: {
      tracker: env.tracker,
      cliPrefix: "tk",
      features: {},
      config: { laneNames: env.laneNames },
    },
  }),
}));

let prompts: PromptInfo[] = [];
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({
    data: { count: prompts.length, prompts },
    isLoading: false,
    isFetching: false,
    isError: false,
    refetch: jest.fn(),
  }),
  useArchivePromptMutation: () => [jest.fn()],
  usePreviewLandMutation: () => [jest.fn()],
  useLandCardMutation: () => [jest.fn()],
  useMoveCardMutation: () => [jest.fn()],
}));

const planned = {
  file: "Task7-planned.prompt.md",
  name: "Planned card",
  title: "Planned card",
  type: "Task",
  id: "7",
  status: STATUS.backlog,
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
} as unknown as PromptInfo;

function badgeText(): string[] {
  const { container } = render(
    <MemoryRouter>
      <PromptStatus />
    </MemoryRouter>,
  );
  const item = container.querySelector<HTMLElement>("[data-panel-kind]")!;
  return within(item)
    .getAllByText(/./, { selector: ".fui-Badge, .fui-Badge *" })
    .map((el) => el.textContent ?? "");
}

beforeEach(() => {
  prompts = [planned];
});

describe("Active Cards' lane badge follows the Board's placement", () => {
  it("on an Azure DevOps Space, a Backlog-state card's badge reads Active", () => {
    env = { tracker: "ado" };
    const badges = badgeText();
    expect(badges).toContain(STATUS.active);
    expect(badges).not.toContain(STATUS.backlog);
  });

  it("on an Azure DevOps Space that renamed its lanes, it reads the Active lane's name", () => {
    env = { tracker: "ado", laneNames: { [STATUS.active]: "Doing", [STATUS.backlog]: "To do" } };
    const badges = badgeText();
    expect(badges).toContain("Doing");
    expect(badges).not.toContain("To do");
  });

  it("on a GitHub Space, which draws a Backlog lane, it reads Backlog", () => {
    env = { tracker: "github" };
    const badges = badgeText();
    expect(badges).toContain(STATUS.backlog);
    expect(badges).not.toContain(STATUS.active);
  });
});
