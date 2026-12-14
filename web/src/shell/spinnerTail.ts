import { makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import type { FluentProviderCustomStyleHooks, SpinnerState } from "@fluentui/react-components";

/** The token a primary Spinner's moving tail is drawn in. Fluent draws it in colorBrandStroke1,
 *  which misses 3:1 on the panel in several themes; the brand's foreground ink clears it in every
 *  one (`spinnerTail.test.tsx`). colorBrandStroke1 itself is left alone: Avatar, Divider, Tag and
 *  the theme picker read it too. */
export const SPINNER_TAIL_TOKEN = "colorBrandForeground1" as const;

const useStyles = makeStyles({
  // The tail's two arcs paint `currentcolor`, inherited from the spinner slot, so the slot's
  // colour is the tail's. The track is the slot's background and stays as Fluent draws it.
  // Fluent's own forced-colors rule already wins (its reset's media rules land in a bucket after
  // this atomic colour); it is stated again here as belt and braces, so the tail still turns
  // Highlight if Fluent's reset ever drops that rule.
  tail: {
    color: tokens[SPINNER_TAIL_TOKEN],
    "@media screen and (forced-colors: active)": { color: "Highlight" },
  },
});

function useSpinnerTailStyles(state: unknown): void {
  const s = state as SpinnerState;
  const styles = useStyles();
  if (s.appearance !== "primary" || !s.spinner) return;
  // A Fluent style hook's contract is to write the slot's className on the state it is handed,
  // as Fluent's own useSpinnerStyles_unstable does under the same disable. The tail goes first,
  // so a className a call site passes still wins over it.
  // eslint-disable-next-line react-hooks/immutability
  s.spinner.className = mergeClasses(styles.tail, s.spinner.className);
}

/** The shell's FluentProvider hooks: every primary Spinner under it, at every call site, draws
 *  its tail in SPINNER_TAIL_TOKEN. An inverted Spinner keeps Fluent's colours. */
export const shellStyleHooks: FluentProviderCustomStyleHooks = {
  useSpinnerStyles_unstable: useSpinnerTailStyles,
};
