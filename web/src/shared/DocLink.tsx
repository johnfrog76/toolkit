import type { MouseEvent, ReactNode } from "react";
import { makeStyles, mergeClasses } from "@fluentui/react-components";
import { Link } from "react-router";
import { resolveLink } from "./docLinks";
import type { DocLinkBase } from "./docLinks";

// One link in a document, drawn by the kind `resolveLink` gives it: a
// room is an in-app Link (the anchor rides along in its address), an anchor
// scrolls this page, and everything else leaves in a new tab -- with the
// title that says why, when it is a repo file this room does not read. Its own
// file so the three kinds can be rendered in a test without react-markdown.
//
// A document's link sits in running text, so every kind is underlined at rest
// (WCAG 1.4.1: colour alone cannot tell it from the words around it). The
// caller's class comes after, for its colour.

const useStyles = makeStyles({
  text: { textDecorationLine: "underline" },
});

interface Props {
  href?: string;
  base?: DocLinkBase;
  /** Scroll to a heading of this page; the viewer passes its own. */
  onAnchor?: (id: string) => void;
  className?: string;
  children?: ReactNode;
}

export function DocLink({ href, base, onAnchor, className, children }: Props) {
  const styles = useStyles();
  const r = resolveLink(href, base);
  const cls = mergeClasses(styles.text, className);
  if (r.kind === "room") {
    return (
      <Link to={r.to} className={cls}>
        {children}
      </Link>
    );
  }
  if (r.kind === "anchor") {
    const onClick = (e: MouseEvent<HTMLAnchorElement>) => {
      e.preventDefault();
      onAnchor?.(r.id);
    };
    return (
      <a href={`#${r.id}`} className={cls} onClick={onClick}>
        {children}
      </a>
    );
  }
  return (
    <a href={r.href} className={cls} target="_blank" rel="noopener noreferrer" title={r.title}>
      {children}
    </a>
  );
}
