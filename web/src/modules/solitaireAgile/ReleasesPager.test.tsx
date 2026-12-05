import { fireEvent, render, screen } from "@testing-library/react";
import type { ReleasesResponse } from "./api.solitaireAgile";
import { RELEASE_READS } from "./releaseFixture";
import { RELEASES_AGENT_AWAY, RELEASES_PAGER, RELEASES_UNREAD } from "./releases";
import { ReleasesPager } from "./ReleasesPager";

// The Releases tab's releases (docs/modules/solitaire-agile.md, "The Releases tab: one
// release per page"): one release per page over GET /api/ritual/releases, opening on
// the release in progress, with Previous and Next named for the neighbouring releases
// and "i of n" between them. The reads are the shared table's
// (Tests/fixtures/rituals/releases.json), which the route is held to serve unchanged.

let answer: { data?: ReleasesResponse; isLoading: boolean; error?: unknown } = {
  isLoading: false,
};
jest.mock("./api.solitaireAgile", () => ({
  useGetReleasesQuery: () => answer,
}));
jest.mock("../ado/laneNames", () => ({
  ...jest.requireActual("../ado/laneNames"),
  useLaneLabel: () => (status: string) => status,
}));

const shown = () => screen.getByRole("group");
const where = () => document.querySelector("[data-release-page]")!.textContent;

const text = (el: Element | null | undefined): string => el?.textContent ?? "";
/** A pager button at an end: disabled for a pointer and a screen reader, still focusable. */
const off = (name: string): boolean => {
  const b = screen.getByRole("button", { name });
  return b.getAttribute("aria-disabled") === "true";
};

