import { act, renderHook } from "@testing-library/react";
import type { ReactNode } from "react";
import { MemoryRouter, useLocation } from "react-router";
import { CARD_URL_AXES, cardFiltersInAddress, cardFiltersOf, useCardFilters } from "./cardFilters";
import { initialFilters } from "./filterDefaults";

// The shell's card filters are the ADDRESS's on every Space but a GitHub one, so a
// choice survives a reload; the store's on a GitHub Space.

const stored = {
  typeFilter: "Task",
  linkFilter: "Custom",
  stateFilter: "In Progress",
  activeRepo: "api",
};

function setup(path: string, env: { tracker?: string } | undefined) {
  const setters = {
    setTypeFilter: jest.fn(),
    setLinkFilter: jest.fn(),
    setStateFilter: jest.fn(),
    setActiveRepo: jest.fn(),
  };
  const wrapper = ({ children }: { children: ReactNode }) => (
    <MemoryRouter initialEntries={[path]}>{children}</MemoryRouter>
  );
  const r = renderHook(
    () => ({ filters: useCardFilters(env, stored, setters), where: useLocation() }),
    { wrapper },
  );
  return {
    ...r,
    setters,
    where: () => r.result.current.where.pathname + r.result.current.where.search,
  };
}

describe("the card filters' home", () => {
  it.each<[{ tracker?: string } | undefined, boolean]>([
    [{ tracker: "ado" }, true],
    [{ tracker: "none" }, true],
    [{}, true],
    [{ tracker: "github" }, false],
    // Until /env answers nothing is read from the address.
    [undefined, false],
  ])("%j: in the address is %s", (env, want) => {
    expect(cardFiltersInAddress(env)).toBe(want);
  });

  it("a bare address is the store's defaults", () => {
    const values = Object.fromEntries(CARD_URL_AXES.map((a) => [a.key, a.default]));
    expect(cardFiltersOf(values)).toEqual({
      typeFilter: initialFilters.typeFilter,
      linkFilter: initialFilters.linkFilter,
      stateFilter: initialFilters.stateFilter,
      activeRepo: initialFilters.activeRepo,
    });
  });
});

describe("useCardFilters", () => {
  it("on Azure DevOps reads every value from the address -- a reload opens on it", () => {
    const { result } = setup("/board?type=Bug&link=Linked&lane=Active&project=web", {
      tracker: "ado",
    });
    expect(result.current.filters).toMatchObject({
      typeFilter: "Bug",
      linkFilter: "Linked",
      stateFilter: "Active",
      activeRepo: "web",
    });
  });

  it("on Azure DevOps a bare address is the defaults, not the store's values", () => {
    const { result } = setup("/board", { tracker: "ado" });
    expect(result.current.filters).toMatchObject({
      typeFilter: "All",
      linkFilter: "All",
      stateFilter: "All",
      activeRepo: null,
    });
  });

  it("a link that is not a choice reads as All", () => {
    const { result } = setup("/board?link=Maybe", { tracker: "ado" });
    expect(result.current.filters.linkFilter).toBe("All");
  });

  it("on Azure DevOps the setters write the address, and a default is never written", () => {
    const { result, setters, where } = setup("/board", { tracker: "ado" });
    act(() => result.current.filters.setTypeFilter("Bug"));
    expect(where()).toBe("/board?type=Bug");
    act(() => result.current.filters.setActiveRepo("web"));
    expect(where()).toBe("/board?type=Bug&project=web");
    act(() => result.current.filters.setActiveRepo(null));
    act(() => result.current.filters.setTypeFilter("All"));
    expect(where()).toBe("/board");
    expect(setters.setTypeFilter).not.toHaveBeenCalled();
    expect(setters.setActiveRepo).not.toHaveBeenCalled();
  });

  it("on GitHub the store holds them, and the address is not read or written", () => {
    const { result, setters, where } = setup("/board?type=Bug", { tracker: "github" });
    expect(result.current.filters).toMatchObject(stored);
    act(() => result.current.filters.setStateFilter("Active"));
    expect(setters.setStateFilter).toHaveBeenCalledWith("Active");
    expect(where()).toBe("/board?type=Bug");
  });
});
