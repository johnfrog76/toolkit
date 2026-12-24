import { useEffect, useState } from "react";
import { useParams } from "react-router";
import ReactMarkdown from "react-markdown";
import { markdownPlugins } from "../../shared/markdownPlugins";
import {
  Card,
  Body1,
  Body2,
  Caption1,
  Badge,
  Button,
  Spinner,
  Tooltip,
  Textarea,
  Dropdown,
  Option,
  Field,
  useId,
  makeStyles,
  tokens,
} from "@fluentui/react-components";
import { HairlineDivider } from "../../shared/HairlineDivider";
import { OpenCountBadge } from "../../shared/CountChip";
import { timeAgo, formatDate } from "../../utility/dates";
import { DetailHeader } from "../../shared/DetailHeader";
import { EmptyState } from "../../shared/EmptyState";
import {
  CheckmarkCircleRegular,
  CircleRegular,
  BotRegular,
  PersonRegular,
  CheckmarkRegular,
  SparkleRegular,
  SendRegular,
  ChevronDownRegular,
  ChevronRightRegular,
  CommentRegular,
} from "@fluentui/react-icons";
import { usePersistedFlag } from "../../shared/usePersistedState";

import {
  useGetPrCommentDetailQuery,
  useRunCommandMutation,
  useSuggestReplyMutation,
} from "./api.ado";
import type { PRCommentItem } from "./api.ado";
import { useGetEnvQuery } from "../../shell/api";
import { logWebError } from "./logError";
import { REPLY_STATUSES_BY_TRACKER, TOKENS } from "../../shell/consts";

// ── Styles ────────────────────────────────────────────────────────────────────

