import { fireEvent, render, screen, within } from "@testing-library/react";
import {
  ReleaseFieldset,
  ReleaseMilestoneRow,
  ReleasePlanRow,
  TILE_NAMES,
  issueLinkName,
} from "./ReleaseFieldset";
import { RELEASE_MILESTONES, RELEASE_READS } from "./releaseFixture";
import {
  NEXT_RELEASE_KEY,
  NO_RELEASE_MILESTONE,
  NO_SHIPPED_RELEASE_MILESTONE,
  RELEASE_MILESTONES_LABEL,
  RELEASE_NOTES_LABEL,
  SHIPPED_NOTES_LABEL,
  noShippedCards,
  planCardsName,
  releasePages,
  shippedCardsName,
  shippedGroupName,
  themeWords,
} from "./releases";
import type { ReleasePage } from "./releases";
import type { ReleasePlanCard } from "./api.solitaireAgile";

// The state's name is the board's (useLaneLabel, from /env): a stand-in here, an
// org that names its lanes when a test sets one.
let laneNames: Record<string, string> = {};
jest.mock("../ado/laneNames", () => ({
  ...jest.requireActual("../ado/laneNames"),
  useLaneLabel: () => (status: string) => laneNames[status] ?? status,
}));

// One release as a fieldset (docs/modules/solitaire-agile.md, "The Releases tab: one
// release per page"), over the shared table's reads (Tests/fixtures/rituals/releases.json):
// the legend with its tag and state, the line under it, Open on GitHub named for the
// release, the GitHub milestones frame -- empty, or the milestones the plan wraps with
// their progress, or the sentence that the tracker was not read -- and the in-progress
// release's last line.

const pages = releasePages(RELEASE_READS.shipped);
const byKey = (key: string) => pages.find((p) => p.key === key)!;

const text = (el: Element | null | undefined): string => el?.textContent ?? "";

describe("a release, as a fieldset", () => {
  it("the release in progress: its legend, its line, the compare view and where it runs", () => {
    render(<ReleaseFieldset page={byKey("next")} />);
    const group = screen.getByRole("group", { name: /Unreleased/ });
    expect(group.tagName).toBe("FIELDSET");
    expect(group.getAttribute("data-release-state")).toBe("inProgress");
    const legend = group.querySelector("legend")!;
    expect(text(legend)).toContain("UnreleasedIn progress");
    const line = group.querySelector("[data-release-line]")!;
    expect(text(line)).toContain("32 commits since v1.10.0·3 changelog entries");
    const link = within(group).getByRole("link", { name: "Open on GitHub: Unreleased" });
    expect(link.getAttribute("href")).toBe(
      "https://github.com/acme/widgets/compare/v1.10.0...main",
    );
    expect(text(group)).toContain(
      "From v1.10.0 to the tip of main. The tag moves this release to Shipped.",
    );
  });

  it("a shipped release: Shipped, the day it was tagged, its entries and its GitHub Release", () => {
    render(<ReleaseFieldset page={byKey("v1.10.0")} />);
    const group = screen.getByRole("group", { name: /v1\.10\.0/ });
    expect(group.getAttribute("data-release-state")).toBe("shipped");
    expect(text(group.querySelector("legend"))).toContain("v1.10.0Shipped");
    expect(text(group.querySelector("[data-release-line]"))).toContain(
      "Tagged 30 November 2026·3 changelog entries",
    );
    expect(
      within(group).getByRole("link", { name: "Open on GitHub: v1.10.0" }).getAttribute("href"),
    ).toBe("https://github.com/acme/widgets/releases/tag/v1.10.0");
    // No closing line: it is the release in progress's.
    expect(text(group)).not.toMatch(/The tag moves this release/);
  });

  it("each missing part says so in its place", () => {
    render(<ReleaseFieldset page={byKey("v1.0.0")} />);
    expect(text(screen.getByRole("group").querySelector("[data-release-line]"))).toContain(
      "Tagged 1 October 2026·no [1.0.0] section in CHANGELOG.md at v1.0.0",
    );
  });

  it("a shipped release's empty GitHub milestones frame says none was reached in it", () => {
    render(<ReleaseFieldset page={byKey("v1.9.0")} />);
    const frame = screen.getByRole("group").querySelector("[data-release-milestones]")!;
    expect(text(frame)).toContain(RELEASE_MILESTONES_LABEL);
    expect(text(frame)).toContain(NO_SHIPPED_RELEASE_MILESTONE);
    expect(text(frame)).not.toContain(NO_RELEASE_MILESTONE);
    expect(frame.querySelectorAll("[data-release-milestone]")).toHaveLength(0);
  });

  it("the release in progress's empty frame says none is attached yet", () => {
    render(<ReleaseFieldset page={byKey(NEXT_RELEASE_KEY)} />);
    const frame = screen.getByRole("group").querySelector("[data-release-milestones]")!;
    expect(text(frame)).toContain(NO_RELEASE_MILESTONE);
    expect(text(frame)).not.toContain(NO_SHIPPED_RELEASE_MILESTONE);
  });

  it("a release given GitHub milestones draws one row each, in place of the sentence", () => {
    const page: ReleasePage = { ...byKey("v1.9.0"), milestones: RELEASE_MILESTONES };
    render(<ReleaseFieldset page={page} />);
    const list = screen.getByRole("list", { name: `${RELEASE_MILESTONES_LABEL} in v1.9.0` });
    expect(within(list).getAllByRole("listitem")).toHaveLength(2);
    // Said on the element, not left to the tag: Safari drops the role of a list drawn
    // without markers, and jsdom would find an unmarked <ul> by its role either way.
    expect(list.getAttribute("role")).toBe("list");
    expect(screen.queryByText(NO_RELEASE_MILESTONE)).toBeNull();
    expect(screen.queryByText(NO_SHIPPED_RELEASE_MILESTONE)).toBeNull();
  });
});

