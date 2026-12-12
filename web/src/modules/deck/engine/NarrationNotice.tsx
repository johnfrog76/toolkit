import { useEffect, useState, type CSSProperties } from "react";
import { Button, Tooltip, tokens } from "@fluentui/react-components";
import type { NarrationStatus } from "./useSlideNarration";
import {
  AUDIO_FAILED_ANNOUNCEMENT,
  AUDIO_FAILED_LABEL,
  AUDIO_NOT_CONFIGURED_LABEL,
  NO_AUDIO_LABEL,
  TRY_AGAIN_LABEL,
} from "./narrationConstants";
import { NOTICE_NARROW_HEIGHT, NOTICE_NARROW_WIDTH, TOUCH_TARGET } from "./viewerBarLayout";

// The viewer's bar saying the deck cannot be heard, in the sound control's own
// slot (DeckChromeViewer draws one or the other, never both).
//
//   unconfigured -- "No audio": the deck has no voice on this host. Words, with
//     a tooltip for the context ("Audio is not configured"), which is also
//     their accessible name; focusable, as the house's InfoTip is, so a
//     keyboard reaches the tooltip. There is nothing to press.
//   failed -- "Didn't play" and Try again: a voice exists and this slide's was
//     refused. The slide waits on the press, which plays it again. Beside the
//     play ring (Audiobook) the ring is that press, so the notice is the words
//     alone: one Try again on the bar, never two.
//
// Drawn plainly, in the bar's own text tones and a subtle button: neither state
// is an error in the product's sense (that tone is kept for losing the agent),
// and a red word on the bar would shout over the slide.
//
// It never moves the transport, at any width: the bar's outer columns are equal
// halves (viewerBarLayout.ts), and a wider right group pushes the middle off
// centre. So below NOTICE_WIDE_MIN_WIDTH every state is one small box in the
// sound's slot -- the touch square on a phone or beside the ring, one small
// row in Paging wider than a phone -- holding "No audio" on two lines, "Didn't
// play" on two lines beside the ring, or in Paging the retry alone, the
// failure's words left to the announcement. Wider, the words sit on one line.
//
// Announced through a status region that is always mounted while the bar has
// narration (StatusAnnouncer below), so a failure arriving later is read out
// politely and focus never moves. The region mounts EMPTY and takes its words
// a tick later: a region that mounts already holding them is not announced,
// and "No audio" is known at open. The failure's visible words are hidden from
// assistive tech, since the region says them; "No audio" keeps its own name,
// because it is a stop for the keyboard.

const SR_ONLY: CSSProperties = {
  position: "absolute",
  width: "1px",
  height: "1px",
  padding: 0,
  margin: "-1px",
  overflow: "hidden",
  clip: "rect(0, 0, 0, 0)",
  whiteSpace: "nowrap",
  border: 0,
};

const TEXT: CSSProperties = {
  fontSize: tokens.fontSizeBase200,
  lineHeight: tokens.lineHeightBase200,
  color: tokens.colorNeutralForeground2,
};

/** The words the status region holds for a state; empty while all is well. */
export function narrationAnnouncement(status: NarrationStatus): string {
  if (status === "unconfigured") return AUDIO_NOT_CONFIGURED_LABEL;
  if (status === "failed") return AUDIO_FAILED_ANNOUNCEMENT;
  return "";
}

/** The polite live region. Mounted with the bar, so a later change is heard. */
export function StatusAnnouncer({ status }: { status: NarrationStatus }) {
  const words = narrationAnnouncement(status);
  // Set a tick after the words change, never in the same commit as the
  // region's mount, so a state known at open is read out once.
  const [said, setSaid] = useState("");
  useEffect(() => {
    const id = setTimeout(() => setSaid(words), 0);
    return () => clearTimeout(id);
  }, [words]);
  return (
    <span role="status" aria-live="polite" style={SR_ONLY}>
      {said}
    </span>
  );
}

/** The boxes a notice can take, by where the bar is drawn. See NarrationNotice. */
function boxFor(narrow: boolean, compact: boolean, ring: boolean): CSSProperties | null {
  if (!narrow) return null;
  const box =
    compact || ring
      ? { w: TOUCH_TARGET, h: TOUCH_TARGET, small: false }
      : { w: NOTICE_NARROW_WIDTH, h: NOTICE_NARROW_HEIGHT, small: true };
  return {
    boxSizing: "border-box",
    width: `${box.w}px`,
    minWidth: `${box.w}px`,
    maxWidth: `${box.w}px`,
    height: `${box.h}px`,
    whiteSpace: "normal",
    textAlign: "center",
    // Two lines in a one-row box: the smallest step of the type ramp, set
    // tight, so the box stays one small button tall.
    ...(box.small ? { fontSize: tokens.fontSizeBase100, lineHeight: "12px" } : {}),
  };
}

export function NarrationNotice({
  status,
  failure,
  onRetry,
  compact,
  narrow,
  ring,
}: {
  status: Exclude<NarrationStatus, "ok">;
  failure: string | null;
  onRetry: () => void;
  /** The phone bar: thumb-sized controls. */
  compact: boolean;
  /** Below NOTICE_WIDE_MIN_WIDTH (always true on a phone): the narrow form. */
  narrow: boolean;
  /**
   * The play ring is on the bar (Audiobook). While failed it is the retry,
   * so the notice carries the words alone and never a second Try again.
   */
  ring: boolean;
}) {
  // Wide: one line, at the words' own width. Narrow: one fixed box, the
  // sound's slot -- the touch square on a phone or beside the ring (whose row
  // is that tall), one small row in Paging wider than a phone.
  const box = boxFor(narrow, compact, ring);
  const words: CSSProperties = {
    ...TEXT,
    ...(box ?? { whiteSpace: "nowrap" }),
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
  };

  if (status === "unconfigured") {
    return (
      <Tooltip content={AUDIO_NOT_CONFIGURED_LABEL} relationship="label">
        <span
          data-narration-status={status}
          role="img"
          tabIndex={0}
          // A little room inside the box, so a focus ring is not drawn
          // against the letters.
          style={{ ...words, paddingInline: "2px", cursor: "default" }}
        >
          {NO_AUDIO_LABEL}
        </span>
      </Tooltip>
    );
  }

  // Beside the ring: the words only, the ring being the retry.
  if (ring) {
    return (
      <span
        data-narration-status={status}
        data-reason={failure ?? undefined}
        aria-hidden="true"
        style={words}
      >
        {AUDIO_FAILED_LABEL}
      </span>
    );
  }

  const retry = (
    <Button
      size="small"
      appearance="subtle"
      onClick={onRetry}
      style={
        box
          ? // Inside the box, with room for its focus ring to clear the letters.
            { ...TEXT, ...box, color: undefined, padding: 0, paddingInline: "2px" }
          : { minWidth: 0, paddingInline: tokens.spacingHorizontalS, whiteSpace: "nowrap" }
      }
    >
      {TRY_AGAIN_LABEL}
    </Button>
  );
  return (
    <span
      data-narration-status={status}
      data-reason={failure ?? undefined}
      style={{ display: "inline-flex", alignItems: "center", gap: "4px" }}
    >
      {/* Narrow, the retry alone: its words are the announcement's. */}
      {!box && (
        <span aria-hidden="true" style={{ ...TEXT, whiteSpace: "nowrap" }}>
          {AUDIO_FAILED_LABEL}
        </span>
      )}
      {retry}
    </span>
  );
}
