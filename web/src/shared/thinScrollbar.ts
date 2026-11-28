import { tokens } from "@fluentui/react-components";
import type { GriffelStyle } from "@fluentui/react-components";

// The one themed scrollbar. Spread it into the makeStyles block of anything
// that scrolls:
//
//   scrollArea: { overflowY: "auto", ...thinScrollbar },
//
// It was typed out three times, identically (PanelFrame, StatusMessage,
// TestHealth), and the board's lanes -- the fourth thing that scrolls -- had
// none at all.
//
// Two dialects, on purpose:
//   - `::-webkit-scrollbar` is what Chromium and Safari draw: 6px, a rounded
//     thumb in the neutral stroke, a transparent track.
//   - The standard `scrollbar-width` / `scrollbar-color`, from the same tokens,
//     for an engine that cannot read the first -- Firefox. They sit behind
//     `@supports not selector(::-webkit-scrollbar)` because Chromium 121+ reads
//     BOTH, and once the standard pair is set it ignores the pseudo-elements and
//     draws its own `thin` bar. The guard keeps one look per engine.
export const thinScrollbar = {
  "&::-webkit-scrollbar": { width: "6px", height: "6px" },
  "&::-webkit-scrollbar-track": { backgroundColor: "transparent" },
  "&::-webkit-scrollbar-thumb": {
    backgroundColor: tokens.colorNeutralStroke2,
    borderRadius: "3px",
  },
  "&::-webkit-scrollbar-thumb:hover": {
    backgroundColor: tokens.colorNeutralStroke1,
  },
  "@supports not selector(::-webkit-scrollbar)": {
    scrollbarWidth: "thin",
    scrollbarColor: `${tokens.colorNeutralStroke2} transparent`,
  },
} satisfies GriffelStyle;

// The other answer: no scrollbar at all, on everything inside the element it is
// spread into. Only for a surface nobody can scroll -- a still picture that
// takes no pointer events, such as the first-run banner's poster -- where a bar
// a child draws could never be used. Both dialects, for the same engines as
// above; `none` hides the bar whichever one an engine reads.
export const noScrollbarsInside = {
  "& *": { scrollbarWidth: "none" },
  "& *::-webkit-scrollbar": { display: "none" },
} satisfies GriffelStyle;