describe("the releases, one per page", () => {
  it("opens on the release in progress, the last of n, Previous named for the newest tag", () => {
    answer = { isLoading: false, data: RELEASE_READS.shipped };
    render(<ReleasesPager />);
    expect(shown().getAttribute("data-release")).toBe("next");
    expect(text(shown().querySelector("legend"))).toContain("UnreleasedIn progress");
    expect(where()).toBe("4 of 4");
    const nav = screen.getByRole("navigation", { name: RELEASES_PAGER });
    expect(nav).toBeTruthy();
    expect(off("Previous: v1.10.0")).toBe(false);
    expect(off("Next")).toBe(true);
  });

  it("pages back through the shipped releases and forward again, each button its neighbour's name", () => {
    answer = { isLoading: false, data: RELEASE_READS.shipped };
    render(<ReleasesPager />);
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.10.0" }));
    expect(shown().getAttribute("data-release")).toBe("v1.10.0");
    expect(text(shown().querySelector("legend"))).toContain("v1.10.0Shipped");
    expect(where()).toBe("3 of 4");
    expect(off("Previous: v1.9.0")).toBe(false);
    expect(off("Next: Unreleased")).toBe(false);
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.9.0" }));
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.0.0" }));
    expect(where()).toBe("1 of 4");
    expect(off("Previous")).toBe(true);
    fireEvent.click(screen.getByRole("button", { name: "Next: v1.9.0" }));
    expect(shown().getAttribute("data-release")).toBe("v1.9.0");
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "Tagged 27 November 2026·1 changelog entry",
    );
  });

  it("with a plan: opens on the next release by its tag, the buttons named for it", () => {
    answer = { isLoading: false, data: RELEASE_READS.planned };
    render(<ReleasesPager />);
    expect(shown().getAttribute("data-release")).toBe("next");
    expect(text(shown().querySelector("legend"))).toContain("v1.11.0In progress");
    expect(where()).toBe("4 of 4");
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.10.0" }));
    expect(off("Next: v1.11.0")).toBe(false);
  });

  it("a timeline: still opens on the next release, the plans after it paged forward to", () => {
    answer = { isLoading: false, data: RELEASE_READS.timeline };
    render(<ReleasesPager />);
    expect(shown().getAttribute("data-release")).toBe("next");
    expect(text(shown().querySelector("legend"))).toContain("v1.11.0In progress");
    expect(where()).toBe("4 of 6");
    fireEvent.click(screen.getByRole("button", { name: "Next: v1.12.0" }));
    expect(shown().getAttribute("data-release-state")).toBe("planned");
    expect(text(shown().querySelector("legend"))).toContain("v1.12.0Planned");
    expect(where()).toBe("5 of 6");
    expect(off("Previous: v1.11.0")).toBe(false);
    fireEvent.click(screen.getByRole("button", { name: "Next: v2.0.0" }));
    expect(where()).toBe("6 of 6");
    expect(off("Next")).toBe(true);
  });

  it("says the tags may be behind the remote, with when the clone last fetched", () => {
    answer = { isLoading: false, data: RELEASE_READS.shipped };
    render(<ReleasesPager />);
    expect(
      screen.getByText(
        "Tags are this clone's own and may be behind the remote: last fetched 2026-12-01 09:15.",
      ),
    ).toBeTruthy();
  });

  it("no release tag: one page, the whole of main, from the first commit", () => {
    answer = { isLoading: false, data: RELEASE_READS.noTags };
    render(<ReleasesPager />);
    expect(where()).toBe("1 of 1");
    expect(off("Previous")).toBe(true);
    expect(off("Next")).toBe(true);
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "7 commits on main, and no release tag yet·no changelog.d/ on main",
    );
    expect(
      screen.getByRole("link", { name: "Open on GitHub: Unreleased" }).getAttribute("href"),
    ).toBe("https://github.com/acme/widgets/commits/main");
    expect(text(shown())).toContain(
      "From the first commit to the tip of main. The tag moves this release to Shipped.",
    );
    expect(screen.getByText(/never fetched/)).toBeTruthy();
  });

  it("no default branch here: nothing counted, each part a sentence in its place", () => {
    answer = { isLoading: false, data: RELEASE_READS.noBranch };
    render(<ReleasesPager />);
    expect(where()).toBe("2 of 2");
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "no local main or master branch in this clone·no local branch to read changelog.d/ from",
    );
    fireEvent.click(screen.getByRole("button", { name: "Previous: v0.1.0" }));
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "Tagged 1 September 2026·no CHANGELOG.md at v0.1.0",
    );
  });

  it("main behind the newest tag: one sentence, no counts, so nothing shipped is counted again", () => {
    answer = { isLoading: false, data: RELEASE_READS.behind };
    render(<ReleasesPager />);
    expect(text(shown().querySelector("[data-release-line]"))).toBe(
      "this clone's main is behind v1.11.0, so the release in progress cannot be read until main is pulled",
    );
    expect(text(shown())).not.toMatch(/changelog entr/);
  });

  it("paging to an end keeps the keyboard's focus on the button", () => {
    answer = { isLoading: false, data: RELEASE_READS.noBranch };
    render(<ReleasesPager />);
    const back = screen.getByRole("button", { name: "Previous: v0.1.0" });
    back.focus();
    fireEvent.click(back);
    const end = screen.getByRole("button", { name: "Previous" });
    expect(end).toBe(back);
    expect(document.activeElement).toBe(end);
    expect(end.getAttribute("aria-disabled")).toBe("true");
    expect(end.hasAttribute("disabled")).toBe(false);
    // At the end it does nothing.
    fireEvent.click(end);
    expect(where()).toBe("1 of 2");
  });

  it("no clone here: the verb's sentence and the key that names one, no release and no pager", () => {
    answer = { isLoading: false, data: RELEASE_READS.noClone };
    render(<ReleasesPager />);
    expect(screen.getByText(RELEASE_READS.noClone.reason)).toBeTruthy();
    expect(screen.getByText(RELEASE_READS.noClone.hint)).toBeTruthy();
    expect(screen.queryByRole("group")).toBeNull();
    expect(screen.queryByRole("navigation")).toBeNull();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("the agent away (no answer at all): an error, nothing read", () => {
    answer = {
      isLoading: false,
      error: { status: "FETCH_ERROR", error: "TypeError: Failed to fetch" },
    };
    render(<ReleasesPager />);
    expect(text(screen.getByRole("alert"))).toContain(RELEASES_UNREAD);
    expect(text(screen.getByRole("alert"))).toContain(RELEASES_AGENT_AWAY);
  });

  it("the agent answering that the read failed (502): plain, in its own words, never the error tone", () => {
    answer = {
      isLoading: false,
      error: { status: 502, data: { detail: "Releases did not run (TimeoutExpired)" } },
    };
    render(<ReleasesPager />);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByText(RELEASES_UNREAD)).toBeTruthy();
    expect(screen.getByText("Releases did not run (TimeoutExpired)")).toBeTruthy();
    expect(screen.queryByText(RELEASES_AGENT_AWAY)).toBeNull();
  });

  it("a 503 with no detail: plain, naming the status", () => {
    answer = { isLoading: false, error: { status: 503 } };
    render(<ReleasesPager />);
    expect(screen.queryByRole("alert")).toBeNull();
    expect(screen.getByText("The agent answered 503, and nothing was read.")).toBeTruthy();
  });

  it("an agent that predates the release in progress: the tags alone, opening on the newest", () => {
    const { next: _next, ...older } = RELEASE_READS.shipped;
    answer = { isLoading: false, data: older as ReleasesResponse };
    render(<ReleasesPager />);
    expect(shown().getAttribute("data-release")).toBe("v1.10.0");
    expect(where()).toBe("3 of 3");
  });
});