describe("the suggested version", () => {
  it("the release in progress draws the verb's line under its summary, exactly", () => {
    const next = releasePages(RELEASE_READS.planned).find((p) => p.key === NEXT_RELEASE_KEY)!;
    render(<ReleaseFieldset page={next} />);
    const group = screen.getByRole("group", { name: /v1\.11\.0/ });
    const line = group.querySelector("[data-release-suggested]");
    expect(text(line)).toBe(RELEASE_READS.planned.next!.suggested!.line);
    expect(text(line)).toBe("Suggested version: v1.11.0 (minor, from 1 added and 2 fixed entries)");
    // Under the summary line, before the plan.
    expect(group.querySelector("[data-release-line] + [data-release-suggested]")).not.toBeNull();
  });

  it("with no tag to count from, the verb's sentence says why", () => {
    const next = releasePages(RELEASE_READS.noTags).find((p) => p.key === NEXT_RELEASE_KEY)!;
    render(<ReleaseFieldset page={next} />);
    expect(text(document.querySelector("[data-release-suggested]"))).toBe(
      "No suggested version: there is no release tag to count from.",
    );
  });

  it("a tag, and nothing waiting in changelog.d/: the verb's sentence says why", () => {
    const next = releasePages(RELEASE_READS.nothingWaiting).find(
      (p) => p.key === NEXT_RELEASE_KEY,
    )!;
    render(<ReleaseFieldset page={next} />);
    expect(text(document.querySelector("[data-release-suggested]"))).toBe(
      "No suggested version: nothing is waiting in changelog.d/.",
    );
  });

  it("a shipped release shows none", () => {
    for (const page of releasePages(RELEASE_READS.planned).filter((p) => p.state === "shipped")) {
      const { unmount } = render(<ReleaseFieldset page={page} />);
      expect(document.querySelector("[data-release-suggested]")).toBeNull();
      expect(text(screen.getByRole("group"))).not.toMatch(/Suggested version/);
      unmount();
    }
  });

  it("where the read already says why (a branch behind its tag), nothing is drawn", () => {
    const next = releasePages(RELEASE_READS.behind).find((p) => p.key === NEXT_RELEASE_KEY)!;
    render(<ReleaseFieldset page={next} />);
    expect(document.querySelector("[data-release-suggested]")).toBeNull();
  });

  it("from an agent that predates it, nothing is drawn", () => {
    const read = RELEASE_READS.planned;
    const old = { ...read, next: { ...read.next!, suggested: undefined } };
    const next = releasePages(old).find((p) => p.key === NEXT_RELEASE_KEY)!;
    render(<ReleaseFieldset page={next} />);
    expect(document.querySelector("[data-release-suggested]")).toBeNull();
  });
});

