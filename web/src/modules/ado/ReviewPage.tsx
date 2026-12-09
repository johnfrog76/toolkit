import { useMemo, useState } from "react";
import { useParams, useSearchParams } from "react-router";
import { Caption1, Badge, Button, Spinner, makeStyles, tokens } from "@fluentui/react-components";
import { CloudArrowUpRegular, SaveRegular } from "@fluentui/react-icons";
import { DetailHeader } from "../../shared/DetailHeader";
import {
  factRows,
  frontMatterTags,
  frontMatterValue,
  leftoverFrontMatter,
  tagsValue,
} from "../../shared/frontMatter";
import { frontMatterOf } from "../../shared/prepareMarkdown";
import { MarkdownBlock } from "../../shared/MarkdownBlock";
import { MarkdownViewer } from "../../shared/MarkdownViewer";
import { PanelFrame } from "../../shared/PanelFrame";
import {
  useGetReviewPreviewQuery,
  useGetReviewDetailQuery,
  useRunCommandMutation,
} from "./api.ado";
import { DocumentSearchRegular } from "@fluentui/react-icons";
import { EmptyState } from "../../shared/EmptyState";

// What the page draws itself: the title in the header, the period line above the
// body, the tags and `generated` as the first rows of the table at the top of the
// body. The keys nobody names follow them.
const REVIEW_DRAWN_KEYS = ["title", "period", "generated", "tags"] as const;

const useStyles = makeStyles({
  page: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalM,
    width: "100%",
  },
  resultBox: {
    marginTop: tokens.spacingVerticalS,
    padding: tokens.spacingVerticalS,
    backgroundColor: tokens.colorNeutralBackground3,
    borderRadius: tokens.borderRadiusMedium,
    fontFamily: tokens.fontFamilyMonospace,
    fontSize: tokens.fontSizeBase200,
    whiteSpace: "pre-wrap" as const,
    overflowX: "auto" as const,
  },
  metaLine: {
    display: "flex",
    gap: tokens.spacingHorizontalS,
    alignItems: "center",
    color: tokens.colorNeutralForeground3,
    marginTop: tokens.spacingVerticalXS,
    flexWrap: "wrap" as const,
  },
});

function periodFromFile(file: string): string {
  const match = file.match(/(\d{4}-\d{2}-\d{2})_(\d{4}-\d{2}-\d{2})/);
  if (!match) return "";
  return `${match[1]} – ${match[2]}`;
}

