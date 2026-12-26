import { useMemo, useState } from "react";
import { useParams } from "react-router";
import { Button, makeStyles, tokens } from "@fluentui/react-components";
import { CommentRegular, LightbulbRegular, ShareRegular } from "@fluentui/react-icons";
import { CardActions, defineRowMoves } from "../../shared/CardActions";
import { ConfirmDialog } from "../../shared/ConfirmDialog";
import { noticeFor, unreachableNotice } from "../../shared/refusal";
import type { ConfirmNotice } from "../../shared/refusal";
import { StatusMessage } from "../../shared/StatusMessage";
import { DetailHeader } from "../../shared/DetailHeader";
import { EmptyState } from "../../shared/EmptyState";
import { MarkdownViewer } from "../../shared/MarkdownViewer";
import {
  factRows,
  frontMatterTags,
  frontMatterValue,
  leftoverFrontMatter,
  tagsValue,
} from "../../shared/frontMatter";
import { frontMatterOf } from "../../shared/prepareMarkdown";
import { PanelFrame } from "../../shared/PanelFrame";
import { useGetEnvQuery } from "../../shell/api";
import { useGetIssueDetailQuery } from "../ado/api.ado";
import { buildPromoteDesignParams, commandResultMessage } from "../ado/cliBridge";
import { documentWithThread } from "../ado/documentWithThread";
import { useGetDesignNoteQuery, useRunPromoteDesignMutation } from "./api.studio";
import type { DesignNote } from "./api.studio";
import type { EnvStatus } from "../../shell/api";
import { noteLinkBase } from "./noteLinks";

// The reading room for ONE hub design note (Studio S2b) -- the house's reading
// page, the frame a card, an issue or a repo's design is read in: PanelFrame, the
// back arrow and the title on the left, compact controls on the right, and ONE
// MarkdownViewer. Its links resolve through the one resolver (shared/docLinks).
//
// The "document with a thread" face (S2b): when the note's `> GitHub:` line
// names an issue that a declared GitHub Space can read (the agent says which,
// `thread_space`), the thread follows the note in the same viewer -- read
// through that Space, which need not be the one you are in. Elsewhere the
// header still links it.
/** Why Promote cannot run here, in words a person can act on -- or null when it
 *  can. Promote files the thread into the Space you are in (the verb's
 *  NewItem), so that Space must be GitHub (D-S9) and, when the note names a
 *  Space, must be that one. The verb holds the same two rules; this says them
 *  before the click. */
/** A design note's own move: Promote opens its thread on the tracker. */
const NOTE_MOVES = defineRowMoves("design", {
  promote: { word: "Promote", icon: ShareRegular },
});

/** Promote's result line, said only once the verb succeeded: the note named as
 *  the question named it, then the issue it opened -- by its number where the
 *  verb's own line names one (a number after a hash, or an issues URL), else as an issue. */
export function promotedSaid(title: string, space: string, output: string | null): string {
  const m = /\/issues\/(\d+)/.exec(output ?? "") ?? /#(\d+)/.exec(output ?? "");
  const issue = m ? `issue #${m[1]}` : "an issue";
  return `Promoted note "${title}". It opened ${issue} in ${space}.`;
}

export function promoteBlocked(
  note: Pick<DesignNote, "space" | "thread">,
  env: EnvStatus | undefined,
): string | null {
  if (note.thread) return "it already has its thread";
  if (env?.tracker !== "github")
    return "a design's thread is a GitHub issue -- switch to a GitHub Space first";
  const here = env?.config?.activeSpace ?? "";
  if (note.space && note.space !== here) {
    const name = env?.config?.spaces.find((s) => s.slug === note.space)?.name || note.space;
    return `this note is for ${name} -- switch to it first`;
  }
  return null;
}

// The front matter keys the page draws itself: the title in the header, the rest
// as the first rows of the table at the top of the body (with the kind, the
// hub-relative path where there is no File line, and whether it is archived). The
// keys nobody names follow them.
const NOTE_DRAWN_KEYS = ["title", "description", "space", "id", "tags"] as const;

const useStyles = makeStyles({
  page: { display: "flex", flexDirection: "column", gap: tokens.spacingVerticalM, width: "100%" },
});