const useStyles = makeStyles({
  page: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalL,
  },
  commentCard: {
    padding: `${tokens.spacingVerticalM} ${tokens.spacingHorizontalM}`,
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalM,
    position: "relative" as const,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
  },
  commentHeader: {
    display: "flex",
    alignItems: "flex-start",
    justifyContent: "space-between",
    gap: tokens.spacingHorizontalM,
    flexWrap: "wrap" as const,
  },
  commentHeaderLeft: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap" as const,
  },
  statusIndicator: {
    position: "absolute" as const,
    top: tokens.spacingVerticalS,
    right: tokens.spacingHorizontalM,
    display: "flex",
    alignItems: "center",
    gap: "4px",
  },
  metaRow: {
    display: "flex",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap" as const,
    alignItems: "center",
  },
  mdContent: {
    backgroundColor: tokens.colorNeutralBackground2,
    borderRadius: tokens.borderRadiusMedium,
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    fontSize: tokens.fontSizeBase300,
    lineHeight: tokens.lineHeightBase300,
    overflowX: "auto" as const,
    "& pre": { margin: 0, overflowX: "auto" },
    "& code": {
      fontFamily: tokens.fontFamilyMonospace,
      fontSize: tokens.fontSizeBase200,
    },
  },
  codeBlock: {
    backgroundColor: tokens.colorNeutralBackground3,
    borderRadius: tokens.borderRadiusMedium,
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    fontFamily: tokens.fontFamilyMonospace,
    fontSize: tokens.fontSizeBase200,
    lineHeight: "1.5",
    overflowX: "auto" as const,
    whiteSpace: "pre" as const,
  },
  decisionBox: {
    backgroundColor: tokens.colorNeutralBackground2,
    border: `1px solid ${tokens.colorNeutralStroke2}`,
    borderRadius: tokens.borderRadiusMedium,
    padding: `${tokens.spacingVerticalS} ${tokens.spacingHorizontalM}`,
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalXS,
  },
  actionRow: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
    flexWrap: "wrap" as const,
  },
  guideCard: {
    padding: `${tokens.spacingVerticalXS} ${tokens.spacingHorizontalS}`,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
  },
  // The one-line title is an h2 under the page's h1 holding the disclosure
  // button, drawn at body size.
  guideHeading: {
    margin: 0,
    fontSize: tokens.fontSizeBase300,
    lineHeight: tokens.lineHeightBase300,
    fontWeight: tokens.fontWeightRegular,
  },
  guideToggle: {
    width: "100%",
    justifyContent: "space-between",
    fontWeight: tokens.fontWeightRegular,
    paddingLeft: tokens.spacingHorizontalS,
    paddingRight: tokens.spacingHorizontalS,
  },
  guideCount: {
    color: tokens.colorNeutralForeground3,
  },
  // A comment's heading says where it is: semibold at body size, below the
  // page title's size.
  commentHeading: {
    fontSize: tokens.fontSizeBase300,
    lineHeight: tokens.lineHeightBase300,
    fontWeight: tokens.fontWeightSemibold,
    wordBreak: "break-word" as const,
  },
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    padding: 0,
    margin: "-1px",
    overflow: "hidden",
    clip: "rect(0, 0, 0, 0)",
    whiteSpace: "nowrap" as const,
    border: 0,
  },
  // The guide's Quick start heading is an h2 under the page's h1 (the card's
  // title, axe's heading-order), drawn at the size it had as h3.
  guideContent: {
    padding: `0 ${tokens.spacingHorizontalS} ${tokens.spacingVerticalS}`,
    "& h2": {
      fontSize: tokens.fontSizeBase400,
      lineHeight: tokens.lineHeightBase400,
      marginTop: tokens.spacingVerticalM,
      marginBottom: tokens.spacingVerticalXS,
    },
    "& ol, & ul": {
      paddingLeft: tokens.spacingHorizontalL,
      margin: `${tokens.spacingVerticalXS} 0`,
    },
    "& li": { marginBottom: tokens.spacingVerticalXS },
    "& code": {
      fontFamily: tokens.fontFamilyMonospace,
      fontSize: tokens.fontSizeBase200,
      backgroundColor: tokens.colorNeutralBackground3,
      padding: "1px 4px",
      borderRadius: tokens.borderRadiusSmall,
    },
    "& p": { margin: `${tokens.spacingVerticalXS} 0` },
  },
  errorText: {
    color: tokens.colorPaletteRedForeground1,
    fontSize: tokens.fontSizeBase200,
  },
  successText: {
    color: tokens.colorPaletteGreenForeground1,
    fontSize: tokens.fontSizeBase200,
    display: "flex",
    alignItems: "center",
    gap: "4px",
  },
});

// ── Helpers ───────────────────────────────────────────────────────────────────

function decisionColor(d: string): "success" | "danger" | "warning" | "informative" {
  if (d === "take") return "success";
  if (d === "reject") return "danger";
  if (d === "modify") return "warning";
  return "informative";
}

export type ReplyStatus = "fixed" | "active" | "pending" | "byDesign" | "wontFix" | "closed";

// ReplyPR's -Status values, in the verb's own spelling, per tracker: the lists
// are the contract's (consts.json replyStatuses), Azure DevOps keeping all six
// and GitHub the three a review thread can be.
export const REPLY_STATUSES = REPLY_STATUSES_BY_TRACKER.ado as ReplyStatus[];

export function replyStatusesFor(tracker?: string): ReplyStatus[] {
  return (
    tracker === "github" ? REPLY_STATUSES_BY_TRACKER.github : REPLY_STATUSES_BY_TRACKER.ado
  ) as ReplyStatus[];
}

// The box's first option and its starting value: the reply goes without a
// -Status, as ReplyPR does when none is given, so the thread's status stays as
// it was. A status is sent only once someone picks one.
export const NO_STATUS_CHANGE = "noChange";
export const NO_STATUS_CHANGE_LABEL = "no change";
export type StatusChoice = ReplyStatus | typeof NO_STATUS_CHANGE;

