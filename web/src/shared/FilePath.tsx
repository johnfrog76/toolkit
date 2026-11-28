import { useEffect, useRef, useState } from "react";
import { Button, Tooltip, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { CheckmarkRegular, CopyRegular } from "@fluentui/react-icons";
import { FILE_LINE } from "../shell/fileLine";
import { copyText } from "./copyText";

/**
 * The compact File line: a short fixed label and the copy icon, the address in
 * the tooltip (hover and keyboard focus), and a click that copies it.
 *
 * On every page that shows one record -- a card, a training, a talk, a goal, a
 * 1:1 session, an issue. The file is the record, and the thing a person hands to
 * an assistant in a chat window is its address. The line is the same width
 * however long the address is, because the address is not drawn: it is the
 * tooltip and the description, the exact value the click copies.
 *
 * "Copy the file path" for a local file, "Copy the file link" for a URL (a
 * record that is not a hub file: an issue, a document read from the tracker).
 * The path is the AGENT's machine's, normally this one; an older agent sends
 * none and the line is simply absent.
 *
 * The "Copied!" moment takes no width of its own: it replaces the label IN the
 * button, both words laid in one grid cell so the button is as wide as the
 * longer of them, and the check replaces the copy icon. Nothing beside the line
 * moves -- it sits inline in a header's meta row on some pages (DetailHeader's
 * `metaLead`). A screen reader hears the copy from a live region that is always
 * there and takes no space.
 */
const useStyles = makeStyles({
  root: {
    position: "relative",
    display: "inline-flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalXS,
    flexShrink: 0,
    whiteSpace: "nowrap",
    // Whole at any width: the label and the icon are never clipped.
    minWidth: "max-content",
  },
  button: {
    minWidth: "auto",
    flexShrink: 0,
    whiteSpace: "nowrap",
    color: tokens.colorNeutralForeground3,
  },
  copied: { color: tokens.colorPaletteGreenForeground1 },
  // The label and "Copied!" share one cell; the one not showing keeps its width.
  stack: { display: "inline-grid" },
  // Each word hugs the icon after it, so "Copied!" sits beside the check, not
  // across the button from it.
  word: { gridArea: "1 / 1", justifySelf: "end" },
  hidden: { visibility: "hidden" },
  said: {
    position: "absolute",
    width: "1px",
    height: "1px",
    margin: "-1px",
    padding: 0,
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
    border: 0,
  },
});

const isLink = (address: string) => /^https?:\/\//i.test(address);

export function FilePath({ path }: { path?: string }) {
  const styles = useStyles();
  const [copied, setCopied] = useState(false);
  const timer = useRef<number | undefined>(undefined);
  useEffect(() => () => window.clearTimeout(timer.current), []);
  if (!path) return null;
  const link = isLink(path);
  const label = link ? FILE_LINE.copyLink : FILE_LINE.copyPath;
  const copy = async () => {
    await copyText(path);
    setCopied(true);
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => setCopied(false), 2000);
  };
  return (
    <span className={styles.root} data-testid="file-path">
      <Tooltip content={path} relationship="description" positioning="below-start">
        <Button
          size="small"
          appearance="subtle"
          className={copied ? styles.copied : styles.button}
          icon={copied ? <CheckmarkRegular /> : <CopyRegular />}
          iconPosition="after"
          onClick={copy}
        >
          <span className={styles.stack}>
            <span className={mergeClasses(styles.word, copied && styles.hidden)}>{label}</span>
            <span className={mergeClasses(styles.word, !copied && styles.hidden)}>
              {FILE_LINE.copied}
            </span>
          </span>
        </Button>
      </Tooltip>
      <span className={styles.said} role="status" aria-live="polite">
        {copied ? (link ? FILE_LINE.copiedLinkSaid : FILE_LINE.copiedPathSaid) : ""}
      </span>
    </span>
  );
}
