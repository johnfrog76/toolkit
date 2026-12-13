import { useEffect, useRef } from "react";
import type { DragEvent, ReactNode, Ref } from "react";
import {
  Badge,
  Body1,
  Caption1,
  Link,
  Text,
  makeStyles,
  mergeClasses,
  tokens,
} from "@fluentui/react-components";
import { ReOrderDotsVerticalRegular } from "@fluentui/react-icons";
import { roleTokens } from "../../shell/themeRoles";
import { timeAgo } from "../../utility/dates";
import type { TriageIssue } from "./api.solitaireAgile";

// Triage's issue, drawn as an index card on a stack (design "Triage as a deck"):
// the paper face and its line are theme roles, and its shadow is Fluent's own,
// so the card has the same weight in every theme. Behind it, up to two offset edges say how many
// cards still wait. The face: the number in the paper's ink, the type as an
// outlined pill, how long ago it was opened and who has it; the title; how the
// issue starts (the agent's plain-text excerpt, clamped here); the way out to
// GitHub. Under a dashed rule, whatever the page asks about it (`children`).
//
// The card can be picked up (`drag`): it lifts and tilts in place while the
// browser's ghost follows the pointer, and a grip at the top right says so. A
// drag that starts on a control of the card -- a stamp, the release, the link --
// is not a drag of the card. A card the page has just let go of fades out in
// place over the next one (`leaving`), drawn for the eye alone.

const useStyles = makeStyles({
  // The stack: the card and the edges behind it share a grid cell.
  stack: {
    position: "relative",
    width: "100%",
    // The card is 540px; the deepest edge sits in the 16px beside it and the 14px
    // under it, inside the stack's own box.
    boxSizing: "border-box",
    maxWidth: "556px",
    paddingRight: "16px",
    paddingBottom: "14px",
  },
  edge: {
    position: "absolute",
    top: 0,
    bottom: "14px",
    left: 0,
    right: "16px",
    backgroundColor: roleTokens.paperEdge,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: tokens.borderRadiusXLarge,
  },
  edge1: { transform: "translate(8px, 7px)" },
  edge2: { transform: "translate(16px, 14px)" },
  card: {
    position: "relative",
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalS,
    padding: `${tokens.spacingVerticalL} ${tokens.spacingHorizontalXL}`,
    backgroundColor: roleTokens.paperFace,
    border: `${tokens.strokeWidthThin} solid ${roleTokens.paperLine}`,
    borderRadius: tokens.borderRadiusXLarge,
    boxShadow: tokens.shadow4,
    minWidth: 0,
    transitionProperty: "transform, box-shadow",
    transitionDuration: "180ms",
    transitionTimingFunction: "ease-out",
    "@media (prefers-reduced-motion: reduce)": { transitionDuration: "0.01ms" },
  },
  // Picked up: lifted and tilted; with reduced motion the shadow alone says so.
  lifted: {
    transform: "translateY(-10px) rotate(-2.5deg) scale(1.02)",
    boxShadow: tokens.shadow28,
    cursor: "grabbing",
    "@media (prefers-reduced-motion: reduce)": { transform: "none" },
  },
  // The card just let go of, over the next one, fading out where it was.
  leaving: {
    position: "absolute",
    top: 0,
    left: 0,
    right: "16px",
    pointerEvents: "none",
    zIndex: 1,
    animationName: { from: { opacity: 1 }, to: { opacity: 0 } },
    animationDuration: "200ms",
    animationTimingFunction: "ease-out",
    animationFillMode: "forwards",
  },
  meta: {
    cursor: "grab",
    display: "flex",
    alignItems: "center",
    flexWrap: "wrap",
    columnGap: tokens.spacingHorizontalS,
    rowGap: tokens.spacingVerticalXXS,
    color: tokens.colorNeutralForeground3,
  },
  // The ink on paper: the theme's own link colour, which the paper roles are measured against.
  number: { color: tokens.colorBrandForeground1, fontWeight: tokens.fontWeightSemibold },
  who: { marginLeft: "auto" },
  // The grip sits at the row's end, after the assignee when there is one.
  grip: {
    fontSize: "16px",
    color: tokens.colorNeutralForeground3,
    flexShrink: 0,
  },
  gripAlone: { marginLeft: "auto" },
  // The title and the excerpt each keep a fixed box -- two lines and four -- so the
  // card is the same height for every issue and nothing under it moves between cards.
  title: {
    fontSize: tokens.fontSizeBase500,
    lineHeight: tokens.lineHeightBase500,
    fontWeight: tokens.fontWeightSemibold,
    overflowWrap: "anywhere",
    display: "-webkit-box",
    WebkitLineClamp: 2,
    WebkitBoxOrient: "vertical",
    overflow: "hidden",
    height: `calc(2 * ${tokens.lineHeightBase500})`,
  },
  excerpt: {
    color: tokens.colorNeutralForeground2,
    display: "-webkit-box",
    WebkitLineClamp: 4,
    WebkitBoxOrient: "vertical",
    overflow: "hidden",
    overflowWrap: "anywhere",
    height: `calc(4 * ${tokens.lineHeightBase300})`,
  },
  open: { alignSelf: "flex-start" },
  lower: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalM,
    marginTop: tokens.spacingVerticalXS,
    paddingTop: tokens.spacingVerticalM,
    borderTop: `${tokens.strokeWidthThin} dashed ${roleTokens.paperLine}`,
  },
});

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
      {edges >= 2 && <div className={`${styles.edge} ${styles.edge2}`} aria-hidden="true" />}
      {edges >= 1 && <div className={`${styles.edge} ${styles.edge1}`} aria-hidden="true" />}
      {/* Focusable by script alone: a new card takes the focus, so its name is read
          and the page's keys answer at once. */}
      <article
        ref={cardRef}
        tabIndex={-1}
        className={mergeClasses(styles.card, drag?.lifted && styles.lifted)}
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
          <Text className={styles.number}>#{issue.number}</Text>
          {issue.type && (
            <Badge appearance="outline" color="informative" shape="rounded" size="small">
              {issue.type}
            </Badge>
          )}
          {issue.deepWater && deepWaterLabel && (
            <Badge appearance="outline" color="important" shape="rounded" size="small">
              {deepWaterLabel}
            </Badge>
          )}
          {opened && <Caption1>{opened}</Caption1>}
          {who && (
            <Caption1 className={styles.who} data-testid="triage-who">
              {who}
            </Caption1>
          )}
          {drag && (
            <ReOrderDotsVerticalRegular
              className={mergeClasses(styles.grip, !who && styles.gripAlone)}
              aria-hidden="true"
              data-testid="triage-grip"
            />
          )}
        </div>
        <Text as="h2" className={styles.title} title={issue.title}>
          {issue.title}
        </Text>
        <Body1 className={styles.excerpt} data-testid="triage-excerpt">
          {issue.excerpt ?? ""}
        </Body1>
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
