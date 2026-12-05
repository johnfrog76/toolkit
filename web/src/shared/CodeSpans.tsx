import type { ReactNode } from "react";
import { makeStyles, tokens } from "@fluentui/react-components";

// A sentence from the agent or the CLI marks a command the way a document does,
// in backticks: "Check you're signed in (`az login`), then refresh." A panel
// that draws the sentence as text shows the backticks; this draws each span as
// inline code instead, and leaves the sentence itself as it came, so the log
// and the terminal keep reading the same words. Not markdown: a backtick pair is
// the one thing read, and a stray backtick with no partner stays as it is.

const useStyles = makeStyles({
  // One line: a command broken at its own hyphen is copied wrong, so the
  // sentence wraps around the span rather than inside it.
  code: {
    fontFamily: tokens.fontFamilyMonospace,
    fontSize: "0.95em",
    whiteSpace: "nowrap",
  },
});

/** The pieces of `text`: plain runs and code spans, in order. */
export function splitCodeSpans(text: string): { code: boolean; text: string }[] {
  const parts: { code: boolean; text: string }[] = [];
  const re = /`([^`]+)`/g;
  let last = 0;
  for (let m = re.exec(text); m !== null; m = re.exec(text)) {
    if (m.index > last) parts.push({ code: false, text: text.slice(last, m.index) });
    parts.push({ code: true, text: m[1] });
    last = m.index + m[0].length;
  }
  if (last < text.length) parts.push({ code: false, text: text.slice(last) });
  return parts;
}

export interface CodeSpansProps {
  /** The sentence as it came, backticks and all. */
  text: string;
}

/** `text` with each backtick span drawn as inline code, the backticks gone. */
export function CodeSpans({ text }: CodeSpansProps): ReactNode {
  const styles = useStyles();
  return (
    <>
      {splitCodeSpans(text).map((p, i) =>
        p.code ? (
          <code key={i} className={styles.code}>
            {p.text}
          </code>
        ) : (
          p.text
        ),
      )}
    </>
  );
}
