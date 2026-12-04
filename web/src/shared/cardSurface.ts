import { tokens } from "@fluentui/react-components";

/** The house card surface: the card fill (glass where the theme is glass), the stroke and the corner a
 *  card item and a tile both stand on. One source, spread into a `makeStyles`
 *  block, so the two cannot drift: change it here and both follow. The border's
 *  width and style stay with each user (an item's is a layout token, a tile's is
 *  the thin stroke), because only the colour and the corner are the surface. */
export const cardSurface = {
  backgroundColor: tokens.colorNeutralBackgroundAlpha,
  borderTopColor: tokens.colorNeutralStroke1,
  borderRightColor: tokens.colorNeutralStroke1,
  borderBottomColor: tokens.colorNeutralStroke1,
  borderLeftColor: tokens.colorNeutralStroke1,
  borderRadius: tokens.borderRadiusSmall,
} as const;

/** The border's style and width on all four sides, as longhands (Griffel takes no
 *  `borderStyle` or `borderWidth` shorthand). Spread beside `cardSurface`. */
export function cardBorder(width: string) {
  return {
    borderTopStyle: "solid",
    borderRightStyle: "solid",
    borderBottomStyle: "solid",
    borderLeftStyle: "solid",
    borderTopWidth: width,
    borderRightWidth: width,
    borderBottomWidth: width,
    borderLeftWidth: width,
  } as const;
}
