import { ALL_ROLES, ALL_STATES, ALL_VALUE, axisOptions } from "./axisOptions";

// A panel dropdown names its axis in the option that filters nothing; the
// value stays "All", which every filter rule reads, and the other options keep
// their own names.
describe("axisOptions", () => {
  it("names the All option for its axis and leaves the rest", () => {
    expect(axisOptions(["All", "Active", "InProgress"], ALL_STATES)).toEqual([
      { value: "All", label: "All states" },
      { value: "Active", label: "Active" },
      { value: "InProgress", label: "InProgress" },
    ]);
    expect(axisOptions(["All", "Author", "Reviewer"], ALL_ROLES)[0]).toEqual({
      value: ALL_VALUE,
      label: "All roles",
    });
  });
});
