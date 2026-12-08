import { cloneElement, useState } from "react";
import type { ReactElement } from "react";
import { useParams } from "react-router";
import { Caption1, ProgressBar, Tooltip, makeStyles, tokens } from "@fluentui/react-components";
import { DetailHeader } from "../../shared/DetailHeader";
import { PanelFrame } from "../../shared/PanelFrame";
import { MarkdownViewer } from "../../shared/MarkdownViewer";
import { factRows } from "../../shared/frontMatter";
import { checklistProgressWords } from "../../shell/CardItem";
import { useGetPromptDetailQuery } from "./api.ado";
import { DocumentTextRegular } from "@fluentui/react-icons";
import { EmptyState } from "../../shared/EmptyState";
import { StatusMessage } from "../../shared/StatusMessage";
import { CardPictures, imageLine } from "./CardCover";
import { AttachActions, AttachZone } from "./AttachCover";
import { STAMPS } from "../../shell/consts";
import { DesignChip } from "./DesignBindings";
import { useShellSlot } from "../../shell/cards";
import { CARD_LINE_SLOT } from "../../shell/slots";

const useStyles = makeStyles({
  page: {
    display: "flex",
    flexDirection: "column",
    gap: tokens.spacingVerticalM,
    width: "100%",
  },
  progressRow: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalS,
  },
  progressBar: {
    width: "120px",
  },
});

/** The folder a card's file sits in -- current/ or backlog/, the two this page
 *  reads -- from the path the agent serves; undefined from an older agent. */
function cardFolder(path: string | undefined): string | undefined {
  if (!path) return undefined;
  const parts = path.split(/[\\/]/);
  return parts.length > 1 ? parts[parts.length - 2] : undefined;
}

export function PromptDetailPage() {
  const styles = useStyles();
  const { filename } = useParams<{ filename: string }>();

  const { data, isLoading, isError, refetch } = useGetPromptDetailQuery(filename ?? "", {
    skip: !filename,
  });
  // A picture asked for from the header (Replace cover, Add before): the zone
  // for it is drawn under the pictures until it is attached or cancelled (C2).
  const [asking, setAsking] = useState<"cover" | "before" | null>(null);
  // What the header's Delete the cover came to, said once under the header.
  const [coverSaid, setCoverSaid] = useState<string | null>(null);
  // The menu's Delete was already said (shared/cardActionOutcome): the line is shown, not read.
  const [coverSilent, setCoverSilent] = useState(false);
  const hasCover = !!data && !!imageLine(data.content, STAMPS.cover);
  // Lines another module adds about this card (Team Agile's "Shipped in"): none
  // where that module is off, so nothing is drawn and nothing is fetched.
  const cardLines = useShellSlot(CARD_LINE_SLOT);

  return (
    <div className={styles.page}>
      <PanelFrame
        loading={isLoading}
        loadingLabel="Loading prompt..."
        empty={
          isError ? (
            <EmptyState
              icon={<DocumentTextRegular />}
              tone="error"
              title="Could not open this card"
              detail={
                <>
                  The agent did not answer, or there is no such file: <code>{filename}</code>
                </>
              }
            />
          ) : undefined
        }
        headerLeft={
          <DetailHeader
            title={data ? data.title || data.filename : undefined}
            path={data?.path}
            fileTrail={
              data && cardLines.length > 0
                ? cardLines.map((line) =>
                    cloneElement(line as ReactElement<{ filename?: string; folder?: string }>, {
                      filename: data.filename,
                      folder: cardFolder(data.path),
                    }),
                  )
                : undefined
            }
            actions={
              data ? (
                <>
                  {/* With a cover: Replace cover, Add before, Delete the cover (C2). */}
                  <AttachActions
                    filename={data.filename}
                    title={data.name || data.title || data.filename}
                    content={data.content}
                    onDone={(said, silent) => {
                      setCoverSaid(said);
                      setCoverSilent(!!silent);
                      void refetch();
                    }}
                    onAsk={setAsking}
                  />
                </>
              ) : undefined
            }
          />
        }
      >
        {coverSaid ? (
          <StatusMessage status="success" onDismiss={() => setCoverSaid(null)} silent={coverSilent}>
            {coverSaid}
          </StatusMessage>
        ) : null}
        {/* No cover yet: the drop zone is the cover's place, under the header --
            a short empty box that takes the picture's 16:10 once one is held (C2). */}
        {data && !hasCover && (
          <AttachZone
            filename={data.filename}
            content={data.content}
            kind="cover"
            onDone={() => {
              // A new picture: what the last Delete said is no longer true.
              setCoverSaid(null);
              void refetch();
            }}
          />
        )}
        {/* The cover under the header -- or Before and After side by side. */}
        {data && (
          <CardPictures
            cover={data.cover}
            before={data.before}
            content={data.content}
            label={data.name || data.title || data.filename}
          />
        )}
        {/* Asked from the header: a zone for the before, or a replacement cover. */}
        {data && asking && (
          <AttachZone
            filename={data.filename}
            content={data.content}
            kind={asking}
            onDone={() => {
              setAsking(null);
              setCoverSaid(null);
              void refetch();
            }}
            onClose={() => setAsking(null)}
          />
        )}
        {/* What the header used to carry beside its actions -- the checklist, the
            state, the sprint and the design it is bound to -- is the first rows
            of the table at the top of the body. */}
        {data && (
          <MarkdownViewer
            content={data.content}
            leadRows={factRows([
              [
                "checklist",
                data.total > 0 ? (
                  <div className={styles.progressRow}>
                    <ProgressBar
                      className={styles.progressBar}
                      aria-label={checklistProgressWords(data.checked, data.total)}
                      value={data.checked / data.total}
                      thickness="large"
                      color={data.checked === data.total ? "success" : "brand"}
                    />
                    <Tooltip
                      content={checklistProgressWords(data.checked, data.total)}
                      relationship="description"
                    >
                      <Caption1 style={{ cursor: "default" }}>{data.progress}</Caption1>
                    </Tooltip>
                  </div>
                ) : null,
              ],
              ["status", data.status],
              ["sprint", data.sprint !== "--" ? data.sprint : ""],
              ["design", data.design ? <DesignChip design={data.design} /> : null],
            ])}
            pageTitled
            style={{ marginTop: tokens.spacingVerticalS }}
          />
        )}
      </PanelFrame>
    </div>
  );
}
