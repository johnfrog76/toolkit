import { act, fireEvent, render, screen, within } from "@testing-library/react";
import { useEffect, useState } from "react";
import { MemoryRouter, useLocation } from "react-router";
import { FOCUS_SEARCH_HINT, FocusFilterBar } from "./FocusFilterBar";
import type { PRInfo } from "./api.ado";

// The Focus tab's bar on an Azure DevOps Space: the shared frame over Focus's axes. The
// frame's own behaviour is shared/FilterBar.test.tsx's; this is what Focus hands it, and
// where each choice goes -- the shell's filters, or the address.
jest.mock("../../shell/api", () => ({
  useGetEnvQuery: () => ({
    data: { tracker: "ado", cardTypes: ["Bug"], config: { projects: [] } },
  }),
}));
jest.mock("./homeTabs", () => ({ homeTabPlan: () => ({ cards: ["status", "work", "prs"] }) }));
const PRS = [
  { role: "Author", reviewers: [{ name: "r", unique_name: "r", vote: -5, has_declined: false }] },
  { role: "Author", reviewers: [] },
] as unknown as PRInfo[];
jest.mock("./api.ado", () => ({
  useGetStatusQuery: () => ({ data: { prompts: [{ status: "Active", type: "Bug" }] } }),
  useGetWorkItemsQuery: () => ({ data: { items: [{ state: "Active" }, { state: "New" }] } }),
  useGetPrsQuery: () => ({ data: { prs: PRS } }),
}));

// Every location the router passes through: a navigation adds one.
const visited: string[] = [];
beforeEach(() => {
  visited.length = 0;
});
function Where() {
  const loc = useLocation();
  useEffect(() => {
    visited.push(loc.pathname + loc.search);
  }, [loc.key, loc.pathname, loc.search]);
  return <div data-testid="where">{loc.pathname + loc.search}</div>;
}

function Shell() {
  const [lane, setLane] = useState("All");
  const [text, setText] = useState("");
  return (
    <>
      <FocusFilterBar
        value={text}
        onChange={setText}
        activeRepo={null}
        onRepoChange={() => {}}
        stateFilter={lane}
        onStateChange={setLane}
        stateOptions={[]}
        typeFilter="All"
        onTypeChange={() => {}}
      />
      <div data-testid="lane">{lane}</div>
      <Where />
    </>
  );
}

const mount = (path = "/") =>
  render(
    <MemoryRouter initialEntries={[path]}>
      <Shell />
    </MemoryRouter>,
  );
const openPanel = () => fireEvent.click(screen.getByRole("button", { name: /^Filters\b/ }));
const group = (label: string) => screen.getByRole("radiogroup", { name: label });
const checked = (label: string) =>
  within(group(label))
    .getAllByRole("radio")
    .filter((r) => r.getAttribute("aria-checked") === "true")
    .map((r) => r.querySelector("[data-chip-label]")?.textContent);

describe("the Focus tab's bar", () => {
  it("searches card id, title or file", () => {
    mount();
    expect(screen.getByRole("searchbox").getAttribute("placeholder")).toBe(FOCUS_SEARCH_HINT);
    expect(FOCUS_SEARCH_HINT).toBe("Card id, title or file");
  });

  it("draws the defaults selected, counts nothing, and writes nothing to the address", () => {
    mount();
    expect(screen.getByRole("button", { name: /^Filters\b/ }).textContent).toBe("Filters");
    openPanel();
    expect(checked("Work state")).toEqual(["Active"]);
    expect(checked("PR role")).toEqual(["Needs you"]);
    expect(checked("Card lane")).toEqual(["All"]);
    expect(screen.getByTestId("where").textContent).toBe("/");
  });

  it("a choice off the default goes to the address, and counts", () => {
    mount();
    openPanel();
    const allRoles = within(group("PR role"))
      .getAllByRole("radio")
      .find((r) => r.textContent?.startsWith("All roles"))!;
    fireEvent.click(allRoles);
    expect(screen.getByTestId("where").textContent).toBe("/?prRole=All");
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
  });

  it("reads a choice back from the address", () => {
    mount("/?workState=New");
    openPanel();
    expect(checked("Work state")).toEqual(["New"]);
    expect(screen.getByRole("button", { name: "Filters 1 active" })).toBeTruthy();
  });

  it("Card lane is the shell's lane filter, not the address", () => {
    mount();
    openPanel();
    const active = within(group("Card lane"))
      .getAllByRole("radio")
      .find((r) => r.textContent?.startsWith("Active"))!;
    fireEvent.click(active);
    expect(screen.getByTestId("lane").textContent).toBe("Active");
    expect(screen.getByTestId("where").textContent).toBe("/");
  });

  it("counts each choice, and a choice with nothing in it is dimmed, not disabled", () => {
    mount();
    openPanel();
    const radio = (name: string) =>
      within(group("PR role"))
        .getAllByRole("radio")
        .find((r) => r.querySelector("[data-chip-label]")?.textContent === name)!;
    expect(radio("Needs you").textContent).toBe("Needs you1");
    expect(radio("Author").textContent).toBe("Author2");
    expect(radio("Author").hasAttribute("data-zero")).toBe(false);
    expect(radio("Reviewer").hasAttribute("data-zero")).toBe(true);
    expect(radio("Reviewer").getAttribute("aria-disabled")).toBeNull();
  });

  it("Clear all puts every axis back, and the address with it", async () => {
    mount("/?workState=All&prRole=Author");
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    });
    expect(screen.getByTestId("where").textContent).toBe("/");
    expect(screen.getByRole("button", { name: /^Filters\b/ }).textContent).toBe("Filters");
  });

  it("Clear all with nothing in the address pushes no history entry", async () => {
    mount();
    openPanel();
    const lane = within(group("Card lane"))
      .getAllByRole("radio")
      .find((r) => r.textContent?.startsWith("Active"))!;
    fireEvent.click(lane);
    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Clear all" }));
    });
    expect(screen.getByTestId("lane").textContent).toBe("All");
    expect(visited).toEqual(["/"]);
  });

  it("a Work state in the address that no item carries is drawn selected", () => {
    mount("/?workState=Closed");
    openPanel();
    expect(checked("Work state")).toEqual(["Closed"]);
  });
});