export function ReviewPage() {
  const styles = useStyles();
  const { folder: folderParam } = useParams<{ folder?: string }>();
  const [searchParams] = useSearchParams();
  const slugs = searchParams.get("slugs") ?? undefined;
  // An archived review's row links with ?archived=true: it lives in reviews/archive/.
  const archived = searchParams.get("archived") === "true";

  const { data, isLoading, isFetching, isError, refetch } = useGetReviewPreviewQuery();
  const [runCommand, { isLoading: isCommitting }] = useRunCommandMutation();
  const [commitResult, setCommitResult] = useState<string | null>(null);

  const pendingFiles = data?.files ?? [];
  const activeFolder = folderParam ?? null;

  const {
    data: reviewDetail,
    isLoading: detailLoading,
    isFetching: detailFetching,
  } = useGetReviewDetailQuery({ folder: activeFolder!, slugs, archived }, { skip: !activeFolder });

  // The review's front matter (orgs, generated, ...) is a table at the top of
  // the body; the body is the review itself. The period is drawn above the body.
  const parts = useMemo(() => frontMatterOf(reviewDetail?.content ?? ""), [reviewDetail?.content]);

  const generated = frontMatterValue(parts.frontMatter, "generated");
  // One review is being read: its header is the title and the File line, and
  // what the header said of it is the table's first rows. The pending list and
  // the empty page show no document, and keep their header as it was.
  const readingOne = pendingFiles.length === 0 && !!reviewDetail;

  const commit = async (noPush: boolean) => {
    setCommitResult(null);
    const params = noPush ? ["-NoPush"] : [];
    try {
      const result = await runCommand({ name: "PublishWorkReview", params }).unwrap();
      setCommitResult(result.output ?? result.error ?? result.status);
      if (result.status === "success") refetch();
    } catch {}
  };

  return (
    <div className={styles.page}>
      <PanelFrame
        loading={isLoading || detailLoading}
        loadingLabel="Loading reviews..."
        empty={
          isError ? (
            <EmptyState
              icon={<DocumentSearchRegular />}
              tone="unread"
              title="Could not load your reviews"
              detail="The agent did not answer. Nothing was read."
            />
          ) : !pendingFiles.length && !activeFolder ? (
            <EmptyState
              icon={<DocumentSearchRegular />}
              title="No reviews yet"
              detail="A review is written from a period's cards. The + on the Growth page makes one."
            />
          ) : undefined
        }
        headerLeft={
          <DetailHeader
            title={
              pendingFiles.length > 0
                ? "Pending Review"
                : reviewDetail
                  ? reviewDetail.title || reviewDetail.period
                  : "Reviews"
            }
            meta={
              readingOne ? undefined : (
                <>
                  <Badge color="brand" appearance="outline" size="small">
                    Review
                  </Badge>
                  {pendingFiles.length > 0 && (
                    <Badge color="warning" appearance="filled" size="medium">
                      {pendingFiles.length} file{pendingFiles.length !== 1 ? "s" : ""}
                    </Badge>
                  )}
                </>
              )
            }
            path={pendingFiles.length === 0 ? reviewDetail?.path : undefined}
            refresh={pendingFiles.length > 0 ? { onClick: refetch, isFetching } : undefined}
            actions={
              pendingFiles.length > 0 ? (
                <>
                  <Button
                    icon={<SaveRegular />}
                    size="small"
                    appearance="subtle"
                    disabled={isCommitting}
                    onClick={() => commit(true)}
                  >
                    Commit only
                  </Button>
                  <Button
                    icon={<CloudArrowUpRegular />}
                    size="small"
                    appearance="primary"
                    disabled={isCommitting}
                    onClick={() => commit(false)}
                  >
                    Commit &amp; Sync
                  </Button>
                </>
              ) : undefined
            }
          />
        }
      >
        {pendingFiles.length > 0 ? (
          <>
            {pendingFiles.map((f) => (
              <div key={f.file}>
                <Caption1
                  style={{
                    display: "block",
                    color: tokens.colorNeutralForeground3,
                    marginTop: tokens.spacingVerticalS,
                    marginBottom: tokens.spacingVerticalXS,
                  }}
                >
                  {f.file}
                  {periodFromFile(f.file) && ` — ${periodFromFile(f.file)}`}
                </Caption1>
                <MarkdownBlock>{f.content}</MarkdownBlock>
              </div>
            ))}
            {commitResult && <div className={styles.resultBox}>{commitResult}</div>}
          </>
        ) : detailFetching ? (
          <div
            style={{
              padding: tokens.spacingVerticalL,
              display: "flex",
              justifyContent: "center",
            }}
          >
            <Spinner size="medium" aria-label="Loading the review..." />
          </div>
        ) : reviewDetail ? (
          <>
            <div className={styles.metaLine}>
              <Caption1>{reviewDetail.period}</Caption1>
              <Caption1>&middot;</Caption1>
              <Caption1>{reviewDetail.folder}</Caption1>
            </div>
            <MarkdownViewer
              content={parts.body}
              leadRows={factRows([
                ["tags", tagsValue(frontMatterTags(parts.frontMatter))],
                ["kind", "Review"],
                ["generated", generated],
              ])}
              frontMatter={leftoverFrontMatter(parts.frontMatter, REVIEW_DRAWN_KEYS)}
              pageTitled
              style={{ marginTop: tokens.spacingVerticalS }}
            />
          </>
        ) : null}
      </PanelFrame>
    </div>
  );
}
