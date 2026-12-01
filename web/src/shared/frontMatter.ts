import type { ReactNode } from "react";

/**
 * What a file's front matter says, read the way a person writes it. A page
 * lifts it off its text (frontMatterOf); the header draws the title alone, and
 * MarkdownViewer draws a table at the top of the body: first the facts the page
 * names itself (`leadRows`: the description, the tags, the kind, and the rest a
 * header used to carry), then the keys nobody named (`frontMatter`). With
 * nothing to draw, there is no table.
 */

/** One row of the table at the top of a markdown page's body: a key, then its value. */
export type FactRow = [string, ReactNode];

/** The rows a page names, in its order, each kept only where it has a value:
 *  not absent, not false, not an empty string, not an empty list. */
export function factRows(rows: [string, ReactNode][]): FactRow[] {
  return rows.filter(
    ([, value]) =>
      value != null &&
      value !== false &&
      value !== "" &&
      !(Array.isArray(value) && value.length === 0),
  );
}

/** A record's tags as one table value: the chips' words, joined as a list is. */
export function tagsValue(tags: string[]): string {
  return tags.join(", ");
}

/** One YAML scalar as a reader sees it: a pair of quotes taken off, `\"` (or `''`) inside it unescaped. */
export function scalar(value: string): string {
  const v = value.trim();
  const m = /^(["'])(.*)\1$/s.exec(v);
  if (!m) return v;
  return m[1] === '"' ? m[2].replace(/\\(["\\])/g, "$1") : m[2].replace(/''/g, "'");
}

/** The items of a flow sequence's inside, split on the commas outside quotes. */
function flowItems(inner: string): string[] {
  const items: string[] = [];
  let quote = "";
  let cur = "";
  for (let i = 0; i < inner.length; i++) {
    const c = inner[i];
    if (quote) {
      cur += c;
      if (c === "\\" && quote === '"') cur += inner[++i] ?? "";
      else if (c === quote) quote = "";
    } else if (c === '"' || c === "'") {
      quote = c;
      cur += c;
    } else if (c === ",") {
      items.push(cur);
      cur = "";
    } else cur += c;
  }
  items.push(cur);
  return items.map(scalar).filter((x) => x !== "");
}

/** A front matter value as a reader sees it: a scalar without its quotes, and a
 *  flow list `[a, "b"]` as the plain list `a, b`. */
export function unquoted(value: string): string {
  const v = value.trim();
  if (v.startsWith("[") && v.endsWith("]")) return flowItems(v.slice(1, -1)).join(", ");
  return scalar(v);
}

/** One key's value as a reader sees it, the key matched without regard to case; "" when absent. */
export function frontMatterValue(pairs: [string, string][], key: string): string {
  const hit = pairs.find(([k]) => k.toLowerCase() === key.toLowerCase());
  return hit ? unquoted(hit[1]) : "";
}

/** The front matter key whose list the header draws as a row of chips. */
export const TAGS_KEY = "tags";

/** The keys every markdown page draws itself -- the title in the header, the
 *  description and the tags as the table's first rows -- whatever else a page adds. */
export const HEADER_KEYS = ["title", "description", TAGS_KEY] as const;

/** The record's tags: a list (`[a, b]`, or a block list) or one comma-separated
 *  string, trimmed, empties dropped, order kept, exact duplicates dropped. */
export function frontMatterTags(pairs: [string, string][]): string[] {
  const hit = pairs.find(([k]) => k.toLowerCase() === TAGS_KEY);
  if (!hit) return [];
  const raw = hit[1].trim();
  // The parsed list, so a comma inside a quoted tag stays inside it.
  const inner = raw.startsWith("[") && raw.endsWith("]") ? raw.slice(1, -1) : raw;
  const seen = new Set<string>();
  const out: string[] = [];
  for (const item of flowItems(inner)) {
    const tag = item.trim();
    if (tag && !seen.has(tag)) {
      seen.add(tag);
      out.push(tag);
    }
  }
  return out;
}

/** The pairs a header does not draw: `drawn` are the keys it does. */
export function leftoverFrontMatter(
  pairs: [string, string][],
  drawn: readonly string[],
): [string, string][] {
  return pairs
    .map(([key, value]): [string, string] => [key, unquoted(value)])
    .filter(([key, value]) => !drawn.includes(key.toLowerCase()) && value !== "");
}
