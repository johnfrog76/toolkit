import { RITUALS } from "../../shell/consts";

// How the Standup's lines read where the web UI draws them in its proportional font.
// The read's text is the terminal's, with a spaced double hyphen where a sentence
// breaks; in the UI font that reads as a typo, and the rest of the web UI writes an
// em dash there. The monospace body and what Copy copies keep the text as it came.

/** The text's title line up to its date: `rituals.text.title` before `{date}`. */
const TITLE_LEAD = RITUALS.text.title.split("{date}")[0];

/** The page's own title, written as the other tabs write theirs ("Triage — <space>"):
 *  the text's title line is the terminal's, with its "--", and the page writes an
 *  em dash in its place. A line that does not start with the title is shown as given. */
export function pageTitle(line: string): string {
  if (!line.startsWith(TITLE_LEAD)) return line;
  return `${TITLE_LEAD.replace(/\s*--\s*$/, "")} — ${line.slice(TITLE_LEAD.length)}`;
}

/** A line of the read drawn in the UI font: each spaced double hyphen becomes a
 *  spaced em dash. Anything else, a bare `--` included, is left as it came. */
export function proseLine(line: string): string {
  return line.split(" -- ").join(" — ");
}
