/**
 * A link inside a line of text is underlined at rest; a link that stands on
 * its own as a control is not (WCAG 1.4.1, Use of Color: once a link's colour
 * clears AA on the page it sits close to the text colour, so the underline is
 * what tells them apart).
 *
 * Three things hold it. The shared link components for running text --
 * `TextLink`, and `DocLink`, which draws every link in rendered markdown --
 * underline by default. A plain Fluent `Link` does not, which is right for a
 * title, a chip or a row. And every file that draws a plain Fluent `Link` is
 * named below with what its links are, so a new link in a sentence has to
 * choose: `TextLink`, or a line here saying why it stands alone.
 */
import fs from "node:fs";
import path from "node:path";
import { render, screen } from "@testing-library/react";
import { FluentProvider, Link, webLightTheme } from "@fluentui/react-components";
import { MemoryRouter } from "react-router";
import { TextLink } from "./TextLink";
import { DocLink } from "./DocLink";
import { MarkdownViewer } from "./MarkdownViewer";
import type { DocLinkBase } from "./docLinks";
import { DesignChip } from "../modules/ado/DesignBindings";
import { IssuePopover } from "../modules/solitaireAgile/IssuePopover";

const line = (el: HTMLElement) => getComputedStyle(el).textDecorationLine;

function inFluent(node: React.ReactNode) {
  return render(
    <FluentProvider theme={webLightTheme}>
      <MemoryRouter>{node}</MemoryRouter>
    </FluentProvider>,
  );
}

describe("a link in running text is underlined at rest", () => {
  it("TextLink, as an anchor", () => {
    inFluent(
      <p>
        Read <TextLink href="https://example.com">the guide</TextLink> first.
      </p>,
    );
    expect(line(screen.getByRole("link", { name: "the guide" }))).toBe("underline");
  });

  it("TextLink, as a button (a tip's action)", () => {
    inFluent(
      <p>
        Pin a card. <TextLink as="button">Open the board</TextLink>
      </p>,
    );
    expect(line(screen.getByRole("button", { name: "Open the board" }))).toBe("underline");
  });

  const base: DocLinkBase = {
    path: "README.md",
    roomFor: (p) => (p.startsWith("docs/") ? `/docs/${p}` : null),
    assetFor: (p) => `/api/docs/asset/${p}`,
    outside: (p) => `https://github.com/o/r/blob/main/${p}`,
  };
  it.each([
    ["a room", "docs/CLI.md"],
    ["an anchor", "#setup"],
    ["out", "https://example.com"],
  ])("DocLink, %s", (_kind, href) => {
    inFluent(
      <DocLink href={href} base={base}>
        the link
      </DocLink>,
    );
    expect(line(screen.getByRole("link", { name: "the link" }))).toBe("underline");
  });

  it("an issue number in the standup's text, whose popover rides on it", () => {
    inFluent(
      <p>
        Worked{" "}
        <IssuePopover facts={{ label: "#42", title: "A title", url: "https://x/42" }} inText />{" "}
        today.
      </p>,
    );
    expect(line(screen.getByRole("link", { name: "#42" }))).toBe("underline");
  });

  it("a link in rendered markdown, with the viewer's own colour class on it", () => {
    inFluent(<MarkdownViewer content={"See [the docs](https://example.com) for more.\n"} />);
    expect(line(screen.getByRole("link", { name: "the docs" }))).toBe("underline");
  });
});

describe("a link that stands on its own is not underlined at rest", () => {
  it("a plain Fluent Link", () => {
    inFluent(<Link href="https://example.com">#42 A title</Link>);
    expect(line(screen.getByRole("link", { name: "#42 A title" }))).toBe("none");
  });

  it("an issue ref heading a tile", () => {
    inFluent(<IssuePopover facts={{ label: "#42", title: "A title", url: "https://x/42" }} />);
    expect(line(screen.getByRole("link", { name: "#42" }))).toBe("none");
  });

  it("the design chip: its words take the link's decoration, none at rest", () => {
    inFluent(
      <DesignChip
        design={{
          id: "abc12345",
          short: "abc1",
          title: "Cards",
          kind: "design",
          link: "",
          note: "",
          where: "hub",
          path: "design/cards.md",
          state: "",
        }}
      />,
    );
    const link = screen.getByRole("button", { name: /Open the design/ });
    expect(line(link)).toBe("none");
    expect(line(screen.getByText("abc1 Cards"))).toBe("none");
  });
});

// Every file that draws Fluent's Link directly, and what its links are. Each is
// a control standing on its own -- a title, a chip, a row, a form's switch --
// so it is drawn as Fluent draws it, underlined on hover only. A link inside a
// sentence, a tip, or a help or hint line is a TextLink instead.
const STANDALONE: Record<string, string> = {
  "modules/ado/BacklogList.tsx": "the header's link to Triage, a control beside the Sort",
  "shared/TextLink.tsx": "the running-text link itself",
  "modules/ado/DesignBindings.tsx": "the design chip and a design row's bound cards",
  "modules/ado/DesignGroups.tsx": "Learn more, an empty state's action",
  "modules/ado/DeploysCard.tsx": "a run's title, the row's name",
  "modules/studio/PromptPage.tsx": "the changed date, a fact's value",
  "modules/solitaireAgile/TriageCard.tsx": "the card's Open on GitHub, a control on its own line",
  "modules/solitaireAgile/ReleaseFieldset.tsx": "a planned issue's title",
  "modules/solitaireAgile/TriageTargets.tsx":
    "Cancel on the pool's question and Close's line, a control",
  "modules/solitaireAgile/IssuePopover.tsx":
    "a ref heading an agenda tile or a deck line (inText draws a TextLink), and Open on GitHub",
  "modules/communication/NewMeetingDialog.tsx": "Another meeting than the 1:1?, a form's switch",
};

function sourceFiles(dir: string): string[] {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) return sourceFiles(p);
    return /\.tsx?$/.test(e.name) && !/\.test\.tsx?$/.test(e.name) ? [p] : [];
  });
}

it("names every file that draws a plain Fluent Link, so a link in a sentence is a TextLink", () => {
  const root = path.join(__dirname, "..");
  const re = /import\s*\{([^}]*)\}\s*from\s*"@fluentui\/react-components"/g;
  const drawing = sourceFiles(root)
    .filter((f) => [...fs.readFileSync(f, "utf8").matchAll(re)].some((m) => /\bLink\b/.test(m[1])))
    .map((f) => path.relative(root, f).split(path.sep).join("/"))
    .sort();
  expect(drawing).toEqual(Object.keys(STANDALONE).sort());
});
