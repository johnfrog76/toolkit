/**
 * No new hex colour in a component (#701). A page names a surface role (shell/themeRoles.ts,
 * `roleTokens`) or a Fluent token, never a colour, so a theme can change its colour and every page
 * follows. This reads every `.ts` and `.tsx` under src/ but the tests and the two theme modules
 * where colours legitimately live, parses it with the TypeScript compiler, and fails on a hex
 * colour (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`) in any string, template or JSX text, naming
 * the file and the line. Comments are not read, so an issue number in a comment is never a colour.
 *
 * The colours there are today are listed once, below, by file and count -- a count, not a line,
 * so an edit above a colour does not move its entry. What the test holds, exactly:
 *   - a file off the list holds no hex colour, and a file on it no more than its count;
 *   - a file that holds fewer than its count fails until the count is lowered, so every count is
 *     what its file holds, and a file down to none leaves the list (no count is 0);
 *   - the list's files are exactly LISTED_FILES, so adding a file means adding it twice;
 *   - the counts add up to exactly FIRST_TOTAL, so lowering a count lowers FIRST_TOTAL in the
 *     same diff. FIRST_TOTAL is where it started, 872, and only ever goes down: a change that
 *     raises it, or adds to LISTED_FILES, is a new hex colour and is refused in review.
 */
import fs from "node:fs";
import path from "node:path";
import ts from "typescript";

const SRC = path.resolve(__dirname, "..");

/** Where a colour is the point: the themes as data, and the module that makes them Fluent themes. */
const PALETTE_FILES = ["shell/theme.ts", "shell/themeList.ts"];

const HEX = /#(?:[0-9a-f]{8}|[0-9a-f]{6}|[0-9a-f]{3,4})(?![0-9a-z_])/gi;

/** The hex colours each file held when the check came in, by count. Lower a count as a colour
 *  leaves; never raise one, never add a file. */
const ALLOWED: Record<string, number> = {
  "hooks/chartPalette.ts": 46,
  "landing/Butler.tsx": 4,
  "landing/Window.tsx": 3,
  "modules/deck/decks/cat-dev.tsx": 20,
  "modules/deck/decks/connected-deck-trailer.tsx": 11,
  "modules/deck/decks/the-prompt-poet-works-the-board.tsx": 154,
  "modules/deck/decks/the-toolkit.tsx": 161,
  "modules/deck/decks/toolkit-figures.tsx": 81,
  "modules/deck/engine/ComponentFrame.tsx": 1,
  "modules/deck/engine/CopyLinkButton.tsx": 1,
  "modules/deck/engine/DeckPlayer.tsx": 1,
  "modules/deck/engine/PresenterNoteKit.tsx": 4,
  "modules/deck/engine/PresenterNotes.tsx": 5,
  "modules/deck/engine/SlidePlaceholder.tsx": 6,
  "modules/deck/engine/SlideRenderer.tsx": 4,
  "modules/deck/engine/deckChromeShared.ts": 2,
  "modules/solitaireAgile/OrgParts.tsx": 9,
  "modules/solitaireAgile/Trophy.tsx": 2,
  "modules/solitaireAgile/orgChart.ts": 10,
  "modules/solitaireAgile/stage/EmptyDesk.tsx": 40,
  "modules/solitaireAgile/stage/RefinedDesk.tsx": 41,
  "modules/solitaireAgile/stage/cast.tsx": 83,
  "modules/solitaireAgile/stage/refined.tsx": 2,
  "modules/solitaireAgile/stage/standupDeck.tsx": 1,
  "shared/accent.ts": 1,
  "shared/refinedFaces.tsx": 179,
};

/** The list's total when it came in. It may only go down. */
const FIRST_TOTAL = 872;

/** The files the list may name: the list's own keys, stated a second time, so a file cannot join
 *  it in one edit. It only loses files. */
const LISTED_FILES = [
  "hooks/chartPalette.ts",
  "landing/Butler.tsx",
  "landing/Window.tsx",
  "modules/deck/decks/cat-dev.tsx",
  "modules/deck/decks/connected-deck-trailer.tsx",
  "modules/deck/decks/the-prompt-poet-works-the-board.tsx",
  "modules/deck/decks/the-toolkit.tsx",
  "modules/deck/decks/toolkit-figures.tsx",
  "modules/deck/engine/ComponentFrame.tsx",
  "modules/deck/engine/CopyLinkButton.tsx",
  "modules/deck/engine/DeckPlayer.tsx",
  "modules/deck/engine/PresenterNoteKit.tsx",
  "modules/deck/engine/PresenterNotes.tsx",
  "modules/deck/engine/SlidePlaceholder.tsx",
  "modules/deck/engine/SlideRenderer.tsx",
  "modules/deck/engine/deckChromeShared.ts",
  "modules/solitaireAgile/OrgParts.tsx",
  "modules/solitaireAgile/Trophy.tsx",
  "modules/solitaireAgile/orgChart.ts",
  "modules/solitaireAgile/stage/EmptyDesk.tsx",
  "modules/solitaireAgile/stage/RefinedDesk.tsx",
  "modules/solitaireAgile/stage/cast.tsx",
  "modules/solitaireAgile/stage/refined.tsx",
  "modules/solitaireAgile/stage/standupDeck.tsx",
  "shared/accent.ts",
  "shared/refinedFaces.tsx",
];

