import { act, render } from "@testing-library/react";
import { MemoryRouter, Route, Routes, useLocation, useNavigate } from "react-router";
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

  it("an axis change with replace takes the place of the entry it is on", () => {
    mount();
    act(() => hook.set("kind", "bug"));
    act(() => hook.set("kind", "feat", { replace: true }));
    act(() => hook.set("state", "closed", { replace: true }));
    expect(where).toBe("?kind=feat&state=closed");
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

  // A page holds several instances over one address -- the shell's card filters, the bar's
  // own, Home's reset -- so a write through one and then another, before the page renders
  // again, must compose exactly as two writes through one instance do.
  it("two writes through different instances with no render between them both land", () => {
    let other: UrlFilters | undefined;
    const OTHER_AXES: readonly UrlAxis[] = [{ key: "sort", default: "new" }];
    function Other() {
      other = useUrlFilters(OTHER_AXES);
      return null;
    }
    render(
      <MemoryRouter initialEntries={["/backlog?other=1"]}>
        <Probe />
        <Other />
      </MemoryRouter>,
    );
    act(() => {
      hook.set("state", "closed");
      other!.set("sort", "old");
    });
    expect(where).toBe("?other=1&state=closed&sort=old");
    act(() => {
      other!.set("sort", "top");
      hook.set("kind", "bug");
      other!.setText("auth");
    });
    expect(where).toBe("?other=1&state=closed&sort=top&kind=bug&q=auth");
    // A step back is an address that changed from outside: every instance starts from it.
    act(() => navigate(-1));
    expect(where).toBe("?other=1&state=closed&sort=top");
    act(() => {
      other!.reset();
      hook.set("worker", "opus");
    });
    expect(where).toBe("?other=1&state=closed&worker=opus");
  });

  // Two routers never share a last write: each starts from its own address.
  it("instances under different routers do not share the address", () => {
    let a: UrlFilters | undefined;
    let b: UrlFilters | undefined;
    const seen: Record<string, string> = {};
    function One({ name }: { name: string }) {
      const f = useUrlFilters(AXES);
      if (name === "a") a = f;
      else b = f;
      seen[name] = useLocation().search;
      return null;
    }
    render(
      <>
        <MemoryRouter initialEntries={["/x?kind=bug"]}>
          <One name="a" />
        </MemoryRouter>
        <MemoryRouter initialEntries={["/y?state=closed"]}>
          <One name="b" />
        </MemoryRouter>
      </>,
    );
    act(() => {
      a!.set("worker", "opus");
      b!.set("kind", "feat");
    });
    expect(seen).toEqual({ a: "?kind=bug&worker=opus", b: "?state=closed&kind=feat" });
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

// A write the page never rendered -- a choice, then a link away in the same handler -- must not
// follow the router to the next page, even when that page's address holds the same search the
// last one rendered (none at all, most often): the next write starts from the page it is on.
describe("useUrlFilters: a write the page never rendered stays behind", () => {
  let a: UrlFilters | undefined;
  let b: UrlFilters | undefined;
  let where = "";
  let navigate: NavigateFunction;
  function A() {
    a = useUrlFilters(AXES);
    return null;
  }
  function B() {
    b = useUrlFilters(AXES);
    return null;
  }
  function Where() {
    const loc = useLocation();
    navigate = useNavigate();
    where = loc.pathname + loc.search;
    return null;
  }
  const mount = (path: string) =>
    render(
      <MemoryRouter initialEntries={[path]}>
        <Where />
        <Routes>
          <Route path="/p1" element={<A />} />
          <Route path="/p2" element={<B />} />
        </Routes>
      </MemoryRouter>,
    );

  it.each<[string, string, string, string]>([
    ["to an empty search", "/p1", "/p2", "/p2?state=closed"],
    ["to the same search", "/p1?other=1", "/p2?other=1", "/p2?other=1&state=closed"],
  ])("a choice, then a link %s: the next page's instance starts clean", (_, from, to, want) => {
    mount(from);
    act(() => {
      a!.set("kind", "bug");
      navigate(to);
    });
    expect(where).toBe(to);
    act(() => b!.set("state", "closed"));
    expect(where).toBe(want);
  });

  it("an instance that stays mounted starts from the page it is on", () => {
    let kept: UrlFilters | undefined;
    function Kept() {
      kept = useUrlFilters(AXES);
      return null;
    }
    render(
      <MemoryRouter initialEntries={["/p1"]}>
        <Where />
        <Kept />
      </MemoryRouter>,
    );
    act(() => {
      kept!.set("kind", "bug");
      navigate("/p2");
    });
    act(() => kept!.set("state", "closed"));
    expect(where).toBe("/p2?state=closed");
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
