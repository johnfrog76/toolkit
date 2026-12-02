import { readFileSync } from "fs";
import { join } from "path";
import {
  factRows,
  frontMatterTags,
  HEADER_KEYS,
  frontMatterValue,
  leftoverFrontMatter,
  tagsValue,
  unquoted,
} from "./frontMatter";
import { frontMatterOf } from "./prepareMarkdown";

describe("leftoverFrontMatter", () => {
  it("drops the keys the header draws, empty values and one pair of quotes", () => {
    const { frontMatter } = frontMatterOf(
      '---\ndescription: "Does a thing"\nagent: "agent"\ntools:\nid: abc\n---\n\nBody\n',
    );
    expect(leftoverFrontMatter(frontMatter, ["description"])).toEqual([
      ["agent", "agent"],
      ["id", "abc"],
    ]);
  });
  it("unquotes only a matched pair", () => {
    expect(unquoted('"a b"')).toBe("a b");
    expect(unquoted("'a'")).toBe("a");
    expect(unquoted('"a')).toBe('"a');
  });
});

describe("frontMatterOf", () => {
  it("lifts the block off and leaves the prose", () => {
    const r = frontMatterOf("---\nid: 1\n---\n\n# Title\n\nText\n");
    expect(r.frontMatter).toEqual([["id", "1"]]);
    expect(r.body).toBe("# Title\n\nText\n");
  });
  it("leaves a file that opens with a rule and prose whole", () => {
    const text = "---\nnot a key value\n---\n\nText\n";
    expect(frontMatterOf(text).body).toBe(text);
  });
});

describe("a list and an escaped quote read as a person writes them", () => {
  it("reads the real tools line of agentic/new-bug.prompt.md as a plain list", () => {
    const text = readFileSync(join(__dirname, "../../../agentic/new-bug.prompt.md"), "utf8");
    const { frontMatter } = frontMatterOf(text);
    const tools = leftoverFrontMatter(frontMatter, ["description"]).find(([k]) => k === "tools");
    expect(tools?.[1]).toBe("read_file, list_dir, run_in_terminal, grep_search");
  });
  it("reads a flow sequence of bare and quoted items, and a review's orgs", () => {
    expect(unquoted('[a, "b"]')).toBe("a, b");
    expect(unquoted("[test]")).toBe("test");
    expect(unquoted("[]")).toBe("");
    expect(unquoted('["a, b", c]')).toBe("a, b, c");
  });
  it("unescapes a quote inside a quoted value", () => {
    expect(unquoted('"He said \\"hi\\""')).toBe('He said "hi"');
    expect(unquoted("'it''s'")).toBe("it's");
  });
  it("finds a key without regard to case", () => {
    expect(frontMatterValue([["Description", '"Upper"']], "description")).toBe("Upper");
    expect(frontMatterValue([], "description")).toBe("");
  });
});

describe("frontMatterTags", () => {
  const tagsOf = (text: string) => frontMatterTags(frontMatterOf(text).frontMatter);
  it("reads a flow list, a block list and a comma-separated string", () => {
    expect(tagsOf("---\ntags: [board, review, ideas]\n---\n\nB\n")).toEqual([
      "board",
      "review",
      "ideas",
    ]);
    expect(tagsOf('---\ntags:\n  - board\n  - "two words"\nid: 1\n---\n\nB\n')).toEqual([
      "board",
      "two words",
    ]);
    expect(tagsOf("---\ntags: a, b ,, c\n---\n\nB\n")).toEqual(["a", "b", "c"]);
  });
  it("drops exact duplicates, keeps order, and is empty with no key or an empty one", () => {
    expect(tagsOf("---\ntags: [b, a, b, A]\n---\n\nB\n")).toEqual(["b", "a", "A"]);
    expect(tagsOf("---\nid: 1\n---\n\nB\n")).toEqual([]);
    expect(tagsOf("---\ntags: []\n---\n\nB\n")).toEqual([]);
    expect(tagsOf("---\ntags:\n---\n\nB\n")).toEqual([]);
  });
  it("leaves tags out of the table when the header draws them", () => {
    const { frontMatter } = frontMatterOf("---\ntags: [a]\nstatus: open\n---\n\nB\n");
    expect(leftoverFrontMatter(frontMatter, HEADER_KEYS)).toEqual([["status", "open"]]);
  });
});

describe("a quoted value reads the same in a block list as in a flow list", () => {
  const tagsOf = (text: string) => frontMatterTags(frontMatterOf(text).frontMatter);
  const shown = (text: string) => leftoverFrontMatter(frontMatterOf(text).frontMatter, []);
  it("unescapes single quotes, double quotes and a tab alike", () => {
    expect(shown("---\nk:\n  - 'it''s'\n---\n")[0][1]).toBe("it's");
    expect(shown("---\nk: ['it''s']\n---\n")[0][1]).toBe("it's");
    expect(shown('---\nk:\n  - "a \\"b\\""\n---\n')[0][1]).toBe('a "b"');
    expect(shown("---\nk:\n  - a\tb\n---\n")[0][1]).toBe("a\tb");
  });
  it("keeps a comma inside a quoted tag as one chip", () => {
    expect(tagsOf('---\ntags:\n  - "a, b"\n  - c\n---\n')).toEqual(["a, b", "c"]);
    expect(tagsOf('---\ntags: ["a, b", c]\n---\n')).toEqual(["a, b", "c"]);
    expect(tagsOf("---\ntags:\n  - 'it''s'\n---\n")).toEqual(["it's"]);
  });
  it("reads a block list in a CRLF file", () => {
    expect(tagsOf("---\r\ntags:\r\n  - a\r\n  - b\r\nid: 1\r\n---\r\n\r\nB\r\n")).toEqual([
      "a",
      "b",
    ]);
  });
  it("leaves tags in the leftovers unless the caller lists them as drawn", () => {
    const { frontMatter } = frontMatterOf("---\ntags: [a]\nid: 1\n---\n");
    expect(leftoverFrontMatter(frontMatter, []).map(([k]) => k)).toEqual(["tags", "id"]);
  });
});

describe("factRows: what a page's header used to draw, as the table's first rows", () => {
  it("keeps the page's order and drops a row with no value", () => {
    const link = <a href="https://x">2026-10-07</a>;
    expect(
      factRows([
        ["description", "Ship the card"],
        ["tags", tagsValue([])],
        ["whose", "ToolKit's"],
        ["add-on", ""],
        ["drives", undefined],
        ["design", null],
        ["on this machine", false],
        ["changed", link],
      ]),
    ).toEqual([
      ["description", "Ship the card"],
      ["whose", "ToolKit's"],
      ["changed", link],
    ]);
  });
  it("joins the tags as a list value is joined", () => {
    expect(tagsValue(["board", "review"])).toBe("board, review");
  });
});
