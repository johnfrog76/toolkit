/**
 * The issue popover's trigger is a link, and it wears the link's colours: Fluent's
 * `colorBrandForegroundLink` at rest and its hover and pressed steps, which every theme
 * holds to AA on the page and on a card face (shell/themeList.test.ts). It draws no
 * colour of its own -- the same as the Azure DevOps tile's sign-in link.
 */
import fs from "node:fs";
import path from "node:path";
import { render, screen } from "@testing-library/react";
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
    ["an issue in the standup's text", ISSUE, true, "link"],
    ["an issue heading a tile", ISSUE, false, "link"],
    ["a card's id in the standup's text", CARD, true, "button"],
    ["a card's id heading a tile", CARD, false, "button"],
  ] as const)("%s", (_case, facts, inText, role) => {
    const want = linkColour();
    inFluent(<IssuePopover facts={facts} inText={inText} />);
    const trigger = screen.getByRole(role, { name: facts.label });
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
