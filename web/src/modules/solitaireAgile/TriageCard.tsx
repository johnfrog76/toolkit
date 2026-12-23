import { useEffect, useRef } from "react";
import type { DragEvent, ReactNode, Ref } from "react";
import { Link, Text, makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import { roleTokens } from "../../shell/themeRoles";
import { timeAgo } from "../../utility/dates";
import type { TriageIssue } from "./api.solitaireAgile";

// Triage's issue, drawn as an index card on a stack (the Theme vocabulary board's
// Triage): the paper face, its line and the edges behind it are theme roles, its
// shadow Fluent's own, so the card has the same weight in every theme. Behind it, up
// to two offset edges say how many cards still wait. The face: the number, the type
// as an outlined pill, how long ago it was opened and who has it, then the grip; the
// title; how the issue starts (the agent's plain-text excerpt, clamped to four lines,
// with no fixed height); the way out to GitHub. Under a dashed rule, whatever the page
// asks about it (`children`).
//
// The card can be picked up (`drag`): the whole card says so with a grab cursor and the
// grip, and lifted it tilts in place while the browser's ghost follows the pointer. A
// drag that starts on a control of the card -- a stamp, the release, the link -- is not
// a drag of the card. A card the page has just let go of fades out in place over the
// next one (`leaving`), drawn for the eye alone.

/** The card's corners and its edges'. */
const CARD_RADIUS = "10px";

const useStyles = makeStyles({
  // The stack: the card and the edges behind it, which reach 14px under it.
  stack: {
    position: "relative",
    width: "100%",
    marginBottom: "14px",
  },
  edge: {
    position: "absolute",
    backgroundColor: roleTokens.paperEdge,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: CARD_RADIUS,
  },
  edge1: { left: "8px", right: "8px", top: "7px", bottom: "-7px" },
  edge2: { left: "16px", right: "16px", top: "14px", bottom: "-14px" },
  card: {
    position: "relative",
    display: "block",
    boxSizing: "border-box",
    padding: "18px 20px",
    backgroundColor: roleTokens.paperFace,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: CARD_RADIUS,
    boxShadow: tokens.shadow16,
    color: tokens.colorNeutralForeground1,
    minWidth: 0,
    transitionProperty: "transform, box-shadow",
    transitionDuration: "180ms",
    transitionTimingFunction: "ease",
    "@media (prefers-reduced-motion: reduce)": { transitionDuration: "0.01ms" },
  },
  // The whole card can be picked up.
  grab: { cursor: "grab" },
  // Picked up: lifted and tilted; with reduced motion the shadow alone says so.
  lifted: {
    transform: "rotate(-2.5deg) translateY(-10px) scale(1.02)",
    boxShadow: tokens.shadow28,
    cursor: "grabbing",
    "@media (prefers-reduced-motion: reduce)": { transform: "none" },
  },
  // The card just let go of, over the next one, fading out where it was.
  leaving: {
    position: "absolute",
    top: 0,
    left: 0,
    right: 0,
    pointerEvents: "none",
    zIndex: 1,
    animationName: { from: { opacity: 1 }, to: { opacity: 0 } },
    animationDuration: "200ms",
    animationTimingFunction: "ease-out",
    animationFillMode: "forwards",
  },
  meta: {
    display: "flex",
    alignItems: "center",
    columnGap: "10px",
    minWidth: 0,
    fontSize: "13px",
    lineHeight: tokens.lineHeightBase300,
    color: tokens.colorNeutralForeground2,
  },
  number: { color: tokens.colorBrandForeground1, fontWeight: tokens.fontWeightSemibold },
  chip: {
    flexShrink: 0,
    padding: "0 8px",
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke1}`,
    borderRadius: tokens.borderRadiusCircular,
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground2,
  },
  opened: { whiteSpace: "nowrap" },
  who: {
    marginLeft: "auto",
    minWidth: 0,
    overflow: "hidden",
    whiteSpace: "nowrap",
    textOverflow: "ellipsis",
  },
  // The grip sits at the row's end, after the assignee when there is one.
  grip: {
    display: "block",
    flexShrink: 0,
    width: "16px",
    height: "16px",
    fill: tokens.colorNeutralForeground3,
  },
  gripAlone: { marginLeft: "auto" },
  title: {
    display: "block",
    margin: "10px 0 6px",
    fontSize: "19px",
    lineHeight: 1.3,
    fontWeight: tokens.fontWeightSemibold,
    color: tokens.colorNeutralForeground1,
    overflowWrap: "anywhere",
  },
  // Four lines at most, then the ellipsis; a short excerpt takes only its own lines.
  excerpt: {
    margin: 0,
    fontSize: "13px",
    lineHeight: 1.5,
    color: tokens.colorNeutralForeground2,
    display: "-webkit-box",
    WebkitLineClamp: 4,
    WebkitBoxOrient: "vertical",
    overflow: "hidden",
    overflowWrap: "anywhere",
  },
  open: {
    display: "inline-block",
    marginTop: "8px",
    fontSize: "13px",
    lineHeight: tokens.lineHeightBase300,
    color: tokens.colorBrandForeground1,
    textDecorationLine: "underline",
  },
  lower: {
    marginTop: "14px",
    paddingTop: "14px",
    borderTop: `${tokens.strokeWidthThin} dashed ${roleTokens.paperLine}`,
  },
});

/** The grip: six dots, the card's own glyph. */
export function Grip({ className }: { className?: string }) {
  return (
    <svg
      className={className}
      width="16"
      height="16"
      viewBox="0 0 16 16"
      aria-hidden="true"
      focusable="false"
      data-testid="triage-grip"
    >
      {[4, 8, 12].map((cy) =>
        [6, 10].map((cx) => <circle key={`${cx}-${cy}`} cx={cx} cy={cy} r={1.2} />),
      )}
    </svg>
  );
}

/** A copy of the card for its fade: drawn for the eye alone -- no ids, no focus, no names. */
export function copyForLeaving(card: HTMLElement): HTMLElement {
  const copy = card.cloneNode(true) as HTMLElement;
  for (const el of [copy, ...Array.from(copy.querySelectorAll("*"))]) {
    for (const attr of ["id", "data-testid", "tabindex", "draggable", "aria-label"])
      el.removeAttribute(attr);
  }
  copy.setAttribute("inert", "");
  return copy;
}

/** The copy, in place: the page hands TriageCard one as `leaving`. */
export function CardCopy({ node }: { node: HTMLElement }) {
  const host = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    const el = host.current;
    if (!el) return;
    el.replaceChildren(node);
    return () => el.replaceChildren();
  }, [node]);
  return <div ref={host} />;
}

/** How many edges show behind the card: one per card still waiting, at most two. */
export function stackEdges(waiting: number): number {
  return Math.max(0, Math.min(2, waiting));
}

/** The age line on the card: "opened 26 days ago", "" when the read did not say. */
export function openedLine(opened: string | undefined): string {
  const ago = timeAgo(opened);
  return ago ? `opened ${ago}` : "";
}

export interface TriageCardProps {
  issue: TriageIssue;
  /** The deep-water label's name, shown as a pill when the issue carries it. */
  deepWaterLabel?: string;
  /** Who has it, as the page says it ("me", "@<login>", a worker, "nobody"). */
  who: string;
  /** How many cards wait under this one. */
  waiting: number;
  /** The card's lower half: the questions the page asks of this issue. */
  children?: ReactNode;
  /** The card itself, which the page focuses when a new card comes up. */
  cardRef?: Ref<HTMLElement>;
  /** The card can be dragged: its drag type, and what the page does as it starts and ends. */
  drag?: {
    type: string;
    lifted: boolean;
    onStart: () => void;
    onEnd: () => void;
  };
  /** The card just let go of, fading out over this one: the page's copy of it. */
  leaving?: ReactNode;
}

/** Did a press start on one of the card's own controls, rather than on the card? */
function onControl(target: EventTarget | null, card: HTMLElement): boolean {
  if (!(target instanceof Element)) return false;
  const control = target.closest(
    'button, a, select, input, textarea, [role="button"], [role="combobox"], [role="option"]',
  );
  return !!control && control !== card && card.contains(control);
}

export function TriageCard({
  issue,
  deepWaterLabel,
  who,
  waiting,
  children,
  cardRef,
  drag,
  leaving,
}: TriageCardProps) {
  const styles = useStyles();
  const edges = stackEdges(waiting);
  const opened = openedLine(issue.opened);
  // Where the last press began: a drag from a control is the control's, not the card's.
  const fromControl = useRef(false);
  const onDragStart = (e: DragEvent<HTMLElement>) => {
    if (!drag) return;
    if (fromControl.current || e.target !== e.currentTarget) {
      e.preventDefault();
      return;
    }
    e.dataTransfer.setData(drag.type, String(issue.number));
    e.dataTransfer.effectAllowed = "move";
    drag.onStart();
  };
  return (
    <div className={styles.stack} data-testid="triage-stack" data-edges={edges}>
      {edges >= 2 && <div className={mergeClasses(styles.edge, styles.edge2)} aria-hidden="true" />}
      {edges >= 1 && <div className={mergeClasses(styles.edge, styles.edge1)} aria-hidden="true" />}
      {/* Focusable by script alone: a new card takes the focus, so its name is read
          and the page's keys answer at once. */}
      <article
        ref={cardRef}
        tabIndex={-1}
        className={mergeClasses(styles.card, drag && styles.grab, drag?.lifted && styles.lifted)}
        aria-label={`Issue #${issue.number}: ${issue.title}`}
        data-testid="triage-card"
        draggable={drag ? true : undefined}
        data-lifted={drag?.lifted ? "" : undefined}
        onPointerDown={(e) => {
          fromControl.current = onControl(e.target, e.currentTarget);
        }}
        onDragStart={drag ? onDragStart : undefined}
        onDragEnd={drag ? () => drag.onEnd() : undefined}
      >
        <div className={styles.meta}>
          <span className={styles.number}>#{issue.number}</span>
          {issue.type && (
            <span className={styles.chip} data-testid="triage-type">
              {issue.type}
            </span>
          )}
          {issue.deepWater && deepWaterLabel && (
            <span className={styles.chip} data-testid="triage-deep-water">
              {deepWaterLabel}
            </span>
          )}
          {opened && <span className={styles.opened}>{opened}</span>}
          {who && (
            <span className={styles.who} data-testid="triage-who">
              {who}
            </span>
          )}
          {drag && <Grip className={mergeClasses(styles.grip, !who && styles.gripAlone)} />}
        </div>
        <Text as="h2" className={styles.title}>
          {issue.title}
        </Text>
        <p className={styles.excerpt} data-testid="triage-excerpt">
          {issue.excerpt ?? ""}
        </p>
        {issue.url && (
          <Link
            className={styles.open}
            href={issue.url}
            target="_blank"
            rel="noopener noreferrer"
            draggable={false}
          >
            Open on GitHub
          </Link>
        )}
        {children && <div className={styles.lower}>{children}</div>}
      </article>
      {leaving && (
        <div className={styles.leaving} aria-hidden="true" data-testid="triage-leaving">
          {leaving}
        </div>
      )}
    </div>
  );
}
