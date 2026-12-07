import { act, render } from "@testing-library/react";
import { MemoryRouter, useLocation, useNavigate } from "react-router";
import type { NavigateFunction } from "react-router";
import { readUrlChoices, useUrlFilters, writeUrlChoices } from "./useUrlFilters";
import type { UrlAxis, UrlFilters } from "./useUrlFilters";

const AXES: readonly UrlAxis[] = [
  { key: "state", default: "open", valid: (v) => ["all", "open", "closed"].includes(v) },
  { key: "kind", default: "all", valid: (v) => ["all", "bug", "feat", "issue"].includes(v) },
  { key: "worker", default: "all" },
];

describe("readUrlChoices: what the address holds", () => {
  // A value that is not a choice is ignored and read as the default, never trusted.
  it.each<[string, Record<string, string>]>([
    ["", { state: "open", kind: "all", worker: "all" }],
    ["state=closed&kind=bug", { state: "closed", kind: "bug", worker: "all" }],
    ["state=bogus", { state: "open", kind: "all", worker: "all" }],
    ["kind=BUG", { state: "open", kind: "all", worker: "all" }],
    ["kind=", { state: "open", kind: "all", worker: "all" }],
    ["state=closed&state=open", { state: "closed", kind: "all", worker: "all" }],
    ["worker=opus", { state: "open", kind: "all", worker: "opus" }],
    ["worker=", { state: "open", kind: "all", worker: "all" }],
    ["other=1&kind=feat", { state: "open", kind: "feat", worker: "all" }],
  ])("?%s", (search, want) => {
    expect(readUrlChoices(new URLSearchParams(search), AXES)).toEqual(want);
  });
});

describe("writeUrlChoices: defaults are never written", () => {
  it.each<[string, Record<string, string>, string, string]>([
    ["", { state: "open", kind: "all", worker: "all" }, "", ""],
    ["", { state: "closed" }, "", "state=closed"],
    ["", { kind: "bug" }, "auth", "kind=bug&q=auth"],
    ["state=closed", { state: "open" }, "", ""],
    ["kind=bogus", { kind: "bogus" }, "", ""],
    ["other=1", { kind: "bug" }, "", "other=1&kind=bug"],
    ["q=auth", {}, "  ", ""],
  ])("from ?%s", (from, values, text, want) => {
    expect(writeUrlChoices(new URLSearchParams(from), AXES, values, text).toString()).toBe(want);
  });
});

describe("useUrlFilters", () => {
  let hook: UrlFilters;
  let where = "";
  let navigate: NavigateFunction;
  function Probe() {
    hook = useUrlFilters(AXES);
    const loc = useLocation();
    navigate = useNavigate();
    where = loc.search;
    return null;
  }
  const mount = (path = "/backlog") =>
    render(
      <MemoryRouter initialEntries={[path]}>
        <Probe />
      </MemoryRouter>,
    );

  it("reads the address and writes only what is off its default", () => {
    mount("/backlog?kind=bogus&state=closed");
    act(() => hook.set("worker", "opus"));
    // An invalid value is dropped the next time the choices are written.
    expect(where).toBe("?state=closed&worker=opus");
  });

  it("sets, resets and clears", () => {
    mount("/backlog?state=bogus&kind=bug");
    expect(hook.values).toEqual({ state: "open", kind: "bug", worker: "all" });
    act(() => hook.set("state", "closed"));
    expect(where).toBe("?state=closed&kind=bug");
    act(() => hook.set("kind", "all"));
    expect(where).toBe("?state=closed");
    act(() => hook.clear());
    expect(where).toBe("");
  });

  it("an axis change is a history entry; the search replaces the entry it is on", () => {
    mount();
    act(() => hook.set("kind", "bug"));
    act(() => hook.setText("a"));
    act(() => hook.setText("au"));
    act(() => hook.setText("auth"));
    expect(where).toBe("?kind=bug&q=auth");
    expect(hook.text).toBe("auth");
    // One step back is before the axis change, not before the last letter.
    act(() => navigate(-1));
    expect(where).toBe("");
  });

  // Two choices made before the page renders again -- a fast second click, or two writes in
  // one handler -- must both reach the address: each write starts from the address as the
  // last write left it, not from the one the page last rendered.
  it("two writes with no render between them both land", () => {
    mount("/backlog?other=1");
    act(() => {
      hook.set("state", "closed");
      hook.set("kind", "bug");
    });
    expect(where).toBe("?other=1&state=closed&kind=bug");
    act(() => {
      hook.set("worker", "opus");
      hook.setText("auth");
    });
    expect(where).toBe("?other=1&state=closed&kind=bug&worker=opus&q=auth");
    act(() => {
      hook.clear();
      hook.set("kind", "feat");
    });
    expect(where).toBe("?other=1&kind=feat");
  });

  it("keeps the same values object while the address does not change", () => {
    const r = mount("/backlog?kind=bug");
    const first = hook.values;
    r.rerender(
      <MemoryRouter initialEntries={["/backlog?kind=bug"]}>
        <Probe />
      </MemoryRouter>,
    );
    expect(hook.values).toBe(first);
  });
});

describe("useUrlFilters.reset", () => {
  let hook: UrlFilters;
  let where = "";
  let navigate: NavigateFunction;
  let key = "";
  function Probe() {
    hook = useUrlFilters(AXES);
    const loc = useLocation();
    navigate = useNavigate();
    where = loc.search;
    key = loc.key;
    return null;
  }
  const mount = (path: string) =>
    render(
      <MemoryRouter initialEntries={["/", path]} initialIndex={1}>
        <Probe />
      </MemoryRouter>,
    );

  it("clears in place: back goes where it went before, not to the old choices", () => {
    mount("/backlog?kind=bug&q=auth&other=1");
    act(() => hook.reset());
    expect(where).toBe("?other=1");
    act(() => navigate(-1));
    expect(where).toBe("");
  });

  it("with nothing to reset it does not navigate", () => {
    mount("/backlog?other=1");
    const before = key;
    act(() => hook.reset());
    expect(key).toBe(before);
  });
});
