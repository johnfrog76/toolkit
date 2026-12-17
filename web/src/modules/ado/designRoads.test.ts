import { roadsFor } from "./designRoads";

type D = Parameters<typeof roadsFor>[0];
const file = (archived: boolean) =>
  ({ name: "x.md", archived }) as unknown as NonNullable<D["note"]>;

describe("roadsFor", () => {
  const rows: [string, D["note"] | undefined, D["spec"] | undefined, string[]][] = [
    ["live note only", file(false), undefined, ["spec", "shipped", "dropped"]],
    ["live note, live spec", file(false), file(false), ["complete", "dropped"]],
    [
      "live note, archived spec (offers no graduation)",
      file(false),
      file(true),
      ["shipped", "dropped"],
    ],
    ["archived note, live spec", file(true), file(false), ["complete", "dropped"]],
    ["archived note, archived spec", file(true), file(true), []],
    ["live spec only", undefined, file(false), ["complete", "dropped"]],
    ["nothing", undefined, undefined, []],
  ];
  it.each(rows)("%s", (_n, note, spec, want) => {
    expect(roadsFor({ state: "Design", note, spec } as unknown as D)).toEqual(want);
  });
});
