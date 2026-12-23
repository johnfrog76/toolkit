/**
 * A card id that names its repository, `<repo>#<n>`, reaches the bridge whole.
 * The web hands what was typed to `POST /api/cmd/{name}` as one argv element and
 * the verb's resolver reads the form, so a body that dropped or split the `#`
 * would send the verb a different card with no suite noticing.
 */
import { bodies, fetched } from "./api.ado.tags.fetchStub";
import { configureStore } from "@reduxjs/toolkit";
import { api } from "../../shell/api";
import { adoEndpoints } from "./api.ado";

function makeStore() {
  return configureStore({
    reducer: { [api.reducerPath]: api.reducer },
    middleware: (getDefault) => getDefault().concat(api.middleware),
  });
}

describe("a repository-qualified card id through the bridge", () => {
  beforeEach(() => {
    fetched.length = 0;
    bodies.length = 0;
  });

  it("travels in the request body as one argument, whole", async () => {
    const store = makeStore();
    await store.dispatch(
      adoEndpoints.endpoints.runCommand.initiate({ name: "Archive", params: ["b#12"] }),
    );
    const at = fetched.findIndex((u) => u.endsWith("cmd/Archive"));
    expect(at).toBeGreaterThanOrEqual(0);
    const sent = JSON.parse(String(bodies[at])) as { params: string[] };
    expect(sent.params).toEqual(["b#12"]);
  });
});
