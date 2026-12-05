import table from "./fixtures/card-for-item.json";
import { cardForItem, cardsById, githubIssueRepo, githubRepoCount } from "./cardForItem";
import type { PromptInfo } from "./api.ado";

// The match over one table (fixtures/card-for-item.json): every row's item, and
// the card it opens or none. MyWork.test.tsx draws the same table as rows.
const cards = cardsById(table.cards as unknown as PromptInfo[]);
const ghCards = cardsById(table.github.cards as unknown as PromptInfo[]);

describe("which tracker row has a card", () => {
  it.each(table.rows.map((r) => [r.item, r.card, r.why] as const))(
    "Azure DevOps row %s -> %s (%s)",
    (item, file) => {
      expect(cardForItem(cards, item)?.file ?? null).toBe(file);
      // An id is a string; the row's number and its string read the same.
      expect(cardForItem(cards, String(item))?.file ?? null).toBe(file);
    },
  );

  it.each(table.github.rows.map((r) => [r.url, r.singleRepo, r.card, r] as const))(
    "GitHub row %s (one repo: %s) -> %s",
    (url, singleRepo, file, r) => {
      expect([r.why, cardForItem(ghCards, r.item, { url, singleRepo })?.file ?? null]).toEqual([
        r.why,
        file,
      ]);
    },
  );

  it("no card list yet is no match, never an error", () => {
    expect(cardForItem(cardsById(undefined), 141)).toBeUndefined();
  });
});

describe("the repo a GitHub match compares", () => {
  it.each([
    ["https://github.com/Owner/Repo/issues/12", "owner/repo"],
    ["https://github.com/owner/repo/pull/12", null],
    ["https://dev.azure.com/org/project/_workitems/edit/12", null],
    [null, null],
  ])("%s -> %s", (url, repo) => {
    expect(githubIssueRepo(url)).toBe(repo);
  });

  // The mirror of tracker_repos: an address naming a repo is one; else each project's repo.
  it.each([
    ["https://github.com/owner/repo", [], 1],
    ["https://github.com/owner", [{ repo: "a" }, { repo: "b" }], 2],
    ["https://github.com/owner", [{ repo: "a" }, { repo: "" }], 1],
    ["https://github.com/owner", [], 0],
    ["", [{ repo: "a" }], 0],
    [null, undefined, 0],
  ])("%s with %j reads %s repos", (org, projects, n) => {
    expect(githubRepoCount(org, projects)).toBe(n);
  });
});
