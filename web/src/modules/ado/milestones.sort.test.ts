import { sortMilestoneTitles } from "./milestones";

describe("sortMilestoneTitles", () => {
  const rows: [string, string[], string[]][] = [
    ["empty", [], []],
    ["plain A to Z", ["Gamma", "Alpha", "Beta"], ["Alpha", "Beta", "Gamma"]],
    ["case is ignored", ["beta", "Alpha", "Gamma"], ["Alpha", "beta", "Gamma"]],
    ["lower case sorts before its capitalised twin", ["Going", "going"], ["going", "Going"]],
    ["the twins' order does not depend on arrival", ["going", "Going"], ["going", "Going"]],
    [
      "digits and punctuation",
      ["Phase 6: b", "Phase 10", "Phase 6: a"],
      ["Phase 6: a", "Phase 6: b", "Phase 10"],
    ],
    ["numbers sort by value", ["v1.10.0", "v1.9.0", "v1.2.0"], ["v1.2.0", "v1.9.0", "v1.10.0"]],
    ["sprints by number", ["Sprint 10", "Sprint 9"], ["Sprint 9", "Sprint 10"]],
  ];
  it.each(rows)("%s", (_name, input, expected) => {
    expect(sortMilestoneTitles(input)).toEqual(expected);
  });

  it("leaves its input alone", () => {
    const input = ["b", "a"];
    sortMilestoneTitles(input);
    expect(input).toEqual(["b", "a"]);
  });
});
