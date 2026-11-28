import { useMemo } from "react";
import { useParams } from "react-router";
import { Badge, Button, Caption1, makeStyles, tokens } from "@fluentui/react-components";
import { CommentRegular, LightbulbRegular, OpenRegular } from "@fluentui/react-icons";
import { useGetDesignDocQuery, useGetIssueDetailQuery } from "./api.ado";
import type { DesignDocDetail, IssueDetail } from "./api.ado";
import { documentWithThread } from "./documentWithThread";
import { repoLinkBase } from "./docRooms";
import { FOLDERS } from "../../shell/consts";
import { DetailHeader } from "../../shared/DetailHeader";
import { EmptyState } from "../../shared/EmptyState";
import { MarkdownViewer } from "../../shared/MarkdownViewer";
import { frontMatterTags, leftoverFrontMatter } from "../../shared/frontMatter";
import { frontMatterOf } from "../../shared/prepareMarkdown";
import { PanelFrame } from "../../shared/PanelFrame";

// The reading room for ONE design or spec (Studio S2, D-S11) -- the house's
// reading page, the same frame an issue or a card is read in: PanelFrame, the
// back arrow and the title on the left, compact controls on the right, and ONE
// MarkdownViewer. When the document names a thread (a `> GitHub:` line), the
// thread is part of that one document, after the file -- read from the same
// route the issue's own reading room reads, so one zoom, one "On this page".
// What the header draws from the front matter itself; the rest is a table at the top of the body.
const DOC_DRAWN_KEYS = ["title", "id", "description", "tags"] as const;

const useStyles = makeStyles({
  page: { display: "flex", flexDirection: "column", gap: tokens.spacingVerticalM, width: "100%" },
});

/** The document, then its thread when it has one and it could be read -- the
 *  reading room's "document with a thread" face (documentWithThread.ts). */
export function designDocument(doc: DesignDocDetail, thread?: IssueDetail): string {
  return documentWithThread(doc.body, thread);
}

export function DesignDocPage({ archive = false }: { archive?: boolean }) {
  const styles = useStyles();
  const params = useParams();
  const name = params.name ?? "";
  // The archive route (design lifecycle L2): /design/:folder/archive/:name
  // reads folder/archive/name -- the folder the agent lists it under.
  const folder = archive ? `${params.folder ?? ""}/${FOLDERS.archive}` : (params.folder ?? "");
  const { data, isLoading, isFetching, error, refetch } = useGetDesignDocQuery({ folder, name });
  const readable = data && data.supported && !data.reason && !error;
  // The thread is read only when the document names one in THIS Space's repo:
  // the issue route resolves its repo among the Space's, so another repo's
  // issue would be the wrong one. Elsewhere the header still links it.
  const threadHere = !!(readable && data.thread_number && data.thread_repo === data.repo);
  const { data: thread } = useGetIssueDetailQuery(
    { id: data?.thread_number ?? 0, repo: data?.repo.split("/")[1] },
    { skip: !threadHere },
  );
  // The front matter feeds the header (its id, its description); the body is the prose.
  const parts = useMemo(() => frontMatterOf(data?.body ?? ""), [data?.body]);
  const content = useMemo(
    () =>
      readable
        ? designDocument({ ...data, body: parts.body }, threadHere ? thread : undefined)
        : "",
    [readable, data, parts.body, threadHere, thread],
  );

  // The document's place in the repo: its relative links resolve against it,
  // ONE resolver for both rooms -- a spec's link to its design note
  // opens the note here, a link into docs/ opens the Docs room.
  const links = useMemo(
    () => (data && readable ? repoLinkBase(data.path, data.url) : undefined),
    [readable, data],
  );

  const missing = error && "status" in error && error.status === 404;
  const empty = readable ? undefined : (
    <EmptyState
      icon={<LightbulbRegular />}
      tone={data && !data.supported ? undefined : "error"}
      title={
        data && !data.supported
          ? "No designs in this Space"
          : missing
            ? `No ${folder}/${name}`
            : "Could not open this document"
      }
      detail={
        data?.reason ??
        (data && !data.supported
          ? "The Design tab reads a GitHub repo's design/ and spec/."
          : missing
            ? "It is not in the repo's design/, spec/ or their archives -- it may have moved along its road."
            : "GitHub did not answer. Nothing was read.")
      }
    />
  );

  return (
    <div className={styles.page}>
      <PanelFrame
        loading={isLoading}
        loadingLabel="Reading the document..."
        empty={empty}
        headerLeft={
          <DetailHeader
            tags={readable ? frontMatterTags(parts.frontMatter) : undefined}
            title={readable ? data.title : undefined}
            description={readable ? data.description : undefined}
            // The kind first, then the shared File line, then the rest.
            metaLead={
              readable ? (
                <Badge
                  appearance="tint"
                  size="small"
                  color={data.folder.startsWith("design") ? "brand" : "informative"}
                >
                  {data.folder}
                </Badge>
              ) : undefined
            }
            meta={
              readable ? (
                <>
                  {data.closed ? (
                    <Badge
                      appearance="tint"
                      size="small"
                      color="subtle"
                      title="The day it entered the archive"
                    >
                      Closed {data.closed}
                    </Badge>
                  ) : null}
                  {data.outcome ? (
                    <Badge
                      appearance="outline"
                      size="small"
                      color={data.outcome === "dropped" ? "warning" : "success"}
                    >
                      {data.outcome}
                    </Badge>
                  ) : null}
                  {data.id ? <Caption1 title={data.id}>{data.id.slice(0, 8)}</Caption1> : null}
                  <Caption1>{data.repo}</Caption1>
                </>
              ) : undefined
            }
            path={readable && data.file_path ? data.file_path : undefined}
            url={readable ? data.url : undefined}
            actions={
              readable && data.thread ? (
                <Button
                  size="small"
                  appearance="subtle"
                  icon={<CommentRegular />}
                  title={`The thread, #${data.thread_number} on GitHub`}
                  as="a"
                  href={data.thread}
                  target="_blank"
                  rel="noopener noreferrer"
                />
              ) : undefined
            }
            refresh={readable ? { onClick: refetch, isFetching } : undefined}
            external={
              readable ? (
                <Button
                  size="small"
                  appearance="subtle"
                  icon={<OpenRegular />}
                  title="Open on GitHub"
                  as="a"
                  href={data.url}
                  target="_blank"
                  rel="noopener noreferrer"
                />
              ) : undefined
            }
          />
        }
      >
        {readable && (
          <MarkdownViewer
            content={content}
            frontMatter={leftoverFrontMatter(parts.frontMatter, DOC_DRAWN_KEYS)}
            titleAbove={data.title}
            links={links}
            style={{ marginTop: tokens.spacingVerticalS }}
          />
        )}
      </PanelFrame>
    </div>
  );
}
