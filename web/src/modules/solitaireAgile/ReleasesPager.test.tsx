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

const shown = () => screen.getByRole("group");
const where = () => document.querySelector("[data-release-page]")!.textContent;

const text = (el: Element | null | undefined): string => el?.textContent ?? "";

describe("the releases, one per page", () => {
  it("opens on the release in progress, the last of n, Previous named for the newest tag", () => {
    answer = { isLoading: false, data: RELEASE_READS.shipped };
    render(<ReleasesPager />);
    expect(shown().getAttribute("data-release")).toBe("next");
    expect(text(shown().querySelector("legend"))).toContain("UnreleasedIn progress");
    expect(where()).toBe("4 of 4");
    const nav = screen.getByRole("navigation", { name: RELEASES_PAGER });
    expect(nav).toBeTruthy();
    expect(
      (screen.getByRole("button", { name: "Previous: v1.10.0" }) as HTMLButtonElement).disabled,
    ).toBe(false);
    expect((screen.getByRole("button", { name: "Next" }) as HTMLButtonElement).disabled).toBe(true);
  });

  it("pages back through the shipped releases and forward again, each button its neighbour's name", () => {
    answer = { isLoading: false, data: RELEASE_READS.shipped };
    render(<ReleasesPager />);
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.10.0" }));
    expect(shown().getAttribute("data-release")).toBe("v1.10.0");
    expect(text(shown().querySelector("legend"))).toContain("v1.10.0Shipped");
    expect(where()).toBe("3 of 4");
    expect(
      (screen.getByRole("button", { name: "Previous: v1.9.0" }) as HTMLButtonElement).disabled,
    ).toBe(false);
    expect(
      (screen.getByRole("button", { name: "Next: Unreleased" }) as HTMLButtonElement).disabled,
    ).toBe(false);
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.9.0" }));
    fireEvent.click(screen.getByRole("button", { name: "Previous: v1.0.0" }));
    expect(where()).toBe("1 of 4");
    expect((screen.getByRole("button", { name: "Previous" }) as HTMLButtonElement).disabled).toBe(
      true,
    );
    fireEvent.click(screen.getByRole("button", { name: "Next: v1.9.0" }));
    expect(shown().getAttribute("data-release")).toBe("v1.9.0");
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "Tagged 27 November 2026·1 changelog entry",
    );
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
    expect((screen.getByRole("button", { name: "Previous" }) as HTMLButtonElement).disabled).toBe(
      true,
    );
    expect((screen.getByRole("button", { name: "Next" }) as HTMLButtonElement).disabled).toBe(true);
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

  it("no local main: nothing counted, each part a sentence in its place", () => {
    answer = { isLoading: false, data: RELEASE_READS.noMain };
    render(<ReleasesPager />);
    expect(where()).toBe("2 of 2");
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "no local main branch in this clone·no local main to read changelog.d/ from",
    );
    fireEvent.click(screen.getByRole("button", { name: "Previous: v0.1.0" }));
    expect(text(shown().querySelector("[data-release-line]"))).toContain(
      "Tagged 1 September 2026·no CHANGELOG.md at v0.1.0",
    );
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

  it("the agent away: an error, nothing read", () => {
    answer = { isLoading: false, error: { status: 502 } };
    render(<ReleasesPager />);
    expect(text(screen.getByRole("alert"))).toContain(RELEASES_UNREAD);
    expect(text(screen.getByRole("alert"))).toContain(RELEASES_AGENT_AWAY);
  });

  it("an agent that predates the release in progress: the tags alone, opening on the newest", () => {
    const { next: _next, ...older } = RELEASE_READS.shipped;
    answer = { isLoading: false, data: older as ReleasesResponse };
    render(<ReleasesPager />);
    expect(shown().getAttribute("data-release")).toBe("v1.10.0");
    expect(where()).toBe("3 of 3");
  });
});
