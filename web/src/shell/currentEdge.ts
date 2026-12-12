import { makeStyles, tokens } from "@fluentui/react-components";

const useStyles = makeStyles({
  // A primary button already carries a 1px transparent border in every state, so
  // colouring it moves nothing. The stroke tokens are the ones every dark theme
  // holds at 3:1 on its page (themeList.test.ts, "the brand stroke in a dark theme").
  // Each pseudo key must be written exactly as Fluent writes it (the pressed one is
  // ":hover:active,:active:focus-visible"): mergeClasses drops Fluent's rule only for
  // an identical key, and otherwise which of the two wins is the stylesheet's order.
  edge: {
    borderTopColor: tokens.colorCompoundBrandStroke,
    borderRightColor: tokens.colorCompoundBrandStroke,
    borderBottomColor: tokens.colorCompoundBrandStroke,
    borderLeftColor: tokens.colorCompoundBrandStroke,
    ":hover": {
      borderTopColor: tokens.colorCompoundBrandStrokeHover,
      borderRightColor: tokens.colorCompoundBrandStrokeHover,
      borderBottomColor: tokens.colorCompoundBrandStrokeHover,
      borderLeftColor: tokens.colorCompoundBrandStrokeHover,
    },
    ":hover:active,:active:focus-visible": {
      borderTopColor: tokens.colorCompoundBrandStrokePressed,
      borderRightColor: tokens.colorCompoundBrandStrokePressed,
      borderBottomColor: tokens.colorCompoundBrandStrokePressed,
      borderLeftColor: tokens.colorCompoundBrandStrokePressed,
    },
  },
});

/** The class the current page's tab and the Space pill wear -- only while they
 *  are the current page: the brand stroke as the 1px border they already have, so
 *  the state has an edge of its own and not the fill alone. */
export function useCurrentEdgeClass(): string {
  return useStyles().edge;
}
