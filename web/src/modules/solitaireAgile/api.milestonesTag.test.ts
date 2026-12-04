/**
 * The two GitHub milestones reads -- the Stats card's GET /api/milestones (core) and
 * the Releases tab's GET /api/ritual/milestones (Team Agile) -- provide ONE tag,
 * the core's MILESTONES_TAG, so the browser cannot hold two moments the agent never
 * served (#321): a Refresh on either page refetches the other's read, and so does a
 * write that can move an issue between milestones. Pinned at the slice, like
 * api.ado.tags.test.ts.
 */
import { fetched } from "../ado/api.ado.tags.fetchStub";
import { configureStore } from "@reduxjs/toolkit";
import { api } from "../../shell/api";
import { adoEndpoints } from "../ado/api.ado";
import { milestonesEndpoints, triageEndpoints } from "./api.solitaireAgile";

/** The plain reads of each route: a refresh's own `?refresh=1` ask is not one. */
const stats = () => fetched.filter((u) => /\/milestones$/.test(u) && !u.includes("ritual")).length;
const tab = () => fetched.filter((u) => /ritual\/milestones(\?space=[^&]*)?$/.test(u)).length;

async function settle() {
  for (let i = 0; i < 10; i++) await new Promise((r) => setTimeout(r, 0));
}

async function bothPagesOpen() {
  fetched.length = 0;
  const store = configureStore({
    reducer: { [api.reducerPath]: api.reducer },
    middleware: (getDefault) => getDefault().concat(api.middleware),
  });
  await Promise.all([
    store.dispatch(adoEndpoints.endpoints.getMilestones.initiate()),
    store.dispatch(milestonesEndpoints.endpoints.getRitualMilestones.initiate("widgets")),
  ]);
  expect([stats(), tab()]).toEqual([1, 1]);
  return store;
}

describe("one milestones tag, both pages", () => {
  it("a Refresh on the Releases tab refetches the Stats card's read", async () => {
    const store = await bothPagesOpen();
    await store.dispatch(milestonesEndpoints.endpoints.refreshRitualMilestones.initiate("widgets"));
    await settle();
    expect(fetched.some((u) => u.endsWith("ritual/milestones?space=widgets&refresh=1"))).toBe(true);
    expect([stats(), tab()]).toEqual([2, 2]);
  });

  it("a Refresh on the Stats card refetches the Releases tab's read", async () => {
    const store = await bothPagesOpen();
    await store.dispatch(adoEndpoints.endpoints.refreshMilestones.initiate());
    await settle();
    expect(fetched.some((u) => u.endsWith("milestones?refresh=1"))).toBe(true);
    expect([stats(), tab()]).toEqual([2, 2]);
  });

  it.each([
    ["CloseItem", () => adoEndpoints.endpoints.resolveBug.initiate({ workItemId: 5 } as never)],
    ["EditItem", () => adoEndpoints.endpoints.editWorkItem.initiate({ id: 5 } as never)],
    ["NewItem", () => adoEndpoints.endpoints.createAdoItem.initiate({ title: "x" } as never)],
    [
      "Route",
      () => triageEndpoints.endpoints.runRoute.initiate({ params: ["5", "-Milestone", "M2"] }),
    ],
  ])("%s refetches both", async (_verb, write) => {
    const store = await bothPagesOpen();
    await store.dispatch(write() as never);
    await settle();
    expect([stats(), tab()]).toEqual([2, 2]);
  });
});
