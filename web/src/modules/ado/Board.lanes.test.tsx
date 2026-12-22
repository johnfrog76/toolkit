import { render } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { LANES, laneHint } from "./legalMoves";
import { Board, LANE_MIN_WIDTH, LANE_MIN_WIDTH_FIVE } from "./Board";

// Five lanes (Backlog first) take the narrower minimum so Done fits whole in the
// page's centre column; four lanes (an Azure DevOps Space) keep the width they had.

let tracker = "github";
jest.mock("../../shell/api", () => ({
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
  useGetEnvQuery: () => ({
    data: { tier: 1, tracker, ado: { enabled: true, explicit: false }, config: {} },
  }),
}));
jest.mock("./api.ado", () => {
  const mutation = () => [jest.fn(), { isLoading: false }];
  return {
    useGetStatusQuery: () => ({
      data: { count: 0, prompts: [] },
      isLoading: false,
      isFetching: false,
      isError: false,
      refetch: jest.fn(),
    }),
    useArchivePromptMutation: mutation,
    useMoveCardMutation: mutation,
    useSetBillableMutation: mutation,
    useWriteConfigMutation: mutation,
    useCreatePromptMutation: mutation,
    useUploadAssetMutation: mutation,
    useCreatePRMutation: mutation,
    useResolveBugMutation: mutation,
    useCreateAdoItemMutation: mutation,
  };
});

function laneBox() {
  const { container } = render(
    <MemoryRouter>
      <Board />
    </MemoryRouter>,
  );
  const lanes = container.querySelectorAll<HTMLElement>('[role="group"]');
  const box = lanes[0]?.parentElement as HTMLElement;
  return { count: lanes.length, min: box.style.getPropertyValue("--board-lane-min") };
}

describe("the board's lane width", () => {
  it.each([
    ["github", 5, LANE_MIN_WIDTH_FIVE],
    ["none", 5, LANE_MIN_WIDTH_FIVE],
    ["ado", 4, LANE_MIN_WIDTH],
  ])("on a %s Space draws %i lanes at a %s minimum", (kind, count, width) => {
    tracker = kind;
    expect(laneBox()).toEqual({ count, min: width });
  });

  it("names the two widths, the narrower for five lanes", () => {
    expect(LANE_MIN_WIDTH).toBe("240px");
    expect(LANE_MIN_WIDTH_FIVE).toBe("230px");
  });
});

describe("a lane's hint sentence", () => {
  it.each(["github", "ado"])(
    "on a %s Space keeps every `--` dash whole, with no break between its hyphens",
    (kind) => {
      tracker = kind;
      const { container } = render(
        <MemoryRouter>
          <Board />
        </MemoryRouter>,
      );
      const hints = Array.from(container.querySelectorAll<HTMLElement>("[data-lane-hint]"))
        .map((h) => h.textContent ?? "")
        .filter((t) => t.includes("-"));
      expect(hints.length).toBeGreaterThanOrEqual(3);
      const dashes = Array.from(container.querySelectorAll<HTMLElement>("[data-lane-hint] span"));
      expect(dashes.length).toBe(hints.length);
      for (const dash of dashes) {
        expect(dash.textContent).toBe("--");
        expect(getComputedStyle(dash).whiteSpace).toBe("nowrap");
      }
      const sentences = LANES.map((lane) => laneHint(lane, kind));
      for (const text of hints) expect(sentences).toContain(text);
      expect(hints.join("")).not.toContain("\u2060");
    },
  );
});
