import { useMemo, useState } from "react";
import { Button, Caption1, Spinner, makeStyles, tokens } from "@fluentui/react-components";
import { ChevronLeftRegular, ChevronRightRegular, TagRegular } from "@fluentui/react-icons";
import { EmptyState } from "../../shared/EmptyState";
import { useGetReleasesQuery } from "./api.solitaireAgile";
import { ReleaseFieldset } from "./ReleaseFieldset";
import {
  RELEASES_AGENT_AWAY,
  RELEASES_LOADING,
  RELEASES_PAGER,
  RELEASES_UNREAD,
  nextName,
  pageIndex,
  pageWords,
  previousName,
  releasePages,
} from "./releases";

// The Releases tab's releases (docs/modules/solitaire-agile.md, "The Releases tab:
// one release per page"): GET /api/ritual/releases -- the CLI's `Releases -AsJson`,
// the same read every card page's "Shipped in" line shares -- drawn one release per
// page, opening on the release in progress. Previous and Next are named for the
// neighbouring releases, with "i of n" between them; under them, the read's own line
// that the tags may be behind the remote, with when the clone last fetched. A read,
// so nothing here fetches git or writes anything.

const useStyles = makeStyles({
  root: { display: "flex", flexDirection: "column", rowGap: tokens.spacingVerticalS },
  pager: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    columnGap: tokens.spacingHorizontalM,
  },
  where: { color: tokens.colorNeutralForeground2 },
  stale: { color: tokens.colorNeutralForeground3 },
});

export function ReleasesPager() {
  const styles = useStyles();
  const { data, isLoading, error } = useGetReleasesQuery();
  const pages = useMemo(() => releasePages(data), [data]);
  // null: the page the tab opens on, the release in progress.
  const [chosen, setChosen] = useState<string | null>(null);

  if (isLoading) return <Spinner size="tiny" label={RELEASES_LOADING} />;
  if (error || !data)
    return (
      <EmptyState
        icon={<TagRegular />}
        tone="error"
        title={RELEASES_UNREAD}
        detail={RELEASES_AGENT_AWAY}
      />
    );
  // A missing part -- no clone here, a Space not on GitHub -- is the verb's sentence.
  if (!data.ok || pages.length === 0)
    return <EmptyState icon={<TagRegular />} title={data.reason} detail={data.hint || undefined} />;

  const at = pageIndex(pages, chosen);
  const page = pages[at];
  const before = at > 0 ? pages[at - 1] : undefined;
  const after = at < pages.length - 1 ? pages[at + 1] : undefined;
  return (
    <section className={styles.root} aria-label="Releases" data-releases="">
      <ReleaseFieldset key={page.key} page={page} />
      <nav className={styles.pager} aria-label={RELEASES_PAGER}>
        <Button
          appearance="subtle"
          icon={<ChevronLeftRegular />}
          disabled={!before}
          onClick={() => before && setChosen(before.key)}
        >
          {before ? previousName(before.label) : "Previous"}
        </Button>
        <Caption1 className={styles.where} aria-live="polite" data-release-page="">
          {pageWords(at, pages.length)}
        </Caption1>
        <Button
          appearance="subtle"
          icon={<ChevronRightRegular />}
          iconPosition="after"
          disabled={!after}
          onClick={() => after && setChosen(after.key)}
        >
          {after ? nextName(after.label) : "Next"}
        </Button>
      </nav>
      {data.stale ? <Caption1 className={styles.stale}>{data.stale}</Caption1> : null}
    </section>
  );
}
