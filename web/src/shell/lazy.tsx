/**
 * A module part that is fetched when it is first drawn, not when the app
 * loads.
 *
 * "Off means absent" ends in "no bytes": a module whose flag is off must ship
 * nothing to the browser. The registry has to read every module's DESCRIPTOR
 * -- id, flag, route paths, nav entry -- to decide what mounts, so a
 * descriptor is small and static and imports no component. Every page, card
 * and header item a module contributes comes through here instead: a dynamic
 * `import()` that Vite splits into its own chunk, and a Suspense boundary
 * around it, so the shell never has to grow one. The deck module drew this
 * shape first (its engine and voices were the weight that made it real).
 *
 * `pick` names the export, because the house exports its components by name
 * and React.lazy wants a default. The boundary is per part rather than around
 * the router outlet or the home grid: a card that is still loading shows its
 * own spinner in its own place, and the cards around it draw at once.
 */
import { Suspense, lazy } from "react";
import type { ComponentType, ReactElement } from "react";
import { FluentProvider, Spinner, makeStyles, tokens } from "@fluentui/react-components";
import { PANEL_GRID_MIN_WIDTH_PX, PANEL_HEIGHT_PX, SHORT_PANEL_HEIGHT_PX } from "./panelHeight";
import { darkTheme } from "./theme";

/** The house's "still loading" for a module part: small, quiet, in place, and
 *  SAYING so -- every loading state in the product reads "Loading ...", and the
 *  smoke test waits for that word to clear before it reads a page. */
export const lazyFallback: ReactElement = <Spinner size="tiny" label="Loading..." />;

const usePageStyles = makeStyles({
  // The page's own panel: PanelFrame's surface, full content width, in the box where the page's
  // panel will draw. On a wide page that is the one panel height; where the panels stack and take
  // their items' height, the short panel height, which is under what a list or a deck usually
  // brings, so the page grows downward. A short empty state can still arrive under it.
  panel: {
    boxSizing: "border-box",
    width: "100%",
    height: `${SHORT_PANEL_HEIGHT_PX}px`,
    [`@media (min-width: ${PANEL_GRID_MIN_WIDTH_PX}px)`]: { height: `${PANEL_HEIGHT_PX}px` },
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    padding: tokens.spacingVerticalM,
    borderRadius: tokens.borderRadiusMedium,
    backgroundColor: tokens.colorNeutralBackgroundAlpha,
    border: `1px solid ${tokens.colorNeutralStroke1}`,
  },
  // The room: a full-screen ground with no card on it.
  room: {
    boxSizing: "border-box",
    minHeight: "100vh",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
  },
  spinner: { gap: "12px" },
});

/** Where a page-level loading state draws: `panel`, the shell's page panel, for a page inside the
 *  shell; `room`, the dark ground of a chromeless page, whatever the theme around it. */
export type PageGround = "panel" | "room";

export interface PageLoadingProps {
  /** What is loading, in the house's three-dot form; default `Loading...`. */
  label?: string;
  /** Where it draws; default `panel`. */
  ground?: PageGround;
}

/** The house's "still loading" for a whole page: a medium spinner, its label after it, centred
 *  both ways on the ground the page will draw on. `lazyFallback` stays the card-sized one. */
export function PageLoading({ label = "Loading...", ground = "panel" }: PageLoadingProps) {
  const styles = usePageStyles();
  const state = (
    <div role="status" className={ground === "room" ? styles.room : styles.panel}>
      <Spinner size="medium" label={label} className={styles.spinner} />
    </div>
  );
  if (ground === "panel") return state;
  // The room is dark in every theme, so it carries its own provider, as the player's room does.
  return (
    <FluentProvider theme={darkTheme} style={{ colorScheme: "dark" }}>
      <main>{state}</main>
    </FluentProvider>
  );
}

/** A page-level fallback for a `lazyPart` or a Suspense boundary: `pageFallback("Loading decks...")`. */
export function pageFallback(label?: string, ground?: PageGround): ReactElement {
  return <PageLoading label={label} ground={ground} />;
}

export function lazyPart<M, P extends object>(
  load: () => Promise<M>,
  pick: (m: M) => ComponentType<P>,
  fallback: ReactElement | null = lazyFallback,
): ComponentType<P> {
  // React.lazy types its result over PropsWithRef; the part's props are P.
  const Inner = lazy(() =>
    load().then((m) => ({ default: pick(m) })),
  ) as unknown as ComponentType<P>;
  function LazyPart(props: P) {
    return (
      <Suspense fallback={fallback}>
        <Inner {...props} />
      </Suspense>
    );
  }
  return LazyPart;
}
