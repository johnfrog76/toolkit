import { screen, within } from "@testing-library/react";
import type { ReactNode } from "react";

/**
 * A stand-in for MarkdownViewer on a markdown page's test: the table at the top
 * of the body (the page's lead rows, then its front matter rows, in that order,
 * under the viewer's own name for it), then the text it was handed. A suite
 * mocks the viewer with it:
 *
 *   jest.mock("../../shared/MarkdownViewer", () =>
 *     jest.requireActual("../../shared/markdownPage.testHelper"),
 *   );
 */
export function MarkdownViewer({
  content,
  leadRows,
  frontMatter,
}: {
  content: string;
  leadRows?: [string, ReactNode][];
  frontMatter?: [string, string][];
}) {
  const rows = [...(leadRows ?? []), ...(frontMatter ?? [])];
  return (
    <>
      {rows.length > 0 ? (
        <table aria-label="Front matter">
          <tbody>
            {rows.map(([key, value], i) => (
              <tr key={`${i}:${key}`}>
                <th scope="row">{key}</th>
                <td>{value}</td>
              </tr>
            ))}
          </tbody>
        </table>
      ) : null}
      <pre data-testid="viewer">{content}</pre>
    </>
  );
}

/** The table at the top of the body, row by row: each key and its value's words. */
export function tableRows(): [string, string][] {
  const table = screen.queryByRole("table", { name: "Front matter" });
  if (!table) return [];
  return within(table)
    .getAllByRole("row")
    .map((row) => [
      row.querySelector("th")?.textContent ?? "",
      row.querySelector("td")?.textContent ?? "",
    ]);
}

/**
 * The page has one h1, the header's title, and the body's first heading is the
 * document's own H1, kept and read as a level-2 heading. For the real viewer.
 */
export function expectBodyOpensWith(h1: string): void {
  if (screen.getAllByRole("heading", { level: 1 }).length !== 1)
    throw new Error("the page has more than one h1");
  const header = screen.getByTestId("detail-header");
  const body = screen.getAllByRole("heading").filter((h) => !header.contains(h));
  const first = body[0];
  if (!first) throw new Error("the body has no heading");
  const level = first.getAttribute("aria-level") ?? first.tagName.slice(1);
  if (first.textContent !== h1 || level !== "2")
    throw new Error(`the body opens with "${first.textContent}" at level ${level}`);
}

/**
 * A markdown page's header holds the back arrow, the title, the File line and the
 * page's controls -- no description, no tags, no meta row, nothing under the title.
 */
export function expectBareHeader(title: string): HTMLElement {
  const header = screen.getByTestId("detail-header");
  const h1 = within(header).getByRole("heading", { level: 1, name: title });
  for (const slot of ["detail-description", "detail-tags", "detail-meta"]) {
    if (within(header).queryByTestId(slot)) throw new Error(`the header still draws ${slot}`);
  }
  // Under the title, the File line or nothing.
  const under = Array.from(h1.parentElement?.children ?? []).filter((el) => el !== h1);
  if (under.some((el) => el.getAttribute("data-testid") !== "file-path"))
    throw new Error("the header draws something under the title besides the File line");
  return header;
}

/**
 * The File line under the header's title: one line, the shared FilePath, its copy
 * button named by `label`. Returns the button.
 */
export function fileLineUnderTitle(label: string): HTMLElement {
  const header = screen.getByTestId("detail-header");
  const lines = within(header).getAllByTestId("file-path");
  if (lines.length !== 1) throw new Error(`expected one File line, found ${lines.length}`);
  const h1 = within(header).getByRole("heading", { level: 1 });
  if (lines[0].parentElement !== h1.parentElement)
    throw new Error("the File line is not under the title");
  const button = within(lines[0]).getByRole("button", { name: label });
  return button;
}
