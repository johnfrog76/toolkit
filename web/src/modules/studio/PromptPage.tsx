import { useMemo, useState } from "react";
import { useParams } from "react-router";
import { Caption1, Link, makeStyles, tokens } from "@fluentui/react-components";
import { SparkleRegular } from "@fluentui/react-icons";
import { DetailHeader } from "../../shared/DetailHeader";
import { CardActions, ROW } from "../../shared/CardActions";
import { copyText } from "../../shared/copyText";
import { EmptyState } from "../../shared/EmptyState";
import {
  factRows,
  frontMatterTags,
  frontMatterValue,
  leftoverFrontMatter,
  tagsValue,
} from "../../shared/frontMatter";
import { MarkdownViewer } from "../../shared/MarkdownViewer";
import { frontMatterOf } from "../../shared/prepareMarkdown";
import { PanelFrame } from "../../shared/PanelFrame";
import { useGetPromptQuery } from "./api.studio";
import { promptReference } from "./PromptsCard";
import { groupLabel, senderLabel, workflowLabel } from "./prompts";
import { settleCardAction } from "../../shared/cardActionOutcome";

// The reading room for ONE agentic prompt -- the house's reading page,
// the frame a hub design is read in (DesignNotePage): PanelFrame, the back arrow
// and the name on the left, compact controls on the right, the file's address,
// and ONE MarkdownViewer. Read-only: a prompt is changed in its file.
//
// The card's row carries the record (title, purpose, owner, category); the
// detail is here, in the table at the top of the body.
//
// What every markdown page passes its header: the back arrow, the title, the
// shared "Copy the file path" and its actions -- nothing else. What a header used
// to carry is the table's first rows, each only where the prompt has a value and
// in the words the header used: the description, the tags, whose it is, the
// category, who sends it, the add-on, the ways of working, what it drives, when
// it changed, and whether a copy of yours runs instead of ToolKit's. These are
// the front matter keys the page draws itself (the title in the header; the
// description, category and tags as those rows); the rest (`argument-hint`,
// `agent`, `tools`) follow them in the same table.
const DRAWN_KEYS = ["title", "description", "category", "tags"] as const;

const useStyles = makeStyles({
  page: { display: "flex", flexDirection: "column", gap: tokens.spacingVerticalM, width: "100%" },
  copied: { color: tokens.colorPaletteGreenForeground1 },
});

export function PromptPage() {
  const styles = useStyles();
  // The address is the row's ref: a shipped prompt's name, yours/<name>, or space/<name>.
  const params = useParams();
  const ref = params["*"] ?? "";
  const { data, isLoading, isFetching, error, refetch } = useGetPromptQuery(ref);
  const readable = !!data && !error;
  const [copied, setCopied] = useState<"prompt" | "reference" | null>(null);
  const copy = async () => {
    if (!data) return;
    await copyText(data.body);
    setCopied("prompt");
    // The line beside the menu is seen, not read: the one live region says it.
    settleCardAction(true);
  };

  // The file's front matter feeds the header; the body is its prose alone.
  const parts = useMemo(() => frontMatterOf(data?.body ?? ""), [data?.body]);
  const description = data?.description || frontMatterValue(parts.frontMatter, "description");

  const missing = error && "status" in error && error.status === 404;
  const detail =
    error && "data" in error && typeof (error.data as { detail?: unknown })?.detail === "string"
      ? (error.data as { detail: string }).detail
      : null;
  const empty = readable ? undefined : (
    <EmptyState
      icon={<SparkleRegular />}
      tone="error"
      title={missing ? `No prompt ${ref}` : "Could not open this prompt"}
      detail={
        missing
          ? detail || "It is not in agentic/, in your hub's, or in the Space's repository."
          : "The agent did not answer. Nothing was read."
      }
    />
  );

  return (
    <div className={styles.page}>
      <PanelFrame
        loading={isLoading}
        loadingLabel="Reading the prompt..."
        empty={empty}
        headerLeft={
          <DetailHeader
            title={readable ? data.title || data.name : undefined}
            path={readable ? data.file_path : undefined}
            refresh={readable ? { onClick: refetch, isFetching } : undefined}
            actions={
              readable ? (
                <>
                  {copied ? (
                    <Caption1 className={styles.copied}>Copied the {copied}</Caption1>
                  ) : null}
                  <CardActions
                    primaryAction={ROW.copy.action({
                      detail: "prompt",
                      onClick: () => void copy(),
                    })}
                    menuLabel={`Actions for ${data.name}`}
                    secondaryActions={[
                      ROW.copy.action({
                        detail: "reference",
                        onClick: () => {
                          void copyText(promptReference(data)).then(() => {
                            setCopied("reference");
                            settleCardAction(true);
                          });
                        },
                      }),
                    ]}
                  />
                </>
              ) : undefined
            }
          />
        }
      >
        {readable && (
          <>
            <MarkdownViewer
              content={parts.body}
              leadRows={factRows([
                ["description", description],
                ["tags", tagsValue(frontMatterTags(parts.frontMatter))],
                ["whose", groupLabel(data.group)],
                ["category", data.category],
                // The words the header said, less the two its key now says.
                ["sent by", senderLabel(data).replace(/^sent by /, "")],
                ["add-on", data.module !== "core" ? data.module : ""],
                ["ways of working", data.workflows.map((w) => workflowLabel(w)).join(", ")],
                ["drives", data.drives],
                [
                  "changed",
                  data.changed && data.history ? (
                    <Link href={data.history} target="_blank" rel="noopener noreferrer">
                      {data.changed}
                    </Link>
                  ) : (
                    data.changed
                  ),
                ],
                ["on this machine", data.overrides ? "runs instead of ToolKit's" : ""],
              ])}
              frontMatter={leftoverFrontMatter(parts.frontMatter, DRAWN_KEYS)}
              pageTitled
              style={{ marginTop: tokens.spacingVerticalS }}
            />
          </>
        )}
      </PanelFrame>
    </div>
  );
}
