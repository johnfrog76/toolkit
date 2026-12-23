import { readUrlChoices, writeUrlChoices } from "../../shared/useUrlFilters";
import { FOCUS_BAR_URL_AXES, FOCUS_URL_AXES, HOME_URL_AXES, PR_ROLE_CHOICES } from "./focusChoices";
import { ISSUE_URL_AXES } from "./useIssueChoices";
import { BOARD_URL_AXES, CARD_URL_AXES } from "../../shell/cardFilters";
import { SEARCH_PARAM } from "../../shared/useUrlFilters";

// Focus's two choices live in the address beside the Issues', so their keys must
// never meet: a My Work state written as `state` would become the Issues' state.
describe("Focus's choices in the address", () => {
  it("never share a key with the Issues' axes, the card filters or the search", () => {
    const issues = new Set<string>([...ISSUE_URL_AXES.map((a) => a.key), SEARCH_PARAM]);
    for (const a of FOCUS_URL_AXES) expect(issues.has(a.key)).toBe(false);
    for (const a of CARD_URL_AXES) expect(issues.has(a.key)).toBe(false);
    const cards = new Set<string>(CARD_URL_AXES.map((a) => a.key));
    for (const a of FOCUS_URL_AXES) expect(cards.has(a.key)).toBe(false);
  });

  it("a bare address is the defaults: Active and Needs you", () => {
    expect(readUrlChoices(new URLSearchParams(""), FOCUS_URL_AXES)).toEqual({
      workState: "Active",
      prRole: "NeedsYou",
    });
  });

  it("the defaults are never written, and another choice is", () => {
    const empty = new URLSearchParams("");
    expect(
      writeUrlChoices(
        empty,
        FOCUS_URL_AXES,
        { workState: "Active", prRole: "NeedsYou" },
        "",
      ).toString(),
    ).toBe("");
    expect(
      writeUrlChoices(empty, FOCUS_URL_AXES, { workState: "All", prRole: "All" }, "").toString(),
    ).toBe("workState=All&prRole=All");
  });

  it("a role that is not a choice reads as the default", () => {
    expect(readUrlChoices(new URLSearchParams("prRole=Owner"), FOCUS_URL_AXES).prRole).toBe(
      "NeedsYou",
    );
    expect(PR_ROLE_CHOICES).toEqual(["NeedsYou", "Author", "Reviewer", "All"]);
  });

  it("a Space switch resets every set in one step", () => {
    const keys = HOME_URL_AXES.map((a) => a.key);
    expect(keys).toEqual(
      expect.arrayContaining(["workState", "prRole", "state", "kind", "type", "lane", "project"]),
    );
    const next = writeUrlChoices(
      new URLSearchParams("workState=All&prRole=Author&kind=bug&type=Bug&lane=Active&q=x"),
      HOME_URL_AXES,
      {},
      "",
    );
    expect(next.toString()).toBe("");
  });

  // Focus does not read the Board's release, sprint and tag, so its Clear all leaves them;
  // a Space switch takes them out with everything else.
  it("Focus's bar holds none of the Board's own keys, and a Space switch resets them", () => {
    const focus = FOCUS_BAR_URL_AXES.map((a) => a.key);
    const home = HOME_URL_AXES.map((a) => a.key);
    for (const a of BOARD_URL_AXES) {
      expect(focus).not.toContain(a.key);
      expect(home).toContain(a.key);
    }
  });
});
