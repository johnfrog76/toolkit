import { render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import type { ReactElement } from "react";
import { PromptDetailPage } from "./PromptDetailPage";
import { CARD_LINE_SLOT } from "../../shell/slots";

// The card page's line slot (shell/slots.ts, CARD_LINE_SLOT): another module's
// line about this card -- Team Agile's "Shipped in" -- drawn in the header, on
// the file line beside "Copy the file path", each element handed the card's folder
// and file name. With no module filling it (Team Agile off), nothing is drawn --
// no line wrapper either -- and the page imports nothing of that module's.

jest.mock("../../shared/MarkdownViewer", () =>
  jest.requireActual("../../shared/markdownPage.testHelper"),
);
jest.mock("./CardCover", () => ({ CardPictures: () => null, imageLine: () => null }));
jest.mock("./AttachCover", () => ({ AttachActions: () => null, AttachZone: () => null }));
jest.mock("../../shared/BackButton", () => ({ BackButton: () => null }));
jest.mock("./api.ado", () => ({
  useGetPromptDetailQuery: () => ({
    data: {
      filename: "Task401-add-retry-to-upload.prompt.md",
      path: "/hub/test/current/Task401-add-retry-to-upload.prompt.md",
      title: "Task 401: Add retry to upload",
      status: "Active",
      content: "Body.\n",
      checked: 0,
      total: 0,
      progress: "",
    },
    isLoading: false,
    isError: false,
    refetch: jest.fn(),
  }),
}));

let filled: ReactElement[] = [];
const asked: string[] = [];
jest.mock("../../shell/cards", () => ({
  ...jest.requireActual("../../shell/cards"),
  useShellSlot: (name: string) => {
    asked.push(name);
    return filled;
  },
}));

function Probe({ filename, folder }: { filename?: string; folder?: string }) {
  return <p data-testid="probe">{`about ${folder}/${filename}`}</p>;
}

const page = () =>
  render(
    <MemoryRouter initialEntries={["/prompts/Task401-add-retry-to-upload.prompt.md"]}>
      <Routes>
        <Route path="/prompts/:filename" element={<PromptDetailPage />} />
      </Routes>
    </MemoryRouter>,
  );

describe("PromptDetailPage's card-line slot", () => {
  beforeEach(() => {
    asked.length = 0;
  });

  it("draws each line it is given, handed the card's folder and file name", () => {
    filled = [<Probe key="probe" />];
    page();
    expect(asked).toContain(CARD_LINE_SLOT);
    expect(screen.getByTestId("probe").textContent).toBe(
      "about current/Task401-add-retry-to-upload.prompt.md",
    );
    // In the header, on the file line beside Copy the file path -- not in the body.
    const fileLine = screen.getByTestId("detail-file-line");
    expect(fileLine.contains(screen.getByTestId("probe"))).toBe(true);
    expect(fileLine.contains(screen.getByRole("button", { name: "Copy the file path" }))).toBe(
      true,
    );
    expect(screen.getByTestId("detail-header").contains(screen.getByTestId("probe"))).toBe(true);
  });

  it("draws nothing when no module fills it", () => {
    filled = [];
    page();
    expect(screen.queryByTestId("probe")).toBeNull();
    expect(screen.queryByTestId("detail-file-line")).toBeNull();
    expect(screen.getByRole("button", { name: "Copy the file path" })).toBeTruthy();
  });
});
