/**
 * The shared "On this page" list, on the REAL viewer (no mock): every page that
 * shows a markdown body draws it through MarkdownViewer, so the rule is held here
 * once. It is drawn for a body with three or more h2/h3 headings and absent for
 * fewer; two headings with the same words get distinct ids.
 */
import { render, screen, within } from "@testing-library/react";
import { MarkdownViewer } from "./MarkdownViewer";

const LONG = [
  "# Title",
  "",
  "## Problem",
  "Text.",
  "",
  "## Round",
  "Text.",
  "",
  "### Detail",
  "Text.",
  "",
  "## Round",
  "Again.",
].join("\n");

beforeAll(() => {
  Element.prototype.scrollIntoView = jest.fn();
  window.CSS = window.CSS ?? ({} as typeof CSS);
  window.CSS.escape = window.CSS.escape ?? ((v: string) => v);
});

describe("MarkdownViewer: On this page", () => {
  // Below 1100px the aside is hidden by CSS (so queried by element) and the list folds above the text.
  it("lists the headings you can jump to, as buttons with an accessible name", () => {
    const { container } = render(<MarkdownViewer content={LONG} />);
    const nav = container.querySelector<HTMLElement>("nav")!;
    expect(nav.getAttribute("aria-label")).toBe("On this page");
    const names = within(nav)
      .getAllByRole("button", { hidden: true })
      .map((b) => b.textContent)
      .slice(3); // the zoom control (minus, level, plus) sits above the list
    expect(names).toEqual(["Problem", "Round", "Detail", "Round"]);
  });

  it("keeps the contents' list role, though it draws them without bullets", () => {
    const { container } = render(<MarkdownViewer content={LONG} />);
    const list = container.querySelector("nav ul")!;
    expect(list.getAttribute("role")).toBe("list");
  });

  it("gives two headings with the same words two ids, and the list points at them", () => {
    const { container } = render(<MarkdownViewer content={LONG} />);
    const ids = Array.from(container.querySelectorAll("h2")).map((h) => h.id);
    expect(new Set(ids).size).toBe(ids.length);
    expect(ids).toEqual(["problem", "round", "round-2"]);
  });

  it("is absent when the body has fewer than three headings", () => {
    render(<MarkdownViewer content={"# Title\n\n## One\nText.\n\n## Two\nText.\n"} />);
    expect(document.querySelector("nav")).toBeNull();
    expect(screen.queryByText("On this page")).toBeNull();
  });

  it("is absent when the body has no headings", () => {
    render(<MarkdownViewer content={"Just prose.\n"} />);
    expect(document.querySelector("nav")).toBeNull();
  });

  it("is absent in a scrolling box of its own", () => {
    render(<MarkdownViewer content={LONG} maxHeight="10rem" />);
    expect(document.querySelector("nav")).toBeNull();
  });
});