// What a model's recommendation means for the thread's status: taking the
// comment fixes it. On Azure DevOps rejecting it is "won't fix" and modifying
// it is still pending; GitHub keeps neither, so both leave the thread open.
// Any other answer suggests nothing: no change.
export function statusFor(recommendation: string, tracker?: string): StatusChoice {
  if (recommendation === "take") return "fixed";
  if (tracker === "github") {
    if (recommendation === "reject" || recommendation === "modify") return "active";
    return NO_STATUS_CHANGE;
  }
  if (recommendation === "reject") return "wontFix";
  if (recommendation === "modify") return "pending";
  return NO_STATUS_CHANGE;
}

// What a decision says, read from its leading word: a card's decision carries
// notes after it (`take -- rename and simplify`, `**take** (deferred)`), and
// the verb may be inflected. Anything else is not read as a verdict.
export function decisionWord(decision: string): "take" | "reject" | "modify" | null {
  const word = (/^[\s*_]*([A-Za-z]+)/.exec(decision)?.[1] ?? "").toLowerCase();
  if (["take", "taking", "taken"].includes(word)) return "take";
  if (["reject", "rejected", "rejecting"].includes(word)) return "reject";
  if (["modify", "modified", "modifying"].includes(word)) return "modify";
  return null;
}

// The status Resolve posts with a drafted reply, by the thread's decision's
// leading word. It always resolves the thread: reject is won't fix on Azure
// DevOps and closed on GitHub, which has no word for won't fix; take, modify and
// any decision not recognised are fixed.
export function resolveStatusFor(decision: string, tracker?: string): StatusChoice {
  if (decisionWord(decision) === "reject") return tracker === "github" ? "closed" : "wontFix";
  return "fixed";
}

// ReplyPR's -Status pair for a choice; "no change" sends none.
function statusParams(status: StatusChoice): string[] {
  return status === NO_STATUS_CHANGE ? [] : ["-Status", status];
}

// Said in a draft whose status leaves the thread open on GitHub.
const LEFT_OPEN_NOTE = "Leaving this thread open.";

interface ReplyDraft {
  reply: string;
  status: StatusChoice;
  // The status the model's recommendation maps to: offered in the box, never applied.
  suggested?: StatusChoice;
  hint?: string;
}

// The statuses that close a thread; active and pending leave it open.
const CLOSING_STATUSES: StatusChoice[] = ["fixed", "wontFix", "closed", "byDesign"];

// The how-to's steps, one string each: the box's one-line summary counts them,
// so the count never drifts from the list.
export function workflowSteps(prefix?: string): string[] {
  const reply = `${prefix ?? ""}ReplyPR`;
  return [
    `**Answer a thread here** — type a reply, or let **Suggest a reply** draft one, leave the status on "no change" or pick one, and **Post reply**: it goes to the tracker and into the card's \`${TOKENS.prReviewHeading}\` section in one step`,
    "**Or triage in the file** — open the card in VS Code and ask Copilot Chat to triage using the ado-comments workflow; it reads the code, recommends decisions and drafts replies into the card",
    "**Review each comment** — confirm or edit the decision (`take` / `reject` / `modify`) and reply text",
    "**Make code changes** for `take` and `modify` decisions",
    "**Commit and push** — the commit hash gets added to the prompt file",
    `**Post a reply you triaged in the file** — click **Resolve** on the thread: it posts the drafted reply with the status its decision calls for. From the terminal, \`${reply} <pr> <thread> [-Reply "..."] [-Status <status>]\` posts the reply already in the card when \`-Reply\` is left off`,
  ];
}

export const GUIDE_TITLE = "How to triage PR comments";

// The box's body under its one-line title: the numbered steps, then the quick start.
function workflowGuide(steps: string[]): string {
  return `${steps.map((step, i) => `${i + 1}. ${step}`).join("\n")}

## Quick start

Paste this into Copilot Chat with the prompt file open:

\`\`\`
Please triage the PR review comments in this file using the ado-comments workflow
\`\`\`
`;
}

