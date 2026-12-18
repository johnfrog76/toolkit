import { roadNeeds, roadWhat, roadsFor } from "./designRoads";

type D = Parameters<typeof roadsFor>[0];
const file = (archived: boolean) =>
  ({ name: "x.md", archived }) as unknown as NonNullable<D["note"]>;

describe("roadsFor", () => {
  const rows: [string, D["note"] | undefined, D["spec"] | undefined, string[]][] = [
    ["live note only", file(false), undefined, ["spec", "shipped", "dropped"]],
    ["live note, live spec", file(false), file(false), ["complete", "dropped"]],
    [
      "live note, archived spec (offers only the completion)",
      file(false),
      file(true),
      ["complete"],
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

describe("a live note whose spec is already archived", () => {
  const half = { note: file(false), spec: file(true) } as unknown as D;
  const whole = { note: file(false), spec: file(false) } as unknown as D;
  it("asks for no docs path", () => {
    expect(roadNeeds("complete", half)).toBeUndefined();
    expect(roadNeeds("complete", whole)).toBe("doc");
    expect(roadNeeds("dropped", whole)).toBe("reason");
  });
  it("says what the move does", () => {
    expect(roadWhat("complete", half)).toMatch(/^The spec is already complete\./);
    expect(roadWhat("complete", whole)).toMatch(/^Move the spec to spec\/archive\//);
  });
});
