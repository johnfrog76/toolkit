import { tokens } from "@fluentui/react-components";
import { SEV_CHOICES } from "./issueAxes";
import { effectiveIssueChoice } from "./useIssueChoices";
import { ISSUE_DEFAULTS } from "./issueAxes";
import { issueFilterAxes } from "./issueFilterAxes";
import { sevBadgeColor, sevBadgeColorOf, sevColor, severityNames } from "./severityNames";

describe("severityNames: the ceremony's list, else the shipped names", () => {
  it.each<[string, string[] | undefined, string[]]>([
    ["the shipped file", ["sev1", "sev2", "sev3"], ["sev1", "sev2", "sev3"]],
    ["an older agent (no field)", undefined, ["sev1", "sev2", "sev3"]],
    ["an empty list", [], ["sev1", "sev2", "sev3"]],
    ["a ceremony's own names, in its order", ["p1", "p2", "p3", "p4"], ["p1", "p2", "p3", "p4"]],
  ])("%s", (_n, sent, want) => {
    expect(severityNames({ triageSeverities: sent })).toEqual(want);
  });

  it("env not loaded yet reads as the shipped names", () => {
    expect(severityNames(undefined)).toEqual([...SEV_CHOICES]);
  });
});

describe("the rank colours: red, orange, then yellow for the third and every later rank", () => {
  it("draws the same three tokens as before", () => {
    expect([0, 1, 2, 3, 9].map(sevColor)).toEqual([
      tokens.colorPaletteRedForeground1,
      tokens.colorPaletteDarkOrangeForeground1,
      tokens.colorPaletteYellowForeground1,
      tokens.colorPaletteYellowForeground1,
      tokens.colorPaletteYellowForeground1,
    ]);
  });

  it("maps to the Badge colours the shipped names always wore", () => {
    expect(SEV_CHOICES.map((n) => sevBadgeColorOf(n, SEV_CHOICES))).toEqual([
      "danger",
      "severe",
      "warning",
    ]);
    expect(sevBadgeColor(5)).toBe("warning");
  });

  it("colours by rank in the list, and a label outside it by nothing", () => {
    const names = ["p1", "p2", "p3", "p4"];
    expect(names.map((n) => sevBadgeColorOf(n, names))).toEqual([
      "danger",
      "severe",
      "warning",
      "warning",
    ]);
    expect(sevBadgeColorOf("sev1", names)).toBeUndefined();
  });
});

describe("the severity axis against the list", () => {
  const stored = { ...ISSUE_DEFAULTS, sev: "p1" };
  it("a name in the list stands", () => {
    expect(effectiveIssueChoice(stored, [], ["p1", "p2"]).choice.sev).toBe("p1");
  });
  it("a name the list does not carry resets to the default, and all stays all", () => {
    expect(effectiveIssueChoice(stored, [], [...SEV_CHOICES]).choice.sev).toBe("all");
    expect(effectiveIssueChoice(ISSUE_DEFAULTS, [], ["p1"]).choice.sev).toBe("all");
  });
  it("with no list given the shipped names stand", () => {
    expect(effectiveIssueChoice({ ...ISSUE_DEFAULTS, sev: "sev2" }, []).choice.sev).toBe("sev2");
  });
  it("the filter offers any sev then the list, in its order; shipped by default", () => {
    const values = (a: ReturnType<typeof issueFilterAxes>) =>
      a.find((x) => x.key === "sev")!.choices.map((c) => c.value);
    expect(values(issueFilterAxes([], [], []))).toEqual(["all", "sev1", "sev2", "sev3"]);
    expect(values(issueFilterAxes([], [], [], ["p1", "p2", "p3", "p4"]))).toEqual([
      "all",
      "p1",
      "p2",
      "p3",
      "p4",
    ]);
  });
});
