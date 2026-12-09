import type { ComponentProps } from "react";
import { Link } from "@fluentui/react-components";

/**
 * A link inside a line of text: a sentence, a tip, a help or hint line.
 * Fluent's `Link` drawn `inline`, so it is underlined at rest -- colour alone
 * cannot carry the difference from the words around it once the link colour
 * is dark enough to clear AA on the page (WCAG 1.4.1, Use of Color).
 *
 * A link that stands on its own as a control -- navigation, a title, a chip,
 * a row in a list -- stays a plain `Link`, underlined on hover only.
 * `TextLink.test.tsx` holds both, and holds every file that draws a plain one.
 */
export function TextLink(props: ComponentProps<typeof Link>) {
  return <Link {...props} inline />;
}
