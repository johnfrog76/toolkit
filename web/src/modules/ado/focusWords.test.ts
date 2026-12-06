import { FOCUS_WORDS, NEEDS_YOU, WORK_DEFAULT_STATE } from "./focusWords";

// Focus's default views say what they filter, singular, plural and none.
describe("Focus's default-view words", () => {
  it("name the two defaults", () => {
    expect(NEEDS_YOU.label).toBe("Needs you");
    expect(WORK_DEFAULT_STATE).toBe("Active");
  });

  it("My Pull Requests' empty state", () => {
    expect(FOCUS_WORDS.prs.emptyTitle).toBe("Nothing needs you right now");
    expect(FOCUS_WORDS.prs.emptyDetail(3)).toBe("3 pull requests across all roles.");
    expect(FOCUS_WORDS.prs.emptyDetail(1)).toBe("1 pull request across all roles.");
    expect(FOCUS_WORDS.prs.emptyDetail(0)).toBeUndefined();
    expect(FOCUS_WORDS.prs.showAll).toBe("Show all roles");
  });

  it("the threads Needs you could not count", () => {
    expect(FOCUS_WORDS.prs.uncounted(2)).toBe(
      "Open threads aren't counted on 2 of your pull requests: their comments haven't been fetched.",
    );
    expect(FOCUS_WORDS.prs.uncounted(1)).toBe(
      "Open threads aren't counted on 1 of your pull requests: its comments haven't been fetched.",
    );
    expect(FOCUS_WORDS.prs.uncounted(0)).toBeUndefined();
  });

  it("My Work's empty state", () => {
    expect(FOCUS_WORDS.work.emptyTitle).toBe("Nothing active right now");
    expect(FOCUS_WORDS.work.emptyDetail(5)).toBe("5 work items in all states.");
    expect(FOCUS_WORDS.work.emptyDetail(1)).toBe("1 work item in all states.");
    expect(FOCUS_WORDS.work.emptyDetail(0)).toBeUndefined();
    expect(FOCUS_WORDS.work.showAll).toBe("Show all states");
  });
});
