/**
 * Check again, after `az login`: refreshEnv's first signed-in answer after a
 * signed-out /env resets what was read while signed out, so a tracker card that
 * is on the page asks again. A refresh that does not change the sign-in state
 * writes /env and nothing else.
 */
import { fetched } from "../modules/ado/api.ado.tags.fetchStub";
import { act, renderHook, waitFor } from "@testing-library/react";
import type { ReactNode } from "react";
import { Provider } from "react-redux";
import { configureStore } from "@reduxjs/toolkit";
import { api, justSignedIn } from "./api";
import { adoEndpoints } from "../modules/ado/api.ado";

const OUT = { needed: true, installed: true, signedIn: false, command: "az login" };
const IN = { needed: false, installed: true, signedIn: true, command: "az login" };

/** What /env answers next; every other route answers the stub's empty list. */
let envSignIn: typeof OUT | typeof IN = OUT;
const g = globalThis as unknown as Record<string, unknown>;
const base = g.fetch as (req: { url: string }) => Promise<unknown>;
g.fetch = async (req: { url: string }) => {
  if (!/\/api\/env(\?|$)/.test(req.url)) return base(req);
  fetched.push(req.url);
  const R = g.Response as new (text: string) => unknown;
  return new R(JSON.stringify({ tier: 1, tracker: "ado", azSignIn: envSignIn }));
};

function makeStore() {
  return configureStore({
    reducer: { [api.reducerPath]: api.reducer },
    middleware: (getDefault) => getDefault().concat(api.middleware),
  });
}

const workItemReads = () => fetched.filter((u) => /\/api\/work-items/.test(u)).length;

/** A page with /env and a tracker card on it, signed out. */
async function signedOutPage() {
  const store = makeStore();
  const wrapper = ({ children }: { children: ReactNode }) => (
    <Provider store={store}>{children}</Provider>
  );
  envSignIn = OUT;
  const page = renderHook(
    () => {
      api.endpoints.getEnv.useQuery();
      return adoEndpoints.endpoints.getWorkItems.useQuery();
    },
    { wrapper },
  );
  await waitFor(() => expect(page.result.current.isSuccess).toBe(true));
  expect(workItemReads()).toBe(1);
  return { store, page };
}

describe("Check again after signing in", () => {
  beforeEach(() => {
    fetched.length = 0;
  });

  it("asks a tracker card again once /env answers signed in", async () => {
    const { store } = await signedOutPage();
    envSignIn = IN;
    await act(async () => {
      await store.dispatch(api.endpoints.refreshEnv.initiate());
    });
    await waitFor(() => expect(workItemReads()).toBe(2));
    expect(api.endpoints.getEnv.select()(store.getState()).data?.azSignIn).toEqual(IN);
  });

  it("asks nothing again when the sign-in state is the same", async () => {
    const { store } = await signedOutPage();
    await act(async () => {
      await store.dispatch(api.endpoints.refreshEnv.initiate());
    });
    for (let i = 0; i < 10; i++) await act(() => new Promise((r) => setTimeout(r, 0)));
    expect(workItemReads()).toBe(1);
    expect(fetched.filter((u) => u.includes("env?refresh=1"))).toHaveLength(1);
  });

  it("reads the change from the strip's state, and only that change", () => {
    const NONE = { needed: false, installed: null, signedIn: null, command: "az login" };
    expect(justSignedIn(OUT, IN)).toBe(true);
    expect(justSignedIn(IN, IN)).toBe(false);
    expect(justSignedIn(OUT, OUT)).toBe(false);
    expect(justSignedIn(IN, OUT)).toBe(false);
    expect(justSignedIn(NONE, IN)).toBe(false);
    expect(justSignedIn(undefined, IN)).toBe(false);
    expect(justSignedIn(OUT, undefined)).toBe(false);
    // An expired sign-in that is signed in again is the same change; one still expired is not.
    const EXPIRED = {
      needed: true,
      expired: true,
      installed: true,
      signedIn: true,
      command: "az login",
    };
    expect(justSignedIn(EXPIRED, IN)).toBe(true);
    expect(justSignedIn(EXPIRED, EXPIRED)).toBe(false);
    expect(justSignedIn(IN, EXPIRED)).toBe(false);
  });
});
