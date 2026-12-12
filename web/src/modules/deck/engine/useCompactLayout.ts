import { useEffect, useState } from "react";
import { NOTICE_WIDE_MIN_WIDTH } from "./viewerBarLayout";

// The mobile-first breakpoint scheme (the owner's): everything below 576px is the
// BASE — standard portrait phones, where the player stacks art above copy and
// the chrome grows thumb-sized targets. 576px and up (landscape phones,
// foldables, small tablets) keeps the authored side-by-side split; 768+ needs
// nothing extra today. One constant so the player and its chrome can't
// disagree about where "compact" begins.
export const COMPACT_MAX_WIDTH = 575;

const QUERY = `(max-width: ${COMPACT_MAX_WIDTH}px)`;

// Live matchMedia subscription — resize/rotate flips the layout without a
// reload (rotating a phone to landscape SHOULD restore the split view).
// Guarded for jsdom, where matchMedia doesn't exist: tests get `false`, the
// desktop layout every existing test asserts against.
function useMediaQuery(query: string): boolean {
  const [matches, setMatches] = useState(() => window.matchMedia?.(query).matches ?? false);

  useEffect(() => {
    const mql = window.matchMedia?.(query);
    if (!mql) return;
    const onChange = (e: MediaQueryListEvent) => setMatches(e.matches);
    mql.addEventListener("change", onChange);
    // Read again now the listener is on: a change between the first read
    // (render) and this subscription would otherwise go unseen.
    // React bails out when it is unchanged.
    setMatches(mql.matches); // eslint-disable-line react-hooks/set-state-in-effect
    return () => mql.removeEventListener("change", onChange);
  }, [query]);

  return matches;
}

export function useCompactLayout(): boolean {
  return useMediaQuery(QUERY);
}

/**
 * True below the width where the bar's narration notice draws its wide forms
 * (viewerBarLayout.ts, NOTICE_WIDE_MIN_WIDTH). A phone is always narrow.
 */
export function useNarrowBar(): boolean {
  return useMediaQuery(`(max-width: ${NOTICE_WIDE_MIN_WIDTH - 1}px)`);
}
