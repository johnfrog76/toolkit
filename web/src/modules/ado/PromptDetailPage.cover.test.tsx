import { fireEvent, render, screen } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router";
import { PromptDetailPage } from "./PromptDetailPage";

// The card page says what the header's Delete the cover came to, once, under the
// header -- and the line goes as soon as a new picture is attached, because it is
// no longer true. The header's actions and the zone are stand-ins that report.

jest.mock("../../shared/MarkdownViewer", () =>
  jest.requireActual("../../shared/markdownPage.testHelper"),
);
jest.mock("./CardCover", () => ({ CardPictures: () => null, imageLine: () => null }));
jest.mock("./AttachCover", () => ({
  AttachActions: ({ onDone, title }: { onDone: (said: string) => void; title: string }) => (
    <button onClick={() => onDone(`Deleted the cover of "${title}".`)}>stand-in delete</button>
  ),
  AttachZone: ({ onDone }: { onDone: () => void }) => (
    <button onClick={() => onDone()}>stand-in attach</button>
  ),
}));
jest.mock("../../shared/BackButton", () => ({ BackButton: () => null }));
jest.mock("../../shell/cards", () => ({
  ...jest.requireActual("../../shell/cards"),
  useShellSlot: () => [],
}));
jest.mock("./api.ado", () => ({
  useGetPromptDetailQuery: () => ({
    data: {
      filename: "Task401-add-retry-to-upload.prompt.md",
      path: "/hub/test/current/Task401-add-retry-to-upload.prompt.md",
      name: "Add retry to upload",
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

it("says the cover was deleted, and stops saying it once a new picture is attached", () => {
  render(
    <MemoryRouter initialEntries={["/prompts/Task401-add-retry-to-upload.prompt.md"]}>
      <Routes>
        <Route path="/prompts/:filename" element={<PromptDetailPage />} />
      </Routes>
    </MemoryRouter>,
  );
  fireEvent.click(screen.getByRole("button", { name: "stand-in delete" }));
  expect(screen.getByText(`Deleted the cover of "Add retry to upload".`)).toBeTruthy();
  fireEvent.click(screen.getByRole("button", { name: "stand-in attach" }));
  expect(screen.queryByText(`Deleted the cover of "Add retry to upload".`)).toBeNull();
});