describe("front matter table", () => {
  it("draws a document's own front matter as a table above the prose, in file order, a list joined", () => {
    render(
      <MarkdownViewer
        content={"---\nstatus: draft\ntools: [a, b]\nid: 7\n---\n\n## One\nText.\n"}
      />,
    );
    const table = screen.getByRole("table", { name: "Front matter" });
    const rows = within(table).getAllByRole("row");
    expect(rows.map((r) => r.textContent)).toEqual(["statusdraft", "toolsa, b", "id7"]);
    expect(within(table).getAllByRole("rowheader")).toHaveLength(3);
    expect(screen.getAllByRole("heading").map((h) => h.textContent)).toEqual(["One"]);
  });
  it("draws the rows a page hands it, none when none, and no empty container", () => {
    const { rerender } = render(
      <MarkdownViewer
        content="## One\nText."
        frontMatter={[
          ["agent", "a"],
          ["agent", "b"],
        ]}
      />,
    );
    expect(within(screen.getByRole("table")).getAllByRole("row")).toHaveLength(2);
    rerender(<MarkdownViewer content="---\nstatus: x\n---\n\nText." frontMatter={[]} />);
    expect(screen.queryByTestId("front-matter-table")).toBeNull();
    rerender(<MarkdownViewer content="Text." />);
    expect(screen.queryByTestId("front-matter-table")).toBeNull();
  });
  it("shows tags in a viewer whose page does not draw them, and a repeated key twice", () => {
    render(<MarkdownViewer content={"---\ntags: [a, b]\nid: 1\ntags: c\n---\n\nText.\n"} />);
    const rows = within(screen.getByRole("table", { name: "Front matter" })).getAllByRole("row");
    expect(rows.map((r) => r.textContent)).toEqual(["tagsa, b", "id1", "tagsc"]);
  });
  it("does not lift front matter from a body it was handed already lifted", () => {
    render(
      <MarkdownViewer content={"---\nstatus: x\n---\n\nText.\n"} frontMatter={[["agent", "a"]]} />,
    );
    expect(within(screen.getByRole("table")).getAllByRole("row")).toHaveLength(1);
    expect(screen.getByText("status: x")).toBeTruthy();
  });
  it("wraps a long unbroken value in the table's cells, and only there", () => {
    const { container } = render(
      <MarkdownViewer
        content={"| a | b |\n| - | - |\n| c | d |\n"}
        frontMatter={[["url", "https://example.com/" + "x".repeat(200)]]}
      />,
    );
    const cells = Array.from(container.querySelectorAll("table"));
    const style = (t: Element) => getComputedStyle(t.querySelector("td")!).overflowWrap;
    expect(style(cells[0])).toBe("anywhere");
    expect(style(cells[1])).not.toBe("anywhere");
    // The key does not wrap, so a narrow screen cannot crush it to a letter a line.
    expect(getComputedStyle(cells[0].querySelector("th")!).whiteSpace).toBe("nowrap");
  });
  it("pins a body that opens with a rule, a Label: line and list items: it is front matter", () => {
    render(<MarkdownViewer content={"---\nLabel:\n- a\n- b\n---\n\nText.\n"} />);
    expect(screen.getByRole("table", { name: "Front matter" }).textContent).toBe("Labela, b");
  });
});

describe("a page that titles itself", () => {
  it("keeps the document's opening H1, drawn as one and read as a level-2 heading", () => {
    render(<MarkdownViewer content={"> A note.\n\n# Build\n\n## Steps\nx\n"} pageTitled />);
    expect(screen.queryAllByRole("heading", { level: 1 })).toHaveLength(0);
    expect(screen.getAllByRole("heading").map((h) => h.textContent)).toEqual(["Build", "Steps"]);
    expect(screen.getByRole("heading", { level: 2, name: "Build" })).toBeTruthy();
  });
  it("leaves a body h1 an h1 on a page that does not", () => {
    render(<MarkdownViewer content={"# Build\n\nText.\n"} />);
    expect(screen.getByRole("heading", { level: 1, name: "Build" })).toBeTruthy();
  });
});

describe("the page's lead rows", () => {
  it("come first in the one table, before the front matter's rows, and may hold a link", () => {
    render(
      <MarkdownViewer
        content={"---\nagent: a\n---\n\nText.\n"}
        leadRows={[
          ["description", "Ship the card"],
          [
            "changed",
            <a key="c" href="https://x">
              2026-10-07
            </a>,
          ],
        ]}
      />,
    );
    const rows = within(screen.getByRole("table", { name: "Front matter" })).getAllByRole("row");
    expect(rows.map((r) => r.textContent)).toEqual([
      "descriptionShip the card",
      "changed2026-10-07",
      "agenta",
    ]);
    expect(screen.getByRole("link", { name: "2026-10-07" }).getAttribute("href")).toBe("https://x");
  });
  it("draw a table on their own when the page hands no front matter rows", () => {
    render(<MarkdownViewer content="Text." leadRows={[["kind", "reference"]]} frontMatter={[]} />);
    expect(within(screen.getByRole("table")).getAllByRole("row")).toHaveLength(1);
  });
});