describe("the release in progress's plan", () => {
  const planned = releasePages(RELEASE_READS.planned);
  const next = planned.find((p) => p.key === NEXT_RELEASE_KEY)!;

  it("names the release for its plan's tag, and draws its theme, its progress and its cards in order", () => {
    render(<ReleaseFieldset page={next} />);
    const group = screen.getByRole("group", { name: /v1\.11\.0/ });
    expect(text(group.querySelector("legend"))).toContain("v1.11.0In progress");
    expect(
      within(group).getByRole("link", { name: "Open on GitHub: v1.11.0" }).getAttribute("href"),
    ).toBe("https://github.com/acme/widgets/compare/v1.10.0...main");
    const plan = group.querySelector("[data-release-plan]")!;
    expect(text(plan)).toContain("Theme: the standup sees the work");
    expect(text(plan)).toContain("1 of 4 cards done");
    const bar = within(group).getByRole("progressbar", { name: "v1.11.0: 1 of 4 cards done" });
    expect(bar.getAttribute("aria-valuenow")).toBe("0.25");
    const list = within(group).getByRole("list", { name: planCardsName("v1.11.0") });
    const rows = within(list).getAllByRole("listitem");
    expect(rows.map((r) => r.getAttribute("data-plan-card"))).toEqual([
      "Q4R9",
      "K7M2",
      "141",
      "P2X5",
    ]);
    // A comma, heard and not seen, between each part: never one run of words.
    expect(rows.map((r) => text(r))).toEqual([
      "Q4R9, Read the plan's order, Carried from v1.10.0, In Progress",
      "K7M2, Name the plan for its tag, Shipped in v1.10.0, Done",
      "141, Open on the next release, Code Review",
      "P2X5, Carry what the tag left, Backlog",
    ]);
    expect(list.getAttribute("role")).toBe("list");
  });

  it("names each state as the board names it, for an org that names its lanes", () => {
    laneNames = { "In Progress": "Doing", Backlog: "To do" };
    try {
      render(<ReleaseFieldset page={next} />);
      const rows = screen.getAllByRole("listitem").filter((r) => r.hasAttribute("data-plan-card"));
      expect(text(rows[0])).toMatch(/, Doing$/);
      expect(text(rows[3])).toMatch(/, To do$/);
    } finally {
      laneNames = {};
    }
  });

  it("draws the notes so far under the fold's headings, in its order", () => {
    render(<ReleaseFieldset page={next} />);
    const notes = screen.getByRole("region", { name: RELEASE_NOTES_LABEL });
    expect(
      within(notes)
        .getAllByRole("heading")
        .map((h) => `${h.tagName}:${text(h)}`),
    ).toEqual(["H2:Release notes so far", "H3:Added", "H3:Fixed"]);
    expect(
      Array.from(notes.querySelectorAll("[data-note-kind]")).map(
        (ul) => `${ul.getAttribute("data-note-kind")}=${ul.querySelectorAll("li").length}`,
      ),
    ).toEqual(["added=1", "fixed=2"]);
    expect(text(notes)).toContain("The Releases tab keeps its place when the read refreshes.");
  });

  it("no notes waiting: no notes section", () => {
    const waiting = releasePages(RELEASE_READS.nothingWaiting).find(
      (p) => p.key === NEXT_RELEASE_KEY,
    )!;
    render(<ReleaseFieldset page={waiting} />);
    expect(screen.queryByRole("region", { name: RELEASE_NOTES_LABEL })).toBeNull();
  });

  it("marks a carried card with the plan it came from, and no other", () => {
    render(<ReleaseFieldset page={next} />);
    const carried = document.querySelectorAll("[data-carried]");
    expect(Array.from(carried).map((r) => r.getAttribute("data-carried"))).toEqual(["v1.10.0"]);
  });

  it("with no plan yet: the verb's sentence, no list and no bar, and the legend keeps Unreleased", () => {
    render(<ReleaseFieldset page={byKey(NEXT_RELEASE_KEY)} />);
    const group = screen.getByRole("group", { name: /Unreleased/ });
    expect(text(group.querySelector("[data-release-plan]"))).toBe(
      "No plan for the next release yet: tkPlan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts one.",
    );
    expect(within(group).queryByRole("progressbar")).toBeNull();
    // No list of cards: the only lists are the notes so far, one per kind.
    expect(
      within(group)
        .queryAllByRole("list")
        .filter((l) => !l.hasAttribute("data-note-kind")),
    ).toEqual([]);
  });

  it("a shipped release draws no plan", () => {
    render(<ReleaseFieldset page={planned.find((p) => p.key === "v1.10.0")!} />);
    expect(screen.getByRole("group").querySelector("[data-release-plan]")).toBeNull();
  });
});

describe("a GitHub milestone's row inside a release", () => {
  const [locked, reached] = RELEASE_MILESTONES;
  const row = (m: (typeof RELEASE_MILESTONES)[number]) => {
    render(
      <ul>
        <ReleaseMilestoneRow milestone={m} />
      </ul>,
    );
    return screen.getByRole("listitem");
  };

  it("locked: the trophy tile with its padlock, the name, the verb's n of m issues closed, the bar and the link", () => {
    const li = row(locked);
    expect(li.getAttribute("data-release-milestone")).toBe("locked");
    expect(within(li).getByRole("img", { name: TILE_NAMES.locked })).toBeTruthy();
    expect(li.querySelector("[data-padlock]")).not.toBeNull();
    expect(text(li)).toContain("M3 -- the release tab");
    expect(text(li)).toContain("3 of 8 issues closed");
    const bar = within(li).getByRole("progressbar", {
      name: "M3 -- the release tab: 3 of 8 issues closed",
    });
    expect(bar.getAttribute("aria-valuenow")).toBe("0.375");
    const link = within(li).getByRole("link", { name: "Open on GitHub: M3 -- the release tab" });
    expect(link.getAttribute("href")).toBe("https://github.com/acme/widgets/milestone/3");
  });

  it("reached: the gold trophy, no padlock, the bar full", () => {
    const li = row(reached);
    expect(li.getAttribute("data-release-milestone")).toBe("reached");
    expect(within(li).getByRole("img", { name: TILE_NAMES.reached })).toBeTruthy();
    expect(li.querySelector("[data-padlock]")).toBeNull();
    expect(text(li)).toContain("5 of 5 issues closed");
    expect(within(li).getByRole("progressbar").getAttribute("aria-valuenow")).toBe("1");
  });

  it("not in the repository: the tile's place kept but empty and hidden -- no trophy, no padlock, no Locked", () => {
    const li = row({
      ...locked,
      found: false,
      url: "",
      done: 0,
      total: 0,
      reached: false,
      line: "No GitHub milestone titled M9 in acme/widgets.",
    });
    expect(li.getAttribute("data-release-milestone")).toBe("missing");
    const tile = li.querySelector("[data-empty-tile]")!;
    expect(tile).not.toBeNull();
    expect(tile.getAttribute("aria-hidden")).toBe("true");
    expect(tile.childNodes).toHaveLength(0);
    expect(within(li).queryByRole("img")).toBeNull();
    expect(li.querySelector("[data-padlock]")).toBeNull();
    expect(li.querySelector("svg")).toBeNull();
    expect(text(li)).not.toContain(TILE_NAMES.locked);
  });
});

