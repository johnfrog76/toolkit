import { render, screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { Board } from "./Board";

// An empty lane's title reads as a sentence. Built-in lanes have a written
// phrase; a lane the Space renamed falls back to "No cards in <name>", as typed.

let laneNames: Record<string, string> = {};
jest.mock("../../shell/api", () => ({
  useGetSpaceVisibilityQuery: () => ({ data: undefined }),
  useRefreshSpaceVisibilityMutation: () => [jest.fn(), { isLoading: false }],
  useGetEnvQuery: () => ({
    data: {
      tier: 1,
      tracker: "github",
      ado: { enabled: true, explicit: false },
      config: { laneNames },
    },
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

function draw(names: Record<string, string>) {
  laneNames = names;
  render(
    <MemoryRouter>
      <Board />
    </MemoryRouter>,
  );
}

describe("an empty Board lane's title", () => {
  it.each([
    ["Backlog", "Nothing in the backlog"],
    ["Active", "Nothing active"],
    ["In Progress", "Nothing in progress"],
    ["Code Review", "Nothing in review"],
  ])("%s reads %s", (_lane, title) => {
    draw({});
    expect(screen.getAllByText(title)).toHaveLength(1);
  });

  it("a renamed lane reads No cards in <name>, as written, and the others keep their phrase", () => {
    draw({ "Code Review": "Waiting On Others", Active: "To do" });
    expect(screen.getByText("No cards in Waiting On Others")).toBeTruthy();
    expect(screen.getByText("No cards in To do")).toBeTruthy();
    expect(screen.getByText("Nothing in progress")).toBeTruthy();
    expect(screen.queryByText("Nothing in review")).toBeNull();
  });
});

describe("the room above an empty lane's title", () => {
  it("every lane keeps its sentence's room, Done's empty and hidden, so their empty states start level", () => {
    draw({});
    const lanes = Array.from(document.querySelectorAll('[role="group"]'));
    expect(lanes).toHaveLength(5);
    for (const lane of lanes) {
      const hints = lane.querySelectorAll("[data-lane-hint]");
      expect(hints).toHaveLength(1);
      const hint = hints[0] as HTMLElement;
      const isDone = (lane.getAttribute("aria-label") ?? "").startsWith("Done");
      if (isDone) {
        expect(hint.textContent).toBe("");
        expect(hint.getAttribute("aria-hidden")).toBe("true");
      } else {
        // Clamped or not, the whole sentence is the element's title.
        expect(hint.textContent).not.toBe("");
        expect(hint.getAttribute("title")).toBe(hint.textContent);
      }
      // The sentence's room comes before the lane's empty state or its cards.
      expect(hint.nextElementSibling).not.toBeNull();
    }
  });
});