// Where a comment is, for its heading: the file's base name and line, or
// "General comment" for one on no file. The card writes the line as Line: `<path>` L<n>,
// with "(no file)" as the path for a thread on no file (Azure DevOps and GitHub
// alike) and "L-" when there is no line, which the agent reads as no line.
// `path` is the full path for the tooltip, null for a general comment.
export const GENERAL_COMMENT = "General comment";

export function commentLocation(
  filePath: string,
  line: number | null | undefined,
): { label: string; path: string | null } {
  const path = (filePath ?? "").trim();
  if (!path || /^\(.*\)$/.test(path)) return { label: GENERAL_COMMENT, path: null };
  const base = path.split(/[\\/]/).filter(Boolean).pop() ?? path;
  return { label: line != null ? `${base} · line ${line}` : base, path };
}

// The how-to opens by itself only on a person's first visit to the page in
// this browser; after that it starts closed, one line, and opens in place.
export const PR_COMMENTS_GUIDE_SEEN_KEY = "ado.prComments.guideSeen";

function TriageGuide({ prefix }: { prefix?: string }) {
  const styles = useStyles();
  const seen = usePersistedFlag(PR_COMMENTS_GUIDE_SEEN_KEY);
  const [open, setOpen] = useState(() => !seen.value);
  const { value: seenValue, setValue: setSeen } = seen;
  useEffect(() => {
    if (!seenValue) setSeen(true);
  }, [seenValue, setSeen]);
  const steps = workflowSteps(prefix);
  const bodyId = useId("triage-guide");

  return (
    <Card className={styles.guideCard} appearance="outline">
      <h2 className={styles.guideHeading}>
        <Button
          appearance="transparent"
          className={styles.guideToggle}
          aria-expanded={open}
          aria-controls={bodyId}
          icon={open ? <ChevronDownRegular /> : <ChevronRightRegular />}
          iconPosition="after"
          onClick={() => setOpen((cur) => !cur)}
        >
          <span>
            <strong>{GUIDE_TITLE}</strong>
            <span className={styles.guideCount}> · {steps.length} steps</span>
          </span>
        </Button>
      </h2>
      {open && (
        <div id={bodyId} className={styles.guideContent}>
          <ReactMarkdown {...markdownPlugins}>{workflowGuide(steps)}</ReactMarkdown>
        </div>
      )}
    </Card>
  );
}

// ── Component ─────────────────────────────────────────────────────────────────