describe("a plan that wraps GitHub milestones", () => {
  const next = releasePages(RELEASE_READS.wrapped).find((p) => p.key === NEXT_RELEASE_KEY)!;

  it("lists the milestones' issues in the plan's one list: the milestone's chip on its rows, a release line chip on a joined card, none on a card held by its line alone", () => {
    render(<ReleaseFieldset page={next} />);
    const list = screen.getByRole("list", { name: planCardsName("v1.11.0") });
    const rows = within(list).getAllByRole("listitem");
    expect(
      rows.map((r) => `${r.getAttribute("data-plan-kind")}:${r.getAttribute("data-plan-card")}`),
    ).toEqual([
      "card:Q4R9",
      "issue:150",
      "card:K7M2",
      "card:141",
      "card:P2X5",
      "issue:152",
      "issue:310",
    ]);
    // An issue no card is joined to goes by its number, with its milestone's title as a
    // chip and the tracker's Open or Closed.
    expect(text(rows[1])).toBe("#150, Draw the frame from the read, M3 -- the release tab, Open");
    expect(text(rows[6])).toBe("#310, Shipped in, on every card, M2 -- shipped in, Closed");
    // A chip that shows all its text is a plain badge: no tab stop, no tooltip, no name.
    const chip = rows[1].querySelector("[data-plan-source]")!;
    expect(chip.getAttribute("data-plan-source")).toBe("milestone");
    expect(chip.hasAttribute("tabindex")).toBe(false);
    expect(chip.hasAttribute("role")).toBe(false);
    expect(chip.hasAttribute("aria-label")).toBe(false);
    // A card joined to an issue is there once, as the card: the milestone's chip and a
    // plain release line chip, the plan's own release left unsaid.
    expect(text(rows[3])).toBe(
      "141, Open on the next release, M3 -- the release tab, release line, Code Review",
    );
    expect(
      Array.from(rows[3].querySelectorAll("[data-plan-source]")).map((c) => c.textContent),
    ).toEqual(["M3 -- the release tab", "release line"]);
    // A card the plan holds by its release line alone wears no chip.
    for (const i of [0, 2, 4])
      expect(rows[i].querySelectorAll("[data-plan-source]")).toHaveLength(0);
  });

  it("a joined card whose release line names another release: its chip says that release", () => {
    const card = next.cards.find((c) => c.id === "141")!;
    const elsewhere = {
      ...card,
      sources: [
        card.sources![0],
        { kind: "release" as const, text: "release line v2.0.0", name: "Release line: v2.0.0" },
      ],
    };
    render(<ReleasePlanRow card={elsewhere} />);
    expect(
      Array.from(document.querySelectorAll("[data-plan-source]")).map((c) => c.textContent),
    ).toEqual(["M3 -- the release tab", "release line v2.0.0"]);
  });

  describe("a chip whose text is cut off", () => {
    // jsdom lays nothing out: every element reads wider than it shows, as a cut chip does.
    const desc = (k: "scrollWidth" | "clientWidth") =>
      Object.getOwnPropertyDescriptor(HTMLElement.prototype, k);
    const saved = { scrollWidth: desc("scrollWidth"), clientWidth: desc("clientWidth") };
    beforeEach(() => {
      Object.defineProperty(HTMLElement.prototype, "scrollWidth", {
        configurable: true,
        get: () => 200,
      });
      Object.defineProperty(HTMLElement.prototype, "clientWidth", {
        configurable: true,
        get: () => 100,
      });
    });
    afterEach(() => {
      for (const k of ["scrollWidth", "clientWidth"] as const) {
        if (saved[k]) Object.defineProperty(HTMLElement.prototype, k, saved[k]!);
        else delete (HTMLElement.prototype as unknown as Record<string, unknown>)[k];
      }
    });

    it("is a tab stop, named for what it is, with the whole text in its tooltip", async () => {
      const issue = next.cards.find((c) => c.id === "150")!;
      render(<ReleasePlanRow card={issue} />);
      const chip = screen.getByRole("img", { name: "GitHub milestone: M3 -- the release tab" });
      expect(chip.getAttribute("data-plan-source")).toBe("milestone");
      expect(chip.getAttribute("tabindex")).toBe("0");
      expect(chip.hasAttribute("data-cut-off")).toBe(true);
      // The shared tooltip describes it once it is focused.
      fireEvent.focus(chip);
      expect(await screen.findByRole("tooltip")).toHaveProperty(
        "textContent",
        "M3 -- the release tab",
      );
    });
  });

  it("an issue's title links to the issue on GitHub in a new tab; its #n stays text, a card's title is not a link", () => {
    render(<ReleaseFieldset page={next} />);
    const list = screen.getByRole("list", { name: planCardsName("v1.11.0") });
    const rows = within(list).getAllByRole("listitem");
    expect(issueLinkName("Draw the frame from the read", 150)).toBe(
      "Draw the frame from the read (opens issue #150 on GitHub in a new tab)",
    );
    const link = within(rows[1]).getByRole("link", {
      name: issueLinkName("Draw the frame from the read", 150),
    });
    expect(link.getAttribute("href")).toBe("https://github.com/acme/widgets/issues/150");
    expect(link.getAttribute("target")).toBe("_blank");
    expect(link.getAttribute("rel")).toBe("noopener noreferrer");
    expect(link.textContent).toBe("Draw the frame from the read");
    for (const i of [0, 2, 3, 4]) expect(within(rows[i]).queryByRole("link")).toBeNull();
  });

  it("an issue's Done check follows the tracker's state, not the word beside it", () => {
    const issue = next.cards.find((c) => c.id === "152")!;
    const { container, rerender } = render(<ReleasePlanRow card={issue} />);
    expect(container.querySelectorAll("svg").length).toBeGreaterThan(0);
    rerender(<ReleasePlanRow card={{ ...issue, state: "open" }} />);
    expect(container.querySelectorAll("svg")).toHaveLength(0);
  });

  it("draws each milestone in the frame with its own progress and its link, a missing one with the verb's sentence", () => {
    render(<ReleaseFieldset page={next} />);
    const frame = screen.getByRole("list", { name: `${RELEASE_MILESTONES_LABEL} in v1.11.0` });
    const rows = within(frame).getAllByRole("listitem");
    expect(rows.map((r) => r.getAttribute("data-release-milestone"))).toEqual([
      "locked",
      "reached",
      "missing",
    ]);
    expect(text(rows[0])).toContain("1 of 3 issues closed");
    expect(
      within(rows[0]).getByRole("progressbar", {
        name: "M3 -- the release tab: 1 of 3 issues closed",
      }),
    ).toBeTruthy();
    expect(
      within(rows[1])
        .getByRole("link", { name: "Open on GitHub: M2 -- shipped in" })
        .getAttribute("href"),
    ).toBe("https://github.com/acme/widgets/milestone/2");
    // Not in the repository: its name and the sentence, an empty tile, no bar and no link.
    expect(within(rows[2]).queryByRole("img")).toBeNull();
    expect(text(rows[2])).toContain(
      "No GitHub milestone titled M9 -- not yet made in acme/widgets.",
    );
    expect(within(rows[2]).queryByRole("progressbar")).toBeNull();
    expect(within(rows[2]).queryByRole("link")).toBeNull();
    expect(screen.queryByText(NO_RELEASE_MILESTONE)).toBeNull();
  });

  it("the tracker not read: the plan's cards still show, unlabelled, and the frame says why in the verb's one sentence", () => {
    const unread = releasePages(RELEASE_READS.wrappedUnread).find(
      (p) => p.key === NEXT_RELEASE_KEY,
    )!;
    render(<ReleaseFieldset page={unread} />);
    const frame = screen.getByRole("group").querySelector("[data-release-milestones]")!;
    // The one not-read rule: the sentence ends at its full stop, gh's words under it.
    expect(text(frame.querySelector("[data-release-milestones-unread]"))).toBe(
      "The GitHub milestones this plan wraps were not read, so only its cards show.",
    );
    expect(
      text(frame.querySelector("[data-release-milestones-unread] + [data-release-milestones-why]")),
    ).toBe("gh is not installed here");
    expect(text(frame)).not.toContain(NO_RELEASE_MILESTONE);
    expect(frame.querySelectorAll("[data-release-milestone]")).toHaveLength(0);
    const list = screen.getByRole("list", { name: planCardsName("v1.11.0") });
    expect(within(list).getAllByRole("listitem")).toHaveLength(4);
    expect(list.querySelectorAll("[data-plan-source]")).toHaveLength(0);
  });
});

