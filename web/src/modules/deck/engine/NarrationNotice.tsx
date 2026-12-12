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
import { TOUCH_TARGET } from "./viewerBarLayout";

// The viewer's bar saying the deck cannot be heard, in the sound control's own
// slot (DeckChromeViewer draws one or the other, never both).
//
//   unconfigured -- "No audio": the deck has no voice on this host. Words, with
//     a tooltip for the context ("Audio is not configured"), which is also
//     their accessible name; focusable, as the house's InfoTip is, so a
//     keyboard reaches the tooltip. There is nothing to press.
//   failed -- "Didn't play" and Try again: a voice exists and this slide's was
//     refused. The slide waits on the press, which plays it again.
//
// Drawn plainly, in the bar's own text tones and a subtle button: neither state
// is an error in the product's sense (that tone is kept for losing the agent),
// and a red word on the bar would shout over the slide.
//
// It must not move the transport: the bar's outer columns are equal halves
// (viewerBarLayout.ts), and a wider right group pushes the middle off centre.
// So on a phone each state fits the sound button's one thumb-sized square --
// "No audio" on two lines, and the retry alone, its words on two lines -- and
// the failure's own words are the announcement's. Wider, they sit on one line.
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

export function NarrationNotice({
  status,
  failure,
  onRetry,
  compact,
}: {
  status: Exclude<NarrationStatus, "ok">;
  failure: string | null;
  onRetry: () => void;
  compact: boolean;
}) {
  // The phone's square, the sound button's footprint exactly.
  const square: CSSProperties = compact
    ? {
        width: `${TOUCH_TARGET}px`,
        minWidth: `${TOUCH_TARGET}px`,
        maxWidth: `${TOUCH_TARGET}px`,
        minHeight: `${TOUCH_TARGET}px`,
        whiteSpace: "normal",
        textAlign: "center",
      }
    : { whiteSpace: "nowrap" };

  if (status === "unconfigured") {
    return (
      <Tooltip content={AUDIO_NOT_CONFIGURED_LABEL} relationship="label">
        <span
          data-narration-status={status}
          role="img"
          tabIndex={0}
          style={{
            ...TEXT,
            ...square,
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
            cursor: "default",
          }}
        >
          {NO_AUDIO_LABEL}
        </span>
      </Tooltip>
    );
  }

  return (
    <span
      data-narration-status={status}
      data-reason={failure ?? undefined}
      style={{ display: "inline-flex", alignItems: "center", gap: "4px" }}
    >
      {!compact && (
        <span aria-hidden="true" style={{ ...TEXT, whiteSpace: "nowrap" }}>
          {AUDIO_FAILED_LABEL}
        </span>
      )}
      <Button
        size="small"
        appearance="subtle"
        onClick={onRetry}
        style={
          compact
            ? { ...square, ...TEXT, color: undefined, padding: 0 }
            : { minWidth: 0, paddingInline: tokens.spacingHorizontalS, whiteSpace: "nowrap" }
        }
      >
        {TRY_AGAIN_LABEL}
      </Button>
    </span>
  );
}
