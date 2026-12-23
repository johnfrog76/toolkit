import { Tooltip, makeStyles, mergeClasses, tokens, useId } from "@fluentui/react-components";
import { LockClosedFilled } from "@fluentui/react-icons";
import { RefinedPortrait } from "../../shared/refinedFaces";
import type { FaceId } from "../../shared/refinedFaces";
import { portraitChoices } from "./orgChart";

// A seat's portrait question, asked in a dialog of its own over the seat dialog
// (docs/modules/solitaire-agile.md, "The web UI"), for any seat that takes one: one radio group, drawn as a grid of
// uniform picture tiles, the seat's own default first. A tile carries no caption:
// its name is in a Fluent Tooltip, shown on hover and on keyboard focus, and is
// the radio's accessible name. Hover, the selected tile and keyboard focus share
// one outline. A portrait another seat already reserves is offered as taken: its
// picture faded with a lock over a corner, the tooltip (and the name) saying who
// holds it; the radio stays focusable so the arrow keys and the pointer still
// reach it and its tooltip, but choosing it does nothing (aria-disabled).
// The radios are the browser's own, so the arrow keys move the choice and Tab
// enters and leaves the group as one stop; each is hidden behind its tile.

const TILE = "60px";

const useStyles = makeStyles({
  group: { display: "flex", flexDirection: "column", rowGap: tokens.spacingVerticalXS },
  // One gap, between rows and between columns alike.
  // 0.5rem of room on the left, so the 2px outline 2px off a tile (4px in all) is
  // not clipped at the form's left edge. The dialog's content scrolls and clips
  // what overflows it, so the first row and the last get more than those 4px
  // above and below as well, room for the outline and for a lock badge 4px above
  // a tile.
  grid: {
    display: "grid",
    gridTemplateColumns: `repeat(auto-fill, ${TILE})`,
    gap: tokens.spacingHorizontalS,
    paddingTop: tokens.spacingVerticalS,
    paddingBottom: tokens.spacingVerticalS,
    paddingLeft: "0.5rem",
    // A reserved 4px on the right (Fluent's spacingHorizontalXS) that draws
    // nothing: it stops a row of tiles from filling the last pixels, so the right
    // column's outline (4px out) and its lock badge (4px past the corner) always
    // have room at any width.
    paddingRight: tokens.spacingHorizontalXS,
  },
  choice: {
    position: "relative",
    display: "block",
    width: TILE,
    height: TILE,
    cursor: "pointer",
    // Hover draws the same outline as the selected tile and keyboard focus.
    ":hover > span": {
      outlineStyle: "solid",
      outlineWidth: "2px",
      outlineColor: tokens.colorBrandStroke1,
      outlineOffset: "2px",
    },
  },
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
      outlineColor: tokens.colorBrandStroke1,
      outlineOffset: "2px",
    },
  },
  tile: {
    position: "relative",
    display: "block",
    width: TILE,
    height: TILE,
    boxSizing: "border-box",
    padding: "3px",
    borderRadius: tokens.borderRadiusMedium,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke2}`,
    backgroundColor: tokens.colorNeutralBackground1,
  },
  // The chosen tile keeps the shared outline at rest: a shape, not a colour alone.
  selected: {
    outlineStyle: "solid",
    outlineWidth: "2px",
    outlineColor: tokens.colorBrandStroke1,
    outlineOffset: "2px",
  },
  // While the dialog writes: the tiles drawn as the disabled controls they are.
  disabledTile: { opacity: 0.55 },
  noPointer: {
    cursor: "not-allowed",
    ":hover > span": { outlineStyle: "none" },
  },
  picture: {
    width: "100%",
    height: "100%",
    display: "block",
    borderRadius: tokens.borderRadiusSmall,
  },
  // The words a locked tile's radio is described by: read, never drawn.
  srOnly: {
    position: "absolute",
    width: "1px",
    height: "1px",
    overflow: "hidden",
    clipPath: "inset(50%)",
    whiteSpace: "nowrap",
  },
  // A taken tile: the picture faded and a lock over a corner, so it does not rest on colour.
  takenPicture: { opacity: 0.4 },
  lock: {
    position: "absolute",
    right: "-4px",
    top: "-4px",
    width: "18px",
    height: "18px",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    borderRadius: tokens.borderRadiusCircular,
    backgroundColor: tokens.colorNeutralBackground1,
    border: `${tokens.strokeWidthThin} solid ${tokens.colorNeutralStroke1}`,
    color: tokens.colorNeutralForeground1,
    fontSize: "11px",
  },
});

/** The words for a portrait another seat holds, which a locked tile's tooltip shows. */
export const takenWords = (holder: string): string => `In use by ${holder}`;

export function PortraitPicker({
  address,
  value,
  defaultFace,
  taken = {},
  defaultHolder,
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
  /** The seat that reserves this seat's own default face, for an executive seat's Default tile: locked while another seat holds it. */
  defaultHolder?: string;
  onChange: (value: string) => void;
  disabled?: boolean;
}) {
  const styles = useStyles();
  const name = useId("org-portrait");
  return (
    <div className={styles.group}>
      <div
        role="radiogroup"
        // The group's name is implied on screen; a screen reader still hears it.
        aria-label="Portrait"
        className={styles.grid}
        data-testid="org-seat-portrait"
        data-seat={address}
      >
        {portraitChoices(defaultFace).map((c) => {
          const checked = c.value === value;
          // Reserved by another seat: offered as taken, unless it is this seat's own choice already.
          const holder = checked ? undefined : c.value ? taken[c.value] : defaultHolder;
          const descId = `${name}-${c.value || "default"}-in-use`;
          return (
            <Tooltip
              key={c.value || "default"}
              content={holder ? takenWords(holder) : c.label}
              relationship="inaccessible"
              positioning="below"
              withArrow
            >
              <label
                className={mergeClasses(styles.choice, (disabled || holder) && styles.noPointer)}
                data-disabled={disabled || holder ? "true" : undefined}
                data-taken={holder ? "true" : undefined}
                data-testid={`org-portrait-${c.value || "default"}`}
              >
                <input
                  type="radio"
                  name={name}
                  value={c.value}
                  checked={checked}
                  // While the dialog writes, every tile is disabled. A taken one stays
                  // focusable, so its tooltip is reached, but choosing it does nothing.
                  disabled={disabled}
                  aria-disabled={holder ? true : undefined}
                  // The name is the portrait's; who holds a locked one is its description.
                  aria-label={c.label}
                  aria-describedby={holder ? descId : undefined}
                  onChange={() => {
                    if (!holder) onChange(c.value);
                  }}
                  onKeyDown={(e) => {
                    if (e.key === "Enter" && !holder) {
                      e.preventDefault();
                      onChange(c.value);
                    }
                  }}
                  className={styles.input}
                />
                <span
                  className={mergeClasses(
                    styles.tile,
                    checked && styles.selected,
                    disabled && styles.disabledTile,
                  )}
                >
                  <RefinedPortrait
                    face={c.face}
                    className={mergeClasses(styles.picture, holder && styles.takenPicture)}
                  />
                  {holder ? (
                    <span className={styles.lock} data-portrait-lock="" aria-hidden="true">
                      <LockClosedFilled />
                    </span>
                  ) : null}
                </span>
                {holder ? (
                  <span id={descId} className={styles.srOnly}>
                    {takenWords(holder)}
                  </span>
                ) : null}
              </label>
            </Tooltip>
          );
        })}
      </div>
    </div>
  );
}
