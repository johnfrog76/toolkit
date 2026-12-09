import { STATUS } from "../../shell/consts";
import {
  emptyLaneTitle,
  laneBadgeColor,
  laneBadgeGlyph,
  laneConfigKey,
  laneLabel,
} from "./laneNames";

describe("laneLabel", () => {
  const demo = { Active: "To do", "In Progress": "Doing", "Code Review": "Waiting", Done: "Done" };

  it("prints the org's own word for a lane, keyed by the contract's word", () => {
    expect(laneLabel(demo, "Active")).toBe("To do");
    expect(laneLabel(demo, "Code Review")).toBe("Waiting");
  });

  it("an org that says nothing is called by the contract's words -- an ADO user sees no change", () => {
    expect(laneLabel(undefined, "Code Review")).toBe("Code Review");
    expect(laneLabel({}, "In Progress")).toBe("In Progress");
  });

  it("a state the org did not name keeps its contract word", () => {
    expect(laneLabel({ Active: "To do" }, "Done")).toBe("Done");
  });
});

// laneConfigKey: the write side. The
// contract word is what /env's laneNames map is keyed by; Config -Set (and
// PUT /api/config) take the schema's camelCase spelling instead
// (Scripts/Get-ConfigSchema.ps1), so this is the one place that translates
// between the two rather than each caller carrying its own copy.
describe("laneConfigKey", () => {
  it("builds the dotted config key for each contract word, camelCase", () => {
    expect(laneConfigKey("demo", "Backlog")).toBe("spaces.demo.laneNames.backlog");
    expect(laneConfigKey("demo", "Active")).toBe("spaces.demo.laneNames.active");
    expect(laneConfigKey("demo", "In Progress")).toBe("spaces.demo.laneNames.inProgress");
    expect(laneConfigKey("demo", "Code Review")).toBe("spaces.demo.laneNames.codeReview");
    expect(laneConfigKey("demo", "Done")).toBe("spaces.demo.laneNames.done");
  });

  it("names the org it is for -- two spaces never collide", () => {
    expect(laneConfigKey("acme", "Active")).toBe("spaces.acme.laneNames.active");
  });
});

describe("a state's badge", () => {
  it("Done carries a check, so it never reads like Active, which shares its quiet colour", () => {
    expect(laneBadgeColor(STATUS.done)).toBe(laneBadgeColor(STATUS.active));
    expect(laneBadgeGlyph(STATUS.done)).toBeDefined();
  });

  it("no other state carries a glyph, and none is drawn in the danger tone", () => {
    for (const s of [STATUS.backlog, STATUS.active, STATUS.inProgress, STATUS.codeReview]) {
      expect(laneBadgeGlyph(s)).toBeUndefined();
    }
    for (const s of Object.values(STATUS)) expect(laneBadgeColor(s)).not.toBe("danger");
  });
});

describe("emptyLaneTitle", () => {
  it.each([
    ["Backlog", undefined, false, "No cards in Backlog"],
    ["Active", undefined, false, "No cards in Active"],
    ["In Progress", undefined, false, "No cards in In Progress"],
    ["Code Review", undefined, false, "No cards in Code Review"],
    ["Done", undefined, false, "No cards in Done"],
    ["Code Review", { "Code Review": "Waiting" }, false, "No cards in Waiting"],
    ["Active", { Active: "To Do Soon" }, false, "No cards in To Do Soon"],
    ["Backlog", undefined, true, "No matches in Backlog"],
    ["Active", { Active: "To do" }, true, "No matches in To do"],
    ["Done", { Active: "To do" }, true, "No matches in Done"],
  ])("%s with names %j, narrowed %s, reads %s", (status, names, narrowed, title) => {
    expect(emptyLaneTitle(names, status, narrowed)).toBe(title);
  });
});
