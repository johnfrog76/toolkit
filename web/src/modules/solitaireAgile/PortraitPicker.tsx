import { Label, makeStyles, mergeClasses, tokens, useId } from "@fluentui/react-components";
import { RefinedPortrait } from "../../shared/refinedFaces";
import type { FaceId } from "../../shared/refinedFaces";
import { portraitChoices } from "./orgChart";

// A seat's portrait question in the seat dialog (docs/modules/solitaire-agile.md,
// "The web UI"), for any seat that takes one: one radio group, drawn as a grid of
// small portraits, each with its name under it, the seat's own default first. A
// portrait another seat already reserves is offered as taken: not choosable, its
// picture faded, "Taken: <seat>" under its name at full ink, drawn plainly. The radios are the browser's own, so the arrow keys move the
// choice and Tab enters and leaves the group as one stop; each is hidden behind
// its tile, and the tile shows the choice and the focus.

const useStyles = makeStyles({
  group: { display: "flex", flexDirection: "column", rowGap: tokens.spacingVerticalXS },
  grid: {
    display: "grid",
    gridTemplateColumns: "repeat(auto-fill, minmax(76px, 1fr))",
    gap: tokens.spacingHorizontalS,
  },
  choice: { position: "relative", display: "block", cursor: "pointer" },
  // The radio itself: still there for the keyboard and a screen reader, drawn by its tile.
  input: {
    position: "absolute",
    opacity: 0,
    width: "1px",
    height: "1px",
    margin: 0,
    ":focus-visible + span": {
      outlineStyle: "solid",
      outlineWidth: "2px",
      outlineColor: tokens.colorStrokeFocus2,
      outlineOffset: "2px",
    },
  },
  tile: {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    rowGap: tokens.spacingVerticalXXS,
    padding: tokens.spacingHorizontalXS,
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
    backgroundColor: tokens.colorNeutralBackground1,
    ":hover": { backgroundColor: tokens.colorNeutralBackground1Hover },
  },
  selected: {
    border: `${tokens.strokeWidthThicker} solid ${tokens.colorCompoundBrandStroke}`,
    backgroundColor: tokens.colorBrandBackground2,
    ":hover": { backgroundColor: tokens.colorBrandBackground2Hover },
  },
  // While the dialog writes: the tiles drawn as the disabled controls they are.
  disabledTile: {
    cursor: "not-allowed",
    opacity: 0.55,
    ":hover": { backgroundColor: tokens.colorNeutralBackground1 },
  },
  disabledChoice: { cursor: "not-allowed" },
  picture: {
    width: "56px",
    height: "58px",
    display: "block",
    borderRadius: tokens.borderRadiusMedium,
  },
  // A taken tile: the picture faded, the words at full ink -- the same size and
  // colour as every name, so they read; no tile-wide fade, no error tone.
  takenTile: {
    cursor: "not-allowed",
    ":hover": { backgroundColor: tokens.colorNeutralBackground1 },
  },
  takenPicture: { opacity: 0.4 },
  holder: {
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground1,
    textAlign: "center",
  },
  name: {
    fontSize: tokens.fontSizeBase200,
    lineHeight: tokens.lineHeightBase200,
    color: tokens.colorNeutralForeground1,
    textAlign: "center",
  },
});

/** A taken tile's caption, and its radio's description: the word and the seat. */
export const takenWords = (holder: string): string => `Taken: ${holder}`;

export function PortraitPicker({
  address,
  value,
  defaultFace,
  taken = {},
  onChange,
  disabled = false,
}: {
  /** The seat it edits, <position>.<seat>: what the group's test id names. */
  address: string;
  /** The seat's chosen portrait's id, "" for its default. */
  value: string;
  /** The face the seat draws with no portrait: the default choice draws it. */
  defaultFace: FaceId;
  /** Portraits another seat already reserves, each by that seat's title: offered, not choosable. */
  taken?: Record<string, string>;
  onChange: (value: string) => void;
  disabled?: boolean;
}) {
  const styles = useStyles();
  const labelId = useId("org-portrait-label");
  const name = useId("org-portrait");
  return (
    <div className={styles.group}>
      <Label id={labelId}>Portrait</Label>
      <div
        role="radiogroup"
        aria-labelledby={labelId}
        className={styles.grid}
        data-testid="org-seat-portrait"
        data-seat={address}
      >
        {portraitChoices(defaultFace).map((c) => {
          const checked = c.value === value;
          // Reserved by another seat: offered as taken, unless it is this seat's own choice already.
          const holder = !checked && c.value ? taken[c.value] : undefined;
          const off = disabled || Boolean(holder);
          const holderId = `${name}-${c.value || "default"}-holder`;
          const nameId = `${name}-${c.value || "default"}-name`;
          return (
            <label
              key={c.value || "default"}
              className={mergeClasses(styles.choice, off && styles.disabledChoice)}
              data-disabled={off ? "true" : undefined}
              data-taken={holder ? "true" : undefined}
              data-testid={`org-portrait-${c.value || "default"}`}
            >
              <input
                type="radio"
                name={name}
                value={c.value}
                checked={checked}
                disabled={off}
                aria-labelledby={nameId}
                aria-describedby={holder ? holderId : undefined}
                onChange={() => onChange(c.value)}
                className={styles.input}
              />
              <span
                className={mergeClasses(
                  styles.tile,
                  checked && styles.selected,
                  disabled && styles.disabledTile,
                  holder && !disabled && styles.takenTile,
                )}
              >
                <RefinedPortrait
                  face={c.face}
                  className={mergeClasses(styles.picture, holder && styles.takenPicture)}
                />
                <span id={nameId} className={styles.name} data-portrait-name="">
                  {c.label}
                </span>
                {holder ? (
                  <span id={holderId} className={styles.holder} data-portrait-holder="">
                    {takenWords(holder)}
                  </span>
                ) : null}
              </span>
            </label>
          );
        })}
      </div>
    </div>
  );
}