describe("the timeline", () => {
  const timeline = releasePages(RELEASE_READS.timeline);
  const at = (key: string) => timeline.find((p) => p.key === key)!;

  it("pages in order: shipped oldest first, the release in progress, then each plan after it", () => {
    expect(timeline.map((p) => `${p.label}:${p.state}`)).toEqual([
      "v1.0.0:shipped",
      "v1.9.0:shipped",
      "v1.10.0:shipped",
      "v1.11.0:inProgress",
      "v1.12.0:planned",
      "v2.0.0:planned",
    ]);
  });

  it("a shipped release: its cards by what was planned, its checkpoints, then its notes", () => {
    render(<ReleaseFieldset page={at("v1.10.0")} />);
    const group = screen.getByRole("group", { name: /v1\.10\.0/ });
    // Three lists, in the verb's order, each named for its group and its release, under a
    // heading with its count; the carried with their state, a card carried in marked so.
    const rows = (key: "plannedShipped" | "carried" | "unplanned") =>
      within(within(group).getByRole("list", { name: shippedGroupName(key, "v1.10.0") }))
        .getAllByRole("listitem")
        .map((li) => text(li));
    expect(rows("plannedShipped")).toEqual([
      "K7M2, Name the plan for its tag, Done",
      "128, Suggest the next version, Carried from v1.9.0, Done",
    ]);
    expect(rows("carried")).toEqual(["Q4R9, Read the plan's order, In Progress"]);
    expect(rows("unplanned")).toEqual(["130, Show the notes so far, Done"]);
    // The large gap is between groups: the first has the section's own spacing.
    const sections = Array.from(group.querySelectorAll("[data-shipped-group]"));
    expect(sections[1].className).not.toBe(sections[0].className);
    expect(sections[2].className).toBe(sections[1].className);
    expect(
      Array.from(group.querySelectorAll("[data-shipped-group] > h2")).map((h) => text(h)),
    ).toEqual([
      "Planned and shipped · 2 cards",
      "Planned and carried forward · 1 card",
      "Shipped without being planned · 1 card",
    ]);
    // The flat list is the read's from an agent that predates the groups; not drawn here.
    expect(within(group).queryByRole("list", { name: shippedCardsName("v1.10.0") })).toBeNull();
    expect(group.querySelector("[data-planned-line]")).toBeNull();
    const checkpoints = within(group).getByRole("region", { name: "Checkpoints" });
    expect(
      Array.from(checkpoints.querySelectorAll("[data-checkpoint]")).map((li) => text(li)),
    ).toEqual([
      "v1.10.0-rc.1·, Tagged 25 November 2026·, 1 card, 128 Suggest the next version",
      "v1.10.0-rc.2·, Tagged 28 November 2026·, 2 cards, K7M2 Name the plan for its tag, 130 Show the notes so far",
    ]);
    // Two columns: the tag, its day and its count; then the cards, a block of their own
    // that wraps within itself, never back under the tag.
    const rc2 = checkpoints.querySelector('[data-checkpoint="v1.10.0-rc.2"]')!;
    expect(
      Array.from(rc2.children).map((el) =>
        el.getAttributeNames().find((n) => n.startsWith("data-")),
      ),
    ).toEqual(["data-checkpoint-meta", "data-checkpoint-cards"]);
    expect(text(rc2.querySelector("[data-checkpoint-meta]"))).toBe(
      "v1.10.0-rc.2·, Tagged 28 November 2026·, 2 cards",
    );
    const notes = within(group).getByRole("region", { name: SHIPPED_NOTES_LABEL });
    expect(
      within(notes)
        .getAllByRole("heading")
        .map((h) => `${h.tagName}:${text(h)}`),
    ).toEqual(["H2:Release notes", "H3:Added", "H3:Fixed"]);
    expect(text(notes)).toContain("The next release suggests its version number.");
    // Its plan, its suggestion and its closing are the release in progress's.
    expect(group.querySelector("[data-release-plan]")).toBeNull();
    expect(within(group).queryByRole("region", { name: RELEASE_NOTES_LABEL })).toBeNull();
    // In order: the cards, the checkpoints, the notes, the frame.
    const order = Array.from(
      group.querySelectorAll(
        "[data-shipped-groups], [data-release-checkpoints], [data-release-notes], [data-release-milestones]",
      ),
    ).map((el) => el.getAttributeNames().find((n) => n.startsWith("data-")));
    expect(order).toEqual([
      "data-shipped-groups",
      "data-release-checkpoints",
      "data-release-notes",
      "data-release-milestones",
    ]);
  });

  it("a shipped release with no checkpoint draws none; one with no card says so", () => {
    const none = { plannedShipped: [], carried: [], unplanned: [] };
    render(<ReleaseFieldset page={{ ...at("v1.9.0"), shippedCards: [], shippedGroups: none }} />);
    const group = screen.getByRole("group");
    expect(group.querySelector("[data-release-checkpoints]")).toBeNull();
    expect(text(group.querySelector("[data-shipped-cards]"))).toBe(noShippedCards("v1.9.0"));
    expect(group.querySelectorAll("[data-shipped-group]")).toHaveLength(0);
  });

  it("a shipped release no card was planned for: its cards as one flat list, no sentence and no group heading", () => {
    render(<ReleaseFieldset page={at("v1.0.0")} />);
    const group = screen.getByRole("group");
    const cards = within(group).getByRole("list", { name: shippedCardsName("v1.0.0") });
    // The groups' own row, its state badge with it: one tab draws a shipped card one way.
    expect(
      within(cards)
        .getAllByRole("listitem")
        .map((li) => text(li)),
    ).toEqual(["101, The first, Done"]);
    expect(group.querySelector("[data-shipped-groups]")).toBeNull();
    expect(group.querySelector("h2")).toBeNull();
    expect(group.querySelector("[data-planned-line]")).toBeNull();
    expect(text(group)).not.toContain("planned");
  });

  it("a shipped release whose planned cards all shipped earlier: the groups stay, with the verb's short muted line", () => {
    const line = "Every card planned for v1.9.0 shipped in an earlier release.";
    const none = {
      plannedShipped: [],
      carried: [],
      unplanned: at("v1.10.0").shippedGroups!.unplanned,
    };
    render(<ReleaseFieldset page={{ ...at("v1.9.0"), shippedGroups: none, plannedLine: line }} />);
    const group = screen.getByRole("group");
    expect(text(group.querySelector("[data-planned-line]"))).toBe(line);
    expect(
      Array.from(group.querySelectorAll("[data-shipped-group]")).map((g) =>
        g.getAttribute("data-shipped-group"),
      ),
    ).toEqual(["unplanned"]);
    // Said plainly: no error tone for a fact.
    expect(group.querySelector("[data-planned-line]")?.getAttribute("role")).toBeNull();
  });

  it("a shipped release whose plan had a theme shows it, before its cards, as the release in progress does", () => {
    render(<ReleaseFieldset page={at("v1.10.0")} />);
    const group = screen.getByRole("group", { name: /v1\.10\.0/ });
    const theme = group.querySelector("[data-release-theme]")!;
    expect(text(theme)).toBe(themeWords("Releases as a timeline"));
    expect(group.querySelector("[data-release-theme] ~ [data-shipped-groups]")).not.toBeNull();
    render(<ReleaseFieldset page={at("v1.9.0")} />);
    expect(screen.getAllByRole("group")[1].querySelector("[data-release-theme]")).toBeNull();
  });

  it("a shipped release from an agent that predates the groups keeps the one flat list", () => {
    render(<ReleaseFieldset page={{ ...at("v1.10.0"), shippedGroups: null }} />);
    const group = screen.getByRole("group");
    const cards = within(group).getByRole("list", { name: shippedCardsName("v1.10.0") });
    expect(within(cards).getAllByRole("listitem")).toHaveLength(3);
    expect(group.querySelector("[data-shipped-groups]")).toBeNull();
  });

  it("a shipped release's GitHub milestones: the ones reached in it, each with when", () => {
    render(<ReleaseFieldset page={at("v1.9.0")} />);
    const frame = screen.getByRole("group").querySelector("[data-release-milestones]")!;
    const rows = Array.from(frame.querySelectorAll("[data-release-milestone]"));
    expect(rows.map((r) => r.getAttribute("data-release-milestone"))).toEqual(["reached"]);
    expect(text(rows[0])).toContain("M2 -- shipped in5 of 5 issues closed, reached 2026-11-26");
    expect(text(frame)).not.toContain(NO_SHIPPED_RELEASE_MILESTONE);
  });

  it("a shipped release whose milestones were not read: the verb's sentence, then gh's own words on a line of their own", () => {
    const page = releasePages(RELEASE_READS.wrappedUnread).find((p) => p.key === "v1.9.0")!;
    render(<ReleaseFieldset page={page} />);
    const frame = screen.getByRole("group").querySelector("[data-release-milestones]")!;
    expect(text(frame.querySelector("[data-release-milestones-unread]"))).toBe(
      "The GitHub milestones reached in this release were not read.",
    );
    const why = frame.querySelector("[data-release-milestones-why]")!;
    expect(text(why)).toBe("gh is not installed here");
    expect(
      frame.querySelector("[data-release-milestones-unread] + [data-release-milestones-why]"),
    ).not.toBeNull();
    expect(text(frame)).not.toContain("(");
    expect(text(frame)).not.toContain(NO_SHIPPED_RELEASE_MILESTONE);
  });

  it("a shipped release from an agent that does not say its milestones claims none were reached", () => {
    const timelineRead = RELEASE_READS.timeline;
    const read = {
      ...timelineRead,
      tags: timelineRead.tags.map(({ milestones: _m, milestonesLine: _l, ...t }) => t),
    };
    const page = releasePages(read).find((p) => p.key === "v1.10.0")!;
    expect(page.milestonesKnown).toBe(false);
    render(<ReleaseFieldset page={page} />);
    const group = screen.getByRole("group");
    expect(text(group)).not.toContain(NO_SHIPPED_RELEASE_MILESTONE);
    expect(group.querySelector("[data-release-milestones]")).toBeNull();
  });

  it("the release in progress: its checkpoint cut since the last release, before its notes so far", () => {
    render(<ReleaseFieldset page={at(NEXT_RELEASE_KEY)} />);
    const group = screen.getByRole("group", { name: /v1\.11\.0/ });
    expect(
      Array.from(group.querySelectorAll("[data-checkpoint]")).map((li) =>
        li.getAttribute("data-checkpoint"),
      ),
    ).toEqual(["v1.11.0-rc.1"]);
    expect(group.querySelector("[data-release-checkpoints] ~ [data-release-notes]")).not.toBeNull();
    expect(group.querySelector("[data-shipped-cards]")).toBeNull();
  });

  it("a plan after the next: Planned, a dashed box, no line, no date and no link; its plan and its GitHub milestone", () => {
    render(<ReleaseFieldset page={at("v1.12.0")} />);
    const group = screen.getByRole("group", { name: /v1\.12\.0/ });
    expect(group.getAttribute("data-release-state")).toBe("planned");
    expect(text(group.querySelector("legend"))).toContain("v1.12.0Planned");
    expect(group.querySelector("[data-release-line]")).toBeNull();
    expect(group.querySelector("[data-release-suggested]")).toBeNull();
    expect(within(group).queryByRole("link", { name: /Open on GitHub: v1\.12\.0/ })).toBeNull();
    expect(text(group)).toContain("Theme: the timeline");
    expect(
      within(group).getByRole("progressbar", { name: "v1.12.0: 0 of 2 cards done" }),
    ).toBeTruthy();
    const list = within(group).getByRole("list", { name: planCardsName("v1.12.0") });
    expect(
      Array.from(list.querySelectorAll("[data-plan-card]")).map((r) =>
        r.getAttribute("data-plan-card"),
      ),
    ).toEqual(["Z3K8", "160", "161"]);
    expect(group.querySelectorAll("[data-carried]")).toHaveLength(0);
    expect(group.querySelector("[data-release-notes]")).toBeNull();
    expect(group.querySelector("[data-release-checkpoints]")).toBeNull();
    const frame = group.querySelector("[data-release-milestones]")!;
    expect(text(frame)).toContain("Sprint 7");
    expect(text(frame)).toContain("0 of 2 issues closed");
    expect(text(group)).not.toMatch(/The tag moves this release/);
  });

  it("a plan no card names yet: the verb's sentence, and the frame says none is attached yet", () => {
    render(<ReleaseFieldset page={at("v2.0.0")} />);
    const group = screen.getByRole("group", { name: /v2\.0\.0/ });
    expect(text(group.querySelector("[data-release-plan]"))).toBe("No card names v2.0.0 yet.");
    expect(text(group.querySelector("[data-release-milestones]"))).toContain(NO_RELEASE_MILESTONE);
  });

  it("a plan's own checkpoint: on its Planned page, after its cards and before the GitHub milestones frame", () => {
    render(<ReleaseFieldset page={at("v2.0.0")} />);
    const group = screen.getByRole("group", { name: /v2\.0\.0/ });
    const checkpoints = within(group).getByRole("region", { name: "Checkpoints" });
    expect(
      Array.from(checkpoints.querySelectorAll("[data-checkpoint]")).map((li) => text(li)),
    ).toEqual(["v2.0.0-rc.1·, Tagged 3 December 2026·, no cards"]);
    const order = Array.from(
      group.querySelectorAll(
        "[data-release-plan], [data-release-checkpoints], [data-release-milestones]",
      ),
    ).map((el) => el.getAttributeNames().find((n) => n.startsWith("data-")));
    expect(order).toEqual([
      "data-release-plan",
      "data-release-checkpoints",
      "data-release-milestones",
    ]);
  });

  it("an agent that predates the timeline: no notes, no checkpoints and no plans after", () => {
    const { later: _later, next, ...older } = RELEASE_READS.timeline;
    const { checkpoints: _cp, ...oldNext } = next!;
    const pages = releasePages({
      ...older,
      next: oldNext,
      tags: older.tags.map(({ notes: _n, checkpoints: _c, ...t }) => t),
    });
    expect(pages.map((p) => p.state)).toEqual(["shipped", "shipped", "shipped", "inProgress"]);
    expect(pages.flatMap((p) => p.checkpoints)).toEqual([]);
    expect(pages.filter((p) => p.state === "shipped").flatMap((p) => p.notes)).toEqual([]);
  });
});

