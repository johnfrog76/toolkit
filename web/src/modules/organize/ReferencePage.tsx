import { useParams } from "react-router";
import { makeStyles, tokens } from "@fluentui/react-components";
import { BookRegular } from "@fluentui/react-icons";
import { DetailHeader } from "../../shared/DetailHeader";
import { EmptyState } from "../../shared/EmptyState";
import { MarkdownViewer } from "../../shared/MarkdownViewer";
import { factRows } from "../../shared/frontMatter";
import { PanelFrame } from "../../shared/PanelFrame";
import { useGetReferenceDocumentQuery } from "./api.organize";

// The reading room for ONE reference document, read only: the house's reading
// page -- PanelFrame, the back arrow and the title on the left, the refresh on
// the right, ONE MarkdownViewer. The document is read as it is filed; there is
// nothing here that writes (docs/modules/organize.md, "Reference"). Its kind,
// how long it is valid and its source are the first rows of the table at the
// top of the body; the header is the title, the File line and the refresh.
const useStyles = makeStyles({
  page: { display: "flex", flexDirection: "column", gap: tokens.spacingVerticalM, width: "100%" },
});

export function ReferencePage() {
  const styles = useStyles();
  const { name = "" } = useParams();
  const { data, isLoading, isFetching, error, refetch } = useGetReferenceDocumentQuery(name);
  const readable = !!data && !error;
  const missing = error && "status" in error && error.status === 404;

  const empty = readable ? undefined : (
    <EmptyState
      icon={<BookRegular />}
      title={missing ? `No reference document ${name}` : "Could not open this document"}
      detail={
        missing
          ? "It is not in the hub's reference folder -- it may have been moved or renamed."
          : "The agent did not answer. Nothing was read."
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
            title={readable ? data.title : undefined}
            path={readable ? data.path : undefined}
            refresh={readable ? { onClick: refetch, isFetching } : undefined}
          />
        }
      >
        {readable && (
          <MarkdownViewer
            content={data.body}
            leadRows={factRows([
              ["kind", "reference"],
              ["valid", data.valid],
              ["source", data.source],
            ])}
            pageTitled
            style={{ marginTop: tokens.spacingVerticalS }}
          />
        )}
      </PanelFrame>
    </div>
  );
}