function sourceFiles(dir: string): string[] {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) return sourceFiles(full);
    return /\.tsx?$/.test(e.name) && !/\.test\.tsx?$/.test(e.name) && !/\.d\.ts$/.test(e.name)
      ? [full]
      : [];
  });
}

/** Every hex colour in a file's strings, templates and JSX text, as `line: text`. */
export function hexColours(fileName: string, text: string): { line: number; hex: string }[] {
  const sf = ts.createSourceFile(
    fileName,
    text,
    ts.ScriptTarget.Latest,
    true,
    fileName.endsWith(".tsx") ? ts.ScriptKind.TSX : ts.ScriptKind.TS,
  );
  const out: { line: number; hex: string }[] = [];
  const visit = (node: ts.Node) => {
    if (
      ts.isStringLiteral(node) ||
      ts.isNoSubstitutionTemplateLiteral(node) ||
      ts.isTemplateHead(node) ||
      ts.isTemplateMiddle(node) ||
      ts.isTemplateTail(node) ||
      ts.isJsxText(node)
    ) {
      const raw = node.getText(sf);
      const start = node.getStart(sf);
      for (const m of raw.matchAll(HEX)) {
        const { line } = sf.getLineAndCharacterOfPosition(start + (m.index ?? 0));
        out.push({ line: line + 1, hex: m[0] });
      }
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return out;
}

/** file (relative to src/, forward slashes) -> its hex colours. */
function scan(): Map<string, { line: number; hex: string }[]> {
  const found = new Map<string, { line: number; hex: string }[]>();
  for (const file of sourceFiles(SRC)) {
    const rel = path.relative(SRC, file).split(path.sep).join("/");
    if (PALETTE_FILES.includes(rel)) continue;
    const hits = hexColours(rel, fs.readFileSync(file, "utf8"));
    if (hits.length) found.set(rel, hits);
  }
  return found;
}

describe("no hex colour in a component", () => {
  const found = scan();

  it("finds a colour where one is written, and not in a comment", () => {
    const src = [
      "// #701 and #fff in a comment",
      'const a = "#0f766e";',
      "const b = `1px solid #ABC`;",
      "const c = <svg fill='#00000080'>#123</svg>;",
      'const d = "see #146";',
    ].join("\n");
    expect(hexColours("x.tsx", src)).toEqual([
      { line: 2, hex: "#0f766e" },
      { line: 3, hex: "#ABC" },
      { line: 4, hex: "#00000080" },
      { line: 4, hex: "#123" },
      { line: 5, hex: "#146" },
    ]);
  });

  it("a file off the list holds no hex colour, and a file on it no more than its count", () => {
    const over: string[] = [];
    for (const [file, hits] of found) {
      const allowed = ALLOWED[file] ?? 0;
      if (hits.length > allowed)
        over.push(
          `${file}: ${hits.length} hex colours, ${allowed} allowed -- ` +
            hits.map((h) => `${file}:${h.line} ${h.hex}`).join(", "),
        );
    }
    expect(over).toEqual([]);
  });

  it("the list only shrinks: a count above what the file holds is lowered", () => {
    const stale = Object.entries(ALLOWED)
      .filter(([file, n]) => (found.get(file)?.length ?? 0) < n)
      .map(([file, n]) => `${file}: listed ${n}, holds ${found.get(file)?.length ?? 0}`);
    expect(stale).toEqual([]);
    const zero = Object.entries(ALLOWED)
      .filter(([, n]) => n <= 0)
      .map(([file]) => file);
    expect(zero).toEqual([]);
  });

  it("the list is frozen: its files are LISTED_FILES and its counts add up to FIRST_TOTAL", () => {
    expect(Object.keys(ALLOWED).sort()).toEqual([...LISTED_FILES].sort());
    const total = Object.values(ALLOWED).reduce((a, b) => a + b, 0);
    expect({ total }).toEqual({ total: FIRST_TOTAL });
  });
});
