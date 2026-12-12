// The viewer's bar, as a layout rule.
//
// The bar is three columns, `1fr auto 1fr`: Exit in the left one, the transport
// in the middle one, settings, fullscreen and the sound in the right one. The
// two outer columns share what the transport leaves, equally, so the
// transport's centre is the bar's centre at every width — not the centre of
// the space between two groups of different widths, which is where a
// space-between row puts it.
//
// One caveat the rule carries, and the reason the sizes live here rather than
// in DeckChromeViewer's styles: `1fr` is `minmax(auto, 1fr)`, so a column never
// gets narrower than its content. While each outer group fits in its half, the
// halves are equal and the centre is exact; a group wider than its half would
// take more and push the transport off the axis. The sizes below are what keep
// the phone's groups inside their halves, and `resolveViewerBar` is the grid's
// own arithmetic over them, so a test can hold the rule at a width jsdom
// cannot lay out.

/** The bar's grid. */
export const VIEWER_BAR_COLUMNS = "1fr auto 1fr";

/** Left and right padding of the bar (the bottom rides the home-bar inset). */
export function viewerBarInset(compact: boolean): number {
  return compact ? 8 : 24;
}

/** The gap between the columns, and between the controls inside a group. */
export function viewerBarGap(compact: boolean): number {
  return compact ? 4 : 12;
}

/** The phone's touch floor (Apple's 44px), for every icon control on the bar. */
export const TOUCH_TARGET = 44;
/** The phone's paging arrows: the most-pressed controls, a little wider. */
export const TOUCH_ARROW_WIDTH = 48;
/** The play ring's diameter (AudiobookTransport's default). */
export const RING_SIZE = 48;
/** The slide counter's box, phone and desktop. */
export function counterWidth(compact: boolean): number {
  return compact ? 48 : 60;
}

/**
 * The narrowest bar on which the narration notice (NarrationNotice) draws its
 * WIDE forms: its words on one line, and in Paging "Didn't play" beside Try
 * again. Narrower, every state takes the narrow form, one small box in the
 * sound's slot, so the right group stays inside its half and the transport on
 * the bar's centre.
 *
 * Derived from the bar as drawn, wider than a phone: the left group is Exit
 * (64), Paging's transport is the arrows and the counter (212), and the right
 * group is the gear (24), fullscreen (64) and the notice, 12 apart. The widest
 * wide form is Paging's failure, about 134px, so the right group is about 246
 * and the bar needs 2 x 246 + 212 + the gaps and insets: about 777px. Rounded
 * up to 784 for the spread of type between platforms. Tablet portrait (768)
 * is below it, on purpose: there the wide failure would push the transport.
 */
export const NOTICE_WIDE_MIN_WIDTH = 784;

/**
 * The narrow notice's box on a bar wider than a phone in Paging, where the row
 * is one small button tall (24) and the right half leaves the sound's slot
 * about 34px at the narrowest such bar (576). On a phone, and beside the ring,
 * the box is the touch square (TOUCH_TARGET) instead.
 */
export const NOTICE_NARROW_WIDTH = 32;
export const NOTICE_NARROW_HEIGHT = 24;

/**
 * Where the transport's centre lands, by the grid's own rules: the fr tracks
 * share the free space equally unless a column's content is wider than its
 * share, in which case that column is sized to its content and the other takes
 * the rest (the CSS Grid "find the size of an fr" step, for two tracks).
 */
export function resolveViewerBar({
  width,
  compact,
  left,
  middle,
  right,
}: {
  width: number;
  compact: boolean;
  left: number;
  middle: number;
  right: number;
}): { centre: number; leftColumn: number; rightColumn: number } {
  const inset = viewerBarInset(compact);
  const gap = viewerBarGap(compact);
  const free = Math.max(0, width - 2 * inset - 2 * gap - middle);
  let leftColumn = free / 2;
  let rightColumn = free / 2;
  if (left > leftColumn && left >= right) {
    leftColumn = left;
    rightColumn = Math.max(right, free - left);
  } else if (right > rightColumn) {
    rightColumn = right;
    leftColumn = Math.max(left, free - right);
  }
  return { centre: inset + leftColumn + gap + middle / 2, leftColumn, rightColumn };
}