describe("a plan row's outline badges", () => {
  // "Carried from", "Shipped in" and the source chips are one family: neutral information, drawn
  // with one shared border class, and the row's state badge is not among them.
  it("share one class, which the state badge does not carry", () => {
    const card: ReleasePlanCard = {
      id: "K7M2",
      file: "K7M2-x.md",
      folder: "current",
      title: "A card",
      status: "In Progress",
      carriedFrom: "v1.10.0",
      carriedLine: "Carried from v1.10.0",
      shippedLine: "Shipped in v1.10.0",
      sources: [{ kind: "milestone", name: "GitHub milestone: M3", text: "M3" }],
    };
    const { container } = render(<ReleasePlanRow card={card} />);
    const badges = Array.from(container.querySelectorAll(".fui-Badge"));
    const classes = (el: Element) => new Set(Array.from(el.classList));
    const outline = badges.slice(0, 3);
    const state = badges[3];
    expect(outline.map((b) => text(b))).toEqual([
      "Carried from v1.10.0",
      "Shipped in v1.10.0",
      "M3",
    ]);
    const shared = Array.from(classes(outline[0])).filter((c) =>
      outline.every((b) => classes(b).has(c)),
    );
    expect(shared.filter((c) => !classes(state).has(c))).not.toHaveLength(0);
  });
});
