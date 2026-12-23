import { Suspense, lazy } from "react";
import type { ReactElement } from "react";
import { AZURE_DEMO_SPACE } from "../../shell/consts";
import { lazyFallback, pageFallback } from "../../shell/lazy";
import { HOME_BANNER_SLOT } from "../../shell/slots";
import type { CardContext, ToolkitModule } from "../../shell/registry";
import { DECKS_HOME, DECK_PAGE_ROUTE, DECK_PLAY_PREFIX } from "./paths";

/**
 * The deck module: a presentation engine where a slide is a React component.
 *
 * Opt in with `features.deck`. Off means absent -- no route, no card, no nav
 * entry -- and ON stays light: everything below is `lazy`, so the engine, the
 * deck and its 38 voice files are a chunk the browser fetches when a deck card
 * or a deck route is actually shown, never part of the first load.
 *
 * Where it shows. The owner's rule: the list of decks "can live under growth
 * tab" -- a presentation is already one of growth's item types, and a deck is
 * what a presentation produces. So the launcher fills the Growth page's slot.
 * A slot nobody renders is invisible, and a switch that does nothing is the
 * defect this module was filed to fix -- so with growth OFF the module has a
 * tab of its own instead.
 *
 * docs/modules/deck.md is the short document; the engine is Connected Deck's.
 */

const DeckHost = lazy(() => import("./DeckHost"));
const DeckNotesHost = lazy(() => import("./DeckHost").then((m) => ({ default: m.DeckNotesHost })));
const DeckLauncher = lazy(() =>
  import("./DeckPickerCard").then((m) => ({ default: m.DeckPickerCard })),
);

// The first-run banner, lazy like the rest: it carries the tour deck's first
// slide, and a person who has dismissed it should never download it.
const HomeBanner = lazy(() => import("./HomeBanner"));
// The Prompt Poet's offer on the shipped Azure demo Space, its own chunk for the same reason.
const PoetBanner = lazy(() => import("./PoetBanner"));

// A deck's page: what the deck file says about it, Play, and this machine's
// Archive -- between the list and the player (docs/modules/deck.md, "A deck's page").
const DeckPage = lazy(() => import("./DeckPage").then((m) => ({ default: m.DeckPage })));

// What each route shows while its chunk arrives: the shell's page-level state, on the ground the page
// will draw on. The launcher is card-sized (a Growth slot card), so it takes the shell's card fallback
// on its own and the page-level one only on its own route.
const LOADING_DECKS = pageFallback("Loading decks...");
const LOADING_DECK = pageFallback("Loading the deck...");
const LOADING_DECK_ROOM = pageFallback("Loading the deck...", "room");
const LOADING_NOTES_ROOM = pageFallback("Loading the speaker notes...", "room");

function Launcher({ fallback = lazyFallback }: { fallback?: ReactElement }) {
  return (
    <Suspense fallback={fallback}>
      <DeckLauncher />
    </Suspense>
  );
}

/**
 * The shipped Azure demo Space while it is still the sample: its slug, `local`, and no address of
 * the person's own. `Connect azure-demo -Address <url>` keeps the slug but gives it an address (and
 * makes it active), and `Connect -As` graduates it to a slug of its own -- either way it is the
 * person's organisation from then on, and the offer is gone.
 */
function isUnconnectedSample(env: CardContext["env"]): boolean {
  return (
    env?.config?.activeSpace === AZURE_DEMO_SPACE && env.spaceStatus === "local" && !env.config.org
  );
}

export { DECKS_HOME };

export const deckModule: ToolkitModule = {
  id: "deck",
  feature: "deck",
  routes: [
    {
      path: "/deck/:deckId",
      element: (
        <Suspense fallback={LOADING_DECK_ROOM}>
          <DeckHost />
        </Suspense>
      ),
    },
    {
      path: "/deck/:deckId/notes",
      element: (
        <Suspense fallback={LOADING_NOTES_ROOM}>
          <DeckNotesHost />
        </Suspense>
      ),
    },
    { path: DECKS_HOME, element: <Launcher fallback={LOADING_DECKS} /> },
    {
      path: DECK_PAGE_ROUTE,
      element: (
        <Suspense fallback={LOADING_DECK}>
          <DeckPage />
        </Suspense>
      ),
    },
  ],
  nav: [
    {
      label: "Decks",
      to: DECKS_HOME,
      match: (p) => p === DECKS_HOME || p.startsWith(`${DECKS_HOME}/`),
      // Under the Growth tab when there is one; a tab of its own when there is not.
      hidden: (ctx) => ctx.env?.features?.growth === true,
    },
  ],
  slotCards: {
    growth: () => [<Launcher key="deck-launcher" />],
    // Home's banner, above its tabs, while `firstRun.welcome` is on. Asked for
    // only once /env has answered true, so it never flashes and never loads for
    // a machine that was not started from the sample hub.
    // One banner at a time: the commercial's while `firstRun.welcome` is on; once it is
    // closed, the Prompt Poet's on the shipped Azure demo Space until it is closed.
    [HOME_BANNER_SLOT]: (ctx) => {
      const config = ctx.env?.config;
      if (config?.firstRunWelcome) {
        return [
          <Suspense key="first-run-banner" fallback={null}>
            <HomeBanner />
          </Suspense>,
        ];
      }
      if (config?.firstRunPoet && isUnconnectedSample(ctx.env)) {
        return [
          <Suspense key="first-run-poet-banner" fallback={null}>
            <PoetBanner />
          </Suspense>,
        ];
      }
      return [];
    },
  },
  // A deck is a room of its own: the player and its notes window take the screen.
  // A deck's PAGE (/decks/<id>) is not: it is read inside the shell like every other record.
  chromeless: (pathname) => pathname.startsWith(DECK_PLAY_PREFIX),
};