export function DesignNotePage() {
  const styles = useStyles();
  // The address is a live note's name, or a hub path into one of the four
  // folders -- design/archive/old.md, spec/x.spec.md (L2). The splat keeps the
  // slashes; the agent reads either.
  const params = useParams();
  const name = params["*"] ?? params.name ?? "";
  const { data, isLoading, isFetching, error, refetch } = useGetDesignNoteQuery(name);
  // Promote and the "design note" kind are a LIVE note's: a spec, or anything
  // in an archive, is read and not promoted (its road is MoveDesign's, L3).
  const isLiveNote = !!data && (data.kind ?? "note") === "note" && !data.archived;
  const { data: env } = useGetEnvQuery();
  // A note the disk would not hand over answers 200 with its reason, not its text.
  const unreadable = !error && data?.reason ? data.reason : "";
  const readable = !!data && !error && !unreadable;
  const threadReadable = !!(readable && data.thread_number && data.thread_space);
  const { data: thread } = useGetIssueDetailQuery(
    {
      id: data?.thread_number ?? 0,
      repo: data?.thread_repo.split("/")[1],
      space: data?.thread_space,
    },
    { skip: !threadReadable },
  );
  // The front matter feeds the table at the top of the body; the body is the prose.
  const parts = useMemo(() => frontMatterOf(data?.body ?? ""), [data?.body]);
  const noteId = frontMatterValue(parts.frontMatter, "id");
  const content = useMemo(
    () => (readable ? documentWithThread(parts.body, threadReadable ? thread : undefined) : ""),
    [readable, parts.body, threadReadable, thread],
  );
  // A sibling link resolves against the folder the document sits in.
  const folder = name.includes("/") ? name.slice(0, name.lastIndexOf("/")) : "design";
  const file = name.split("/").pop() ?? name;
  const links = useMemo(() => noteLinkBase(folder, file), [folder, file]);
  const [promote, { isLoading: promoting }] = useRunPromoteDesignMutation();
  const [confirming, setConfirming] = useState(false);
  const [refusal, setRefusal] = useState<ConfirmNotice | null>(null);
  const [promoted, setPromoted] = useState<string | null>(null);
  const spaceName = (slug: string) =>
    env?.config?.spaces.find((s) => s.slug === slug)?.name || slug;
  // Promote files the thread into the Space you are in: the confirm says so, in
  // one sentence, because the act reaches outside the note.
  const here = spaceName(env?.config?.activeSpace ?? "");
  const runPromote = async () => {
    setRefusal(null);
    try {
      const result = await promote({ params: buildPromoteDesignParams({ name: file }) }).unwrap();
      if (result.status === "success") {
        setConfirming(false);
        setPromoted(promotedSaid(data?.title ?? file, here, result.output));
        return;
      }
      setRefusal(noticeFor(result, commandResultMessage(result, "Promoted.")));
    } catch {
      setRefusal(unreachableNotice("Could not reach the agent. Nothing was created."));
    }
  };

  const missing = error && "status" in error && error.status === 404;
  const empty = readable ? undefined : unreadable ? (
    // A fact about one file, drawn plainly: the agent answered, the file did not.
    <EmptyState
      icon={<LightbulbRegular />}
      title="This note could not be read"
      detail={`${unreadable}. The other notes are still listed.`}
    />
  ) : (
    <EmptyState
      icon={<LightbulbRegular />}
      tone="unread"
      title={missing ? `No note ${name}` : "Could not open this note"}
      detail={
        missing
          ? "It is not in the hub's design/, spec/ or their archives -- it may have moved along its road, or into its product's repo."
          : "The agent did not answer. Nothing was read."
      }
    />
  );

  return (
    <div className={styles.page}>
      <PanelFrame
        loading={isLoading}
        loadingLabel="Reading the note..."
        empty={empty}
        headerLeft={
          <DetailHeader
            title={readable ? data.title : undefined}
            path={readable && data.file_path ? data.file_path : undefined}
            refresh={readable ? { onClick: refetch, isFetching } : undefined}
            actions={
              readable ? (
                <>
                  {data.thread ? (
                    <Button
                      size="small"
                      appearance="subtle"
                      icon={<CommentRegular />}
                      title={`The thread, #${data.thread_number} on GitHub`}
                      aria-label={`The thread, #${data.thread_number} on GitHub`}
                      as="a"
                      href={data.thread}
                      target="_blank"
                      rel="noopener noreferrer"
                    />
                  ) : isLiveNote ? (
                    <CardActions
                      primaryAction={NOTE_MOVES.promote.action({
                        onClick: () => setConfirming(true),
                        disabled: !!promoteBlocked(data, env) || promoting,
                        whyNot: promoteBlocked(data, env) ?? undefined,
                      })}
                    />
                  ) : null}
                </>
              ) : undefined
            }
          />
        }
      >
        {promoted ? (
          <StatusMessage status="success" onDismiss={() => setPromoted(null)}>
            {promoted}
          </StatusMessage>
        ) : null}
        {readable && (
          <MarkdownViewer
            content={content}
            leadRows={factRows([
              ["description", data.description],
              ["tags", tagsValue(frontMatterTags(parts.frontMatter))],
              [
                "kind",
                [(data.kind ?? "note") === "note" ? "design note" : "spec"]
                  .concat(data.archived ? ["archived"] : [])
                  .join(", "),
              ],
              // Only where there is no File line to hold the address.
              ["path", data.path && !data.file_path ? data.path : ""],
              ["id", noteId],
              ["for", data.space ? spaceName(data.space) : ""],
            ])}
            frontMatter={leftoverFrontMatter(parts.frontMatter, NOTE_DRAWN_KEYS)}
            pageTitled
            links={links}
            style={{ marginTop: tokens.spacingVerticalS }}
          />
        )}
      </PanelFrame>
      <ConfirmDialog
        open={confirming}
        what={readable ? `Promote note "${data.title}"? It opens an issue in ${here}.` : ""}
        confirmLabel="Promote"
        busy={promoting}
        message={refusal}
        onConfirm={runPromote}
        onCancel={() => {
          setConfirming(false);
          setRefusal(null);
        }}
      />
    </div>
  );
}