export function PRCommentsDetail({
  filename: filenameProp,
  hideGuide,
}: { filename?: string; hideGuide?: boolean } = {}) {
  const params = useParams<{ filename: string }>();
  const filename = filenameProp ?? params.filename;
  const styles = useStyles();

  const {
    data: detail,
    isLoading: loading,
    isError,
    error: queryError,
    isFetching,
    refetch,
  } = useGetPrCommentDetailQuery(filename ?? "", { skip: !filename });

  const [runCommand] = useRunCommandMutation();
  const [suggestReply] = useSuggestReplyMutation();
  const { data: env } = useGetEnvQuery();
  // The model is offered only when the agent says it has a key; without one
  // the box still works, and says what would switch the button on.
  const modelReady = Boolean(env?.anthropicConfigured);
  // The state below is per block, keyed by the comment number: one thread can
  // be drawn in more than one round, and an action on one round is its own.
  const [resolvingBlocks, setResolvingBlocks] = useState<Set<number>>(new Set());
  // Replies posted without closing the thread: said so, and the thread stays open.
  const [postedBlocks, setPostedBlocks] = useState<Set<number>>(new Set());
  // Just-resolved comments, by block (the comment number): one thread can be
  // drawn in more than a round, and a block waiting for its own reply stays so.
  const [resolvedComments, setResolvedComments] = useState<Set<number>>(new Set());
  const [resolveErrors, setResolveErrors] = useState<Record<number, string>>({});
  // The reply box: one draft per block, kept here until it is
  // posted. Nothing is written until Post reply runs ReplyPR through the
  // bridge, which posts to the tracker and fills the card's Reply: slot.
  const [drafts, setDrafts] = useState<Record<number, ReplyDraft>>({});
  const [suggestingBlocks, setSuggestingBlocks] = useState<Set<number>>(new Set());

  function draftFor(block: number): ReplyDraft {
    return drafts[block] ?? { reply: "", status: NO_STATUS_CHANGE };
  }

  function setDraft(block: number, patch: Partial<ReplyDraft>) {
    setDrafts((prev) => ({
      ...prev,
      [block]: { ...draftFor(block), ...prev[block], ...patch },
    }));
  }

  function setError(block: number, msg: string | null) {
    setResolveErrors((prev) => {
      const next = { ...prev };
      if (msg === null) delete next[block];
      else next[block] = msg;
      return next;
    });
  }

  function errorText(e: unknown, fallback: string): string {
    if (e && typeof e === "object" && "data" in e) {
      const data = (e as { data?: { detail?: string } }).data;
      if (data?.detail) return data.detail;
    }
    if (e && typeof e === "object" && "status" in e)
      return `API error ${(e as { status: number }).status}`;
    return e instanceof Error ? e.message : fallback;
  }

  async function suggestFor(comment: PRCommentItem) {
    if (!filename) return;
    const threadId = comment.thread_id;
    const block = comment.number;
    setSuggestingBlocks((prev) => new Set(prev).add(block));
    setError(block, null);
    try {
      const answer = await suggestReply({
        filename,
        body: {
          thread_id: threadId,
          comment_text: comment.comment_text,
          file_path: comment.file_path,
          line: comment.line,
          reviewer: comment.reviewer,
          code_suggestion: comment.code_suggestion,
        },
      }).unwrap();
      const leftOpen =
        env?.tracker === "github" &&
        (answer.recommendation === "reject" || answer.recommendation === "modify");
      const suggested = statusFor(answer.recommendation, env?.tracker);
      const statusPart =
        suggested === NO_STATUS_CHANGE
          ? ""
          : `, status ${suggested}. Pick it in the status box to apply it`;
      setDraft(block, {
        reply: leftOpen ? `${answer.draft_reply}\n\n${LEFT_OPEN_NOTE}` : answer.draft_reply,
        suggested,
        hint: `Suggested: ${answer.recommendation} (${answer.confidence} confidence)${statusPart}. Edit the reply before you post.`,
      });
    } catch (e: unknown) {
      const msg = errorText(e, "Suggest failed");
      logWebError(`web/pr-comments/suggest/${filename}/${threadId}`, msg);
      setError(block, msg);
    } finally {
      setSuggestingBlocks((prev) => {
        const next = new Set(prev);
        next.delete(block);
        return next;
      });
    }
  }

  async function postReply(comment: PRCommentItem) {
    if (!detail) return;
    const threadId = comment.thread_id;
    const block = comment.number;
    const draft = draftFor(block);
    if (!draft.reply.trim()) return;
    setResolvingBlocks((prev: Set<number>) => new Set(prev).add(block));
    setError(block, null);
    try {
      await runCommand({
        name: "ReplyPR",
        params: [
          String(detail.pr_id),
          String(threadId),
          "-Comment",
          String(comment.number),
          "-Reply",
          draft.reply.trim(),
          ...(draft.status === NO_STATUS_CHANGE ? [] : ["-Status", draft.status]),
        ],
      }).unwrap();
      if (CLOSING_STATUSES.includes(draft.status)) {
        setResolvedComments((prev: Set<number>) => new Set(prev).add(comment.number));
      } else {
        setPostedBlocks((prev: Set<number>) => new Set(prev).add(block));
      }
      refetch();
    } catch (e: unknown) {
      const msg = errorText(e, "Post failed");
      logWebError(`web/pr-comments/reply/${filename}/${threadId}`, msg);
      setError(block, msg);
    } finally {
      setResolvingBlocks((prev: Set<number>) => {
        const next = new Set(prev);
        next.delete(block);
        return next;
      });
    }
  }

  // A failed read loses nothing, so it is drawn in the unread tone, not as danger.
  // The agent's own reason is the detail when it gave one.
  const pageErrorReason =
    queryError && "data" in queryError
      ? (queryError as { data?: { detail?: unknown } }).data?.detail
      : undefined;
  const pageErrorDetail =
    typeof pageErrorReason === "string" && pageErrorReason
      ? pageErrorReason
      : "The agent did not answer. Nothing was read.";

  async function resolveComment(comment: PRCommentItem) {
    if (!detail) return;
    const threadId = comment.thread_id;
    const block = comment.number;

    setResolvingBlocks((prev: Set<number>) => new Set(prev).add(block));
    setResolveErrors((prev) => {
      const next = { ...prev };
      delete next[block];
      return next;
    });

    try {
      await runCommand({
        name: "ReplyPR",
        params: [
          String(detail.pr_id),
          String(threadId),
          "-Comment",
          String(comment.number),
          "-Reply",
          comment.reply,
          ...statusParams(resolveStatusFor(comment.decision, env?.tracker)),
        ],
      }).unwrap();
      setResolvedComments((prev: Set<number>) => new Set(prev).add(comment.number));
    } catch (e: unknown) {
      const msg = e instanceof Error ? e.message : "Resolve failed";
      logWebError(`web/pr-comments/resolve/${filename}/${threadId}`, msg);
      setResolveErrors((prev) => ({ ...prev, [block]: msg }));
    } finally {
      setResolvingBlocks((prev: Set<number>) => {
        const next = new Set(prev);
        next.delete(block);
        return next;
      });
    }
  }

  // ── Render ──────────────────────────────────────────────────────────────────

  if (loading) {
    return <Spinner size="tiny" label="Loading comments..." />;
  }

  if (isError) {
    return (
      <div>
        <DetailHeader />
        <EmptyState
          icon={<CommentRegular />}
          tone="unread"
          title="Could not load the review comments"
          detail={pageErrorDetail}
          action={<Button onClick={() => refetch()}>Try again</Button>}
        />
      </div>
    );
  }

  if (!detail) return null;

  const openCount = detail.comments.filter(
    (c) => c.is_open && !resolvedComments.has(c.number),
  ).length;

  return (
    <div className={styles.page}>
      {/* ── Header ── */}
      <DetailHeader
        title={detail.title || detail.file}
        // The round's badges first, then the shared File line, then the rest.
        metaLead={
          <>
            <OpenCountBadge count={openCount} />
            <Badge appearance="outline" color="informative" size="medium">
              {detail.total_count} total
            </Badge>
          </>
        }
        meta={
          <>
            <Caption1>PR {detail.pr_id}</Caption1>
            {detail.round_num > 1 && <Caption1>Round {detail.round_num}</Caption1>}
          </>
        }
        path={detail.file_path || undefined}
        refresh={{ onClick: () => refetch(), isFetching }}
      />

      <HairlineDivider />

      {/* ── Workflow guide ── */}
      {!hideGuide && <TriageGuide prefix={env?.cliPrefix} />}

      {/* ── Comment cards ── */}
      {detail.comments.map((comment) => {
        const hasDecision = comment.decision && comment.decision !== "take / reject / modify";
        const hasReply = comment.reply && comment.reply.trim().length > 0;
        const triaged = hasDecision && hasReply;
        const justResolved = resolvedComments.has(comment.number);
        const resolving = resolvingBlocks.has(comment.number);
        const suggesting = suggestingBlocks.has(comment.number);
        const resolved = !comment.is_open || justResolved;
        const isBot =
          comment.reviewer.toLowerCase().includes("bot") ||
          comment.reviewer.toLowerCase().includes("assistant") ||
          comment.reviewer.toLowerCase().includes("ai code review");
        const where = commentLocation(comment.file_path, comment.line);
        const triageWord = resolved ? "Resolved" : triaged ? "Triaged" : "Needs triage";
        const markColor = resolved
          ? tokens.colorPaletteGreenForeground1
          : tokens.colorNeutralForeground3;
        // The one status mark: the triage word, with the tracker's own thread
        // status in its tooltip.
        const mark = (
          <div
            className={styles.statusIndicator}
            style={{ color: markColor }}
            data-testid={`status-mark-${comment.thread_id}`}
            tabIndex={comment.status ? 0 : undefined}
          >
            {resolved ? <CheckmarkCircleRegular fontSize={18} /> : <CircleRegular fontSize={18} />}
            <Caption1 style={{ color: markColor }}>{triageWord}</Caption1>
          </div>
        );
        const heading = (
          <Body1
            className={styles.commentHeading}
            data-testid={`comment-heading-${comment.thread_id}`}
            tabIndex={where.path ? 0 : undefined}
          >
            {where.label}
          </Body1>
        );

        return (
          <Card key={comment.number} className={styles.commentCard} appearance="outline">
            {comment.status ? (
              <Tooltip
                content={`Thread status on the tracker: ${comment.status}`}
                relationship="description"
              >
                {mark}
              </Tooltip>
            ) : (
              mark
            )}

            {/* Header: where the comment is, not its number (said to a screen reader) */}
            <div className={styles.commentHeader}>
              <div className={styles.commentHeaderLeft}>
                {isBot ? <BotRegular fontSize={20} /> : <PersonRegular fontSize={20} />}
                <span className={styles.srOnly}>Comment {comment.number}</span>
                {where.path ? (
                  <Tooltip content={where.path} relationship="description">
                    {heading}
                  </Tooltip>
                ) : (
                  heading
                )}
                {timeAgo(comment.published_date) && (
                  <Tooltip content={formatDate(comment.published_date)} relationship="label">
                    <Caption1 style={{ color: tokens.colorNeutralForeground3, cursor: "default" }}>
                      {timeAgo(comment.published_date)}
                    </Caption1>
                  </Tooltip>
                )}
              </div>
            </div>

            {/* Meta */}
            <div className={styles.metaRow}>
              <Caption1>
                <strong>Reviewer:</strong> {comment.reviewer}
              </Caption1>
              {comment.severity && (
                <Badge appearance="outline" size="small">
                  {comment.severity}
                </Badge>
              )}
              {comment.category && (
                <Badge appearance="tint" color="informative" size="small">
                  {comment.category}
                </Badge>
              )}
            </div>

            <HairlineDivider />

            {/* Comment body: the tinted box is the comment, no label above it */}
            <div className={styles.mdContent} data-testid={`comment-text-${comment.thread_id}`}>
              <ReactMarkdown {...markdownPlugins}>{comment.comment_text}</ReactMarkdown>
            </div>

            {/* Code suggestion */}
            {comment.code_suggestion && (
              <div>
                <Body2>
                  <strong>Code suggestion</strong>
                </Body2>
                <pre className={styles.codeBlock}>{comment.code_suggestion}</pre>
              </div>
            )}

            {/* Decision + Reply (read-only, from prompt file) */}
            {triaged && (
              <>
                <HairlineDivider />
                <div className={styles.decisionBox}>
                  <div className={styles.metaRow}>
                    <Body2>
                      <strong>Decision:</strong>
                    </Body2>
                    <Badge
                      appearance="filled"
                      color={decisionColor(comment.decision)}
                      size="medium"
                    >
                      {comment.decision}
                    </Badge>
                  </div>
                  <Body2>
                    <strong>Reply:</strong>
                  </Body2>
                  <div className={styles.mdContent}>
                    <ReactMarkdown {...markdownPlugins}>{comment.reply}</ReactMarkdown>
                  </div>
                </div>
              </>
            )}

            {/* Reply box: an open thread with no reply in the card yet */}
            {!triaged && !resolved && (
              <>
                <HairlineDivider />
                <div className={styles.decisionBox} data-testid={`reply-box-${comment.thread_id}`}>
                  <Field label="Reply" hint={draftFor(comment.number).hint} size="small">
                    <Textarea
                      value={draftFor(comment.number).reply}
                      onChange={(_, d) => setDraft(comment.number, { reply: d.value })}
                      placeholder="What you did about it, in a sentence or two."
                      resize="vertical"
                      aria-label={`Reply to comment ${comment.number}`}
                    />
                  </Field>
                  <div className={styles.actionRow}>
                    <Dropdown
                      aria-label={`Status for comment ${comment.number}`}
                      size="small"
                      value={
                        draftFor(comment.number).status === NO_STATUS_CHANGE
                          ? NO_STATUS_CHANGE_LABEL
                          : draftFor(comment.number).status
                      }
                      selectedOptions={[draftFor(comment.number).status]}
                      onOptionSelect={(_, d) =>
                        setDraft(comment.number, {
                          status: (d.optionValue as StatusChoice) ?? NO_STATUS_CHANGE,
                        })
                      }
                    >
                      <Option value={NO_STATUS_CHANGE} text={NO_STATUS_CHANGE_LABEL}>
                        {NO_STATUS_CHANGE_LABEL}
                      </Option>
                      {replyStatusesFor(env?.tracker).map((value) => (
                        <Option key={value} value={value} text={value}>
                          {draftFor(comment.number).suggested === value
                            ? `${value} (suggested)`
                            : value}
                        </Option>
                      ))}
                    </Dropdown>
                    {modelReady ? (
                      <Button
                        size="small"
                        icon={
                          suggesting ? (
                            <Spinner size="tiny" aria-label="Suggesting a reply..." />
                          ) : (
                            <SparkleRegular />
                          )
                        }
                        disabled={suggesting}
                        onClick={() => suggestFor(comment)}
                      >
                        {suggesting ? "Drafting..." : "Suggest a reply"}
                      </Button>
                    ) : (
                      <Caption1 style={{ color: tokens.colorNeutralForeground3 }}>
                        Set ANTHROPIC_API_KEY in the agent&apos;s environment to draft replies here.
                      </Caption1>
                    )}
                    <Button
                      appearance="primary"
                      size="small"
                      icon={
                        resolving ? (
                          <Spinner size="tiny" aria-label="Posting the reply..." />
                        ) : (
                          <SendRegular />
                        )
                      }
                      disabled={resolving || !draftFor(comment.number).reply.trim()}
                      onClick={() => postReply(comment)}
                    >
                      {resolving ? "Posting..." : "Post reply"}
                    </Button>
                  </div>
                </div>
              </>
            )}

            {/* Actions */}
            <div className={styles.actionRow}>
              {triaged && !resolved && (
                <Button
                  appearance="primary"
                  size="small"
                  icon={
                    resolving ? (
                      <Spinner size="tiny" aria-label="Resolving..." />
                    ) : (
                      <CheckmarkRegular />
                    )
                  }
                  disabled={resolving}
                  onClick={() => resolveComment(comment)}
                >
                  {resolving ? "Resolving..." : "Resolve"}
                </Button>
              )}

              {postedBlocks.has(comment.number) && !justResolved && (
                <span className={styles.successText}>
                  <CheckmarkCircleRegular fontSize={14} />
                  Reply posted
                </span>
              )}

              {justResolved && (
                <span className={styles.successText}>
                  <CheckmarkCircleRegular fontSize={14} />
                  Reply posted &amp; thread resolved
                </span>
              )}

              {resolveErrors[comment.number] && (
                <Caption1 className={styles.errorText}>{resolveErrors[comment.number]}</Caption1>
              )}
            </div>
          </Card>
        );
      })}
    </div>
  );
}
