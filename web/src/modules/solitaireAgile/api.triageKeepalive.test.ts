import { configureStore } from "@reduxjs/toolkit";
import { api } from "../../shell/api";
import { triageEndpoints } from "./api.solitaireAgile";

// A held Route or CloseItem sent as the page goes away (pagehide) must outlive
// it: the mutation's `keepalive` reaches the Request fetchBaseQuery builds, and
// the fetch is called within the same task -- before any timer could run, so
// before the page is gone.

type Captured = { url: string; keepalive: boolean; at: "sync-task" | "later" };

// jsdom has no Request or Response: a stand-in that keeps what the init said,
// the keepalive flag among it, as the browser's Request does.
class StubRequest {
  readonly url: string;
  readonly method: string;
  readonly headers: Headers;
  readonly keepalive: boolean;
  constructor(url: string, init: { method?: string; headers?: Headers; keepalive?: boolean } = {}) {
    this.url = url;
    this.method = init.method ?? "GET";
    this.headers = init.headers instanceof Headers ? init.headers : new Headers(init.headers);
    this.keepalive = init.keepalive === true;
  }
  clone() {
    return this;
  }
}
class StubResponse {
  readonly ok = true;
  readonly status = 200;
  readonly headers = new Headers({ "content-type": "application/json" });
  clone() {
    return this;
  }
  async text() {
    return JSON.stringify({ command: "Route", status: "success" });
  }
}

const g = globalThis as unknown as Record<string, unknown>;
const saved = { fetch: g.fetch, Request: g.Request, Response: g.Response };
afterEach(() => Object.assign(g, saved));

function storeWithFetch(captured: Captured[], phase: { now: Captured["at"] }) {
  g.Request = StubRequest;
  g.Response = StubResponse;
  g.fetch = (req: StubRequest) => {
    captured.push({ url: req.url, keepalive: req.keepalive, at: phase.now });
    return Promise.resolve(new StubResponse());
  };
  return configureStore({
    reducer: { [api.reducerPath]: api.reducer },
    middleware: (d) => d().concat(api.middleware),
  });
}

it("Route and CloseItem carry keepalive to fetch, called before the task ends", async () => {
  const captured: Captured[] = [];
  const phase: { now: Captured["at"] } = { now: "sync-task" };
  const store = storeWithFetch(captured, phase);
  void store.dispatch(
    triageEndpoints.endpoints.runRoute.initiate({ params: ["217"], keepalive: true }),
  );
  void store.dispatch(
    triageEndpoints.endpoints.runTriageClose.initiate({ params: ["218"], keepalive: true }),
  );
  // Microtasks drain at the end of the task, as after a pagehide listener; a timer is later.
  await new Promise((resolve) => setTimeout(resolve, 0));
  phase.now = "later";
  expect(captured).toEqual([
    expect.objectContaining({ keepalive: true, at: "sync-task" }),
    expect.objectContaining({ keepalive: true, at: "sync-task" }),
  ]);
  expect(captured[0].url).toMatch(/cmd\/Route$/);
  expect(captured[1].url).toMatch(/cmd\/CloseItem$/);
});

it("a plain send asks for no keepalive", async () => {
  const captured: Captured[] = [];
  const store = storeWithFetch(captured, { now: "sync-task" });
  void store.dispatch(triageEndpoints.endpoints.runRoute.initiate({ params: ["217"] }));
  await new Promise((resolve) => setTimeout(resolve, 0));
  expect(captured).toHaveLength(1);
  expect(captured[0].keepalive).toBe(false);
});
