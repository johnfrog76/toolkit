// Narration constants — the voice roster, the storage key, and the exact words
// the UI uses to explain an unavailable voice.
//
// These were literals in three places (DeckChrome's picker, PresenterNotes'
// picker, Wasteland's bakedVoices), which is how the two windows drifted apart in
// the first place: a voice id typo'd in one list, or one surface saying "not
// baked" while the other said nothing, is invisible until someone plays a deck.
// Naming them once makes disagreement a type error instead of a silent bug.
//
// The ids are Azure neural voice names and are load-bearing beyond display: they
// are sent to /api/narrate AND they appear in baked filenames
// (<slideId>-<voiceId>.mp3). Renaming one orphans every baked asset for it, so
// treat this list as a published contract, not a preference.

/** A selectable narration voice: stable id + short display name. */
export interface NarrationVoice {
  id: string;
  name: string;
}

/**
 * The curated voice shortlist, shared by every host. Must stay a subset of the
 * backend's ALLOWED_NARRATE_VOICES; the Wasteland re-exports it rather than
 * keeping a parallel copy.
 */
export const NARRATION_VOICES: readonly NarrationVoice[] = [
  { id: "en-US-JennyNeural", name: "Jenny" },
  { id: "en-US-BrianNeural", name: "Brian" },
] as const;

/** Fallback voice when nothing valid is remembered. */
export const DEFAULT_VOICE_ID = "en-US-JennyNeural";

/** localStorage key for the presenter's remembered voice choice. */
export const VOICE_STORAGE_KEY = "toolkit-narration-voice";

/**
 * localStorage key for a generated deck's mute: "1" muted, absent or
 * "0" not. Per browser; read before the first slide plays.
 */
export const NARRATION_MUTED_STORAGE_KEY = "toolkit-narration-muted";

/**
 * localStorage key for a listed deck's mode choice: "1" Audiobook, absent or
 * "0" Paging. Per browser, so a viewer who chose Audiobook opens the next deck
 * the same way.
 */
export const DECK_AUDIOBOOK_STORAGE_KEY = "toolkit-deck-audiobook";

/** The mute button's tooltip, by state. Its accessible name stays MUTE_NARRATION_LABEL. */
export const MUTE_NARRATION_LABEL = "Mute narration";
export const UNMUTE_NARRATION_LABEL = "Unmute narration";

// ── Control copy ─────────────────────────────────────────────────────────────
// Kept here so both pickers explain an unavailable voice the same way. The
// distinction matters: a voice is "not baked" (this deck lacks its audio) which
// is different from narration being absent entirely.

/** Suffix on a picker option for a voice this deck wasn't fully baked in. */
export const VOICE_NOT_BAKED_SUFFIX = "— not baked";

/** Title/tooltip when no voice can narrate this deck on this host. */
export const NO_NARRATION_TITLE = "No narration available for this deck";

/** Title/tooltip for the voice picker when narration is available. */
export const VOICE_PICKER_TITLE = "Narration voice";

// Control labels, named rather than inlined so the two bars and the viewer's
// settings sheet can't drift into saying slightly different things about the
// same switch. The sheet's mode words (Paging, Audiobook) live with the
// sheet's form, ../SettingsForm.tsx.
export const NARRATION_SWITCH_LABEL = "Narration";
export const SETTINGS_LABEL = "Settings";
/** The viewer's sheet: its title, and its close button's label. */
export const VOICE_SHEET_TITLE = "Voice";
export const CLOSE_VOICE_SHEET_LABEL = "Close voice controls";
export const EXIT_DECK_LABEL = "Exit deck";
export const OPEN_NOTES_LABEL = "Open speaker notes";

// The bar's narration state, drawn where the sound control sits when the deck
// cannot be heard (useSlideNarration's NarrationStatus). Short on purpose: the
// phone bar gives the sound control one thumb-sized slot and no more.

/** The deck has no voice on this host: no recorded clip and no browser voice. */
export const NO_AUDIO_LABEL = "No audio";
/**
 * The context behind "No audio": its tooltip, its accessible name, and what the
 * bar announces for it.
 */
export const AUDIO_NOT_CONFIGURED_LABEL = "Audio is not configured";
/** A voice exists and this slide's would not play. Not drawn on a phone bar. */
export const AUDIO_FAILED_LABEL = "Didn't play";
/** What the bar announces for a failure, on every width. */
export const AUDIO_FAILED_ANNOUNCEMENT = "Narration didn't play";
/** The retry beside it: plays the slide again, from the press. */
export const TRY_AGAIN_LABEL = "Try again";

/** Label for a voice option, marking the uncovered ones inline. */
export function voiceOptionLabel(name: string, available: boolean): string {
  return available ? name : `${name} ${VOICE_NOT_BAKED_SUFFIX}`;
}
