import { Caption1, makeStyles, tokens } from "@fluentui/react-components";
import { TagRegular } from "@fluentui/react-icons";
import { shippedLine, useGetReleasesQuery } from "./api.solitaireAgile";

const useStyles = makeStyles({
  line: {
    display: "flex",
    alignItems: "center",
    gap: tokens.spacingHorizontalXS,
    color: tokens.colorNeutralForeground2,
  },
});

/**
 * A card's "Shipped in" line (docs/modules/solitaire-agile.md, "Releases: what
 * shipped, read from git"): the card page's CARD_LINE_SLOT, filled only where
 * Team Agile is on. The words are the CLI's -- each card's `line` from
 * `Releases -AsJson`, through GET /api/ritual/releases -- so this draws
 * "Shipped in v1.7.0", "Not in a release yet", "Commits not in this clone" or
 * "No commit" as it is given, in plain fg2 -- the same sentence the terminal prints.
 * The card is matched by its folder and its file, which the card page hands
 * it. Nothing while the read runs, where it could not happen (no clone of the
 * Space here: the CLI's `Releases` says why), or for a card it does not know.
 */
export function ShippedInLine({ filename, folder }: { filename?: string; folder?: string }) {
  const styles = useStyles();
  const { data } = useGetReleasesQuery();
  const line = shippedLine(data, filename, folder);
  if (!line) return null;
  // Beside "Copy the file path" in the card page's header: its own separator,
  // so nothing at all -- no separator either -- while there is no line.
  return (
    <Caption1 className={styles.line} data-testid="shipped-in">
      <span aria-hidden="true">·</span>
      <TagRegular aria-hidden />
      <span data-testid="shipped-in-text">{line}</span>
    </Caption1>
  );
}
