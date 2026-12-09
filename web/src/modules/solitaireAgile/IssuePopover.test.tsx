/**
 * The issue popover's trigger is a link, and it wears the link's colours: Fluent's
 * `colorBrandForegroundLink` at rest and its hover and pressed steps, which every theme
 * holds to AA on the page and on a card face (shell/themeList.test.ts). It draws no
 * colour of its own -- the same as the Azure DevOps tile's sign-in link.
 *
 * A card's id has no address, so its trigger is no link: it takes the size and colour
 * of the words around it, dotted-underlined at rest, and still opens the popover.
 */
import fs from "node:fs";
import path from "node:path";
import { fireEvent, render, screen } from "@testing-library/react";
import { FluentProvider, Link, webLightTheme } from "@fluentui/react-components";
import { IssuePopover } from "./IssuePopover";
import type { IssueFacts } from "./IssuePopover";

const ISSUE: IssueFacts = { label: "#42", title: "A title", url: "https://x/42" };
const CARD: IssueFacts = { label: "K7M2", title: "A card", path: "current/K7M2-a-card.md" };

function inFluent(node: React.ReactNode) {
  return render(<FluentProvider theme={webLightTheme}>{node}</FluentProvider>);
}

/** The colour a bare Fluent Link computes to, under the same provider. */
function linkColour(): string {
  const { unmount } = inFluent(<Link href="https://example.com">bare</Link>);
  const colour = getComputedStyle(screen.getByRole("link", { name: "bare" })).color;
  unmount();
  return colour;
}

describe("the issue popover's trigger wears the link tokens", () => {
  it("a bare Link computes to the link token, which the trigger is compared with", () => {
    expect(linkColour()).toBe("var(--colorBrandForegroundLink)");
  });

  it.each([
    ["an issue in the standup's text", true],
    ["an issue heading a tile", false],
  ] as const)("%s is a link to the issue", (_case, inText) => {
    const want = linkColour();
    inFluent(<IssuePopover facts={ISSUE} inText={inText} />);
    const trigger = screen.getByRole("link", { name: ISSUE.label });
    expect(trigger.getAttribute("href")).toBe(ISSUE.url);
    expect(trigger.classList.contains("fui-Link")).toBe(true);
    expect(getComputedStyle(trigger).color).toBe(want);
  });

  // Hover and pressed are pseudo-classes the DOM here cannot enter, so the source holds
  // them: the file names no colour token for its trigger, and Fluent's Link styles its own.
  it("the trigger's file sets no colour of its own", () => {
    const src = fs.readFileSync(path.join(__dirname, "IssuePopover.tsx"), "utf8");
    expect(src.match(/colorBrandForeground\w*/g) ?? []).toEqual([]);
    expect(src.match(/<Trigger[^>]*className/g) ?? []).toEqual([]);
  });
});

describe("a card's id, which has no address, is not drawn as a link", () => {
  it.each([
    ["in the standup's text", true],
    ["heading a tile", false],
  ] as const)("%s it takes the font and colour of the words around it", (_case, inText) => {
    const want = linkColour();
    inFluent(
      <span style={{ color: "rgb(1, 2, 3)", fontSize: "11px", fontWeight: 600 }}>
        <IssuePopover facts={CARD} inText={inText} />
      </span>,
    );
    const trigger = screen.getByRole("button", { name: CARD.label });
    expect(trigger.hasAttribute("href")).toBe(false);
    const s = getComputedStyle(trigger);
    expect(s.color).toBe("rgb(1, 2, 3)");
    expect(s.color).not.toBe(want);
    expect(s.fontSize).toBe("11px");
    expect(s.fontWeight).toBe("600");
  });

  it("at rest it is underlined, dotted, in its own colour", () => {
    inFluent(<IssuePopover facts={CARD} />);
    const s = getComputedStyle(screen.getByRole("button", { name: CARD.label }));
    expect(s.textDecorationLine).toBe("underline");
    expect(s.textDecorationStyle).toBe("dotted");
    // jsdom does not resolve currentColor; what matters is that no token colours it.
    expect(s.textDecorationColor).not.toMatch(/var\(/);
  });

  it("keyboard focus is Fluent's own underline, not the dotted one", () => {
    inFluent(<IssuePopover facts={CARD} />);
    const trigger = screen.getByRole("button", { name: CARD.label });
    trigger.setAttribute("data-fui-focus-visible", "");
    const s = getComputedStyle(trigger);
    expect(s.textDecorationStyle).toBe("double");
    expect(s.textDecorationColor).toBe("var(--colorStrokeFocus2)");
  });

  it("it still opens the popover with the card's facts and no way out to GitHub", async () => {
    const facts: IssueFacts = {
      ...CARD,
      worker: "DEV · Example (dev)",
      severity: "S2",
      milestone: "M1",
      state: "In Progress",
    };
    inFluent(<IssuePopover facts={facts} />);
    fireEvent.click(screen.getByRole("button", { name: CARD.label }));
    const surface = await screen.findByTestId("issue-popover");
    for (const text of [
      facts.title,
      facts.worker,
      facts.severity,
      facts.milestone,
      facts.state,
      facts.path,
    ])
      expect(surface.textContent).toContain(text);
    expect(screen.queryByRole("link", { name: "Open on GitHub" })).toBeNull();
  });
});
