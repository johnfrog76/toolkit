import { activeChips, filtersInForce, narrowedCount } from "./filterAxes";
import type { FilterAxis } from "./filterAxes";

// The frame's rules: chips and the count are derived from the axes and their values,
// and a default is never a chip and never counted.
const AXES: FilterAxis[] = [
  {
    key: "state",
    label: "Status",
    default: "open",
    choices: [
      { value: "all", label: "all issues" },
      { value: "open", label: "open" },
      { value: "closed", label: "closed" },
    ],
  },
  {
    key: "kind",
    label: "Type",
    default: "all",
    choices: [
      { value: "all", label: "any kind" },
      { value: "bug", label: "bug" },
    ],
    count: () => 3,
  },
  {
    key: "sev",
    label: "Severity",
    default: "all",
    choices: [
      { value: "all", label: "any sev" },
      { value: "sev2", label: "sev2" },
    ],
  },
];

describe("activeChips and filtersInForce", () => {
  it.each<[string, Record<string, string>, string, string[], number]>([
    ["nothing chosen", {}, "", [], 0],
    [
      "every axis at its default, spelled out",
      { state: "open", kind: "all", sev: "all" },
      "",
      [],
      0,
    ],
    ["one axis off its default", { kind: "bug" }, "", ["bug"], 1],
    ["two, in the axes' order", { sev: "sev2", kind: "bug" }, "", ["bug", "sev2"], 2],
    ["a choice named by its label", { state: "all" }, "", ["all issues"], 1],
    ["a value no choice carries is named by itself", { state: "draft" }, "", ["draft"], 1],
    ["the search counts, but is no chip", {}, "auth", [], 1],
    ["blank search counts nothing", {}, "   ", [], 0],
    ["chips and search together", { kind: "bug", sev: "sev2" }, "auth", ["bug", "sev2"], 3],
    ["a key no axis has is ignored", { worker: "opus" }, "", [], 0],
  ])("%s", (_name, values, text, chips, count) => {
    expect(activeChips(AXES, values).map((c) => c.label)).toEqual(chips);
    expect(filtersInForce(AXES, values, text)).toBe(count);
  });

  it("a chip carries its axis's key and value, so its × can reset it", () => {
    expect(activeChips(AXES, { sev: "sev2" })).toEqual([
      { key: "sev", value: "sev2", label: "sev2" },
    ]);
  });
});

describe("narrowedCount", () => {
  it.each<[number, number, boolean, number | string]>([
    [154, 154, false, 154],
    [11, 154, true, "11 of 154"],
    [154, 154, true, "154 of 154"],
    [0, 3, true, "0 of 3"],
  ])("%i shown of %i, narrowed %s: %s", (shown, total, narrowed, want) => {
    expect(narrowedCount(shown, total, narrowed)).toBe(want);
  });
});
