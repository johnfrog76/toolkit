import { makeStyles, mergeClasses, tokens } from "@fluentui/react-components";
import type { CheckboxState, FluentProviderCustomStyleHooks } from "@fluentui/react-components";
import { MIXED_HOVER_TOKEN } from "./theme";

// A MIXED checkbox (some of a group checked), restyled where it is drawn and nowhere else
// (themeList.ts, "A MIXED CHECKBOX"). Fluent paints its border in colorCompoundBrandStroke, which
// an input's underline, a selected tab and a radio share, so the colour is moved on this one state
// rather than on the token. Fluent's Checkbox reads its colours from three custom properties it sets
// on the root; this sets two of them, at rest and on hover, and leaves pressed, the disabled state
// and the focus ring as Fluent draws them.
const INDICATOR_BORDER = "--fui-Checkbox__indicator--borderColor";
const INDICATOR_MARK = "--fui-Checkbox__indicator--color";
const MIXED_HOVER = `var(--${MIXED_HOVER_TOKEN})`;

const useMixedStyles = makeStyles({
  mixed: {
    [INDICATOR_BORDER]: tokens.colorCompoundBrandBackground,
    ":hover": {
      [INDICATOR_BORDER]: MIXED_HOVER,
      [INDICATOR_MARK]: MIXED_HOVER,
    },
  },
});

/** Fluent's custom style hook for a Checkbox: runs after the Checkbox's own styles and, as those
 *  do, writes the state's root class -- writing it is the hook's whole contract with Fluent. */
function useMixedCheckboxStyles(state: unknown): void {
  const styles = useMixedStyles();
  const s = state as CheckboxState;
  if (s.checked === "mixed" && !s.disabled) {
    // eslint-disable-next-line react-hooks/immutability
    s.root.className = mergeClasses(s.root.className, styles.mixed);
  }
}

/** What every FluentProvider in the shell passes as `customStyleHooks_unstable`. */
export const CUSTOM_STYLE_HOOKS: FluentProviderCustomStyleHooks = {
  useCheckboxStyles_unstable: useMixedCheckboxStyles,
};
