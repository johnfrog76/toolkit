import type { FaceId } from "../../shared/refinedFaces";
import type { OrgPosition, OrgSeat } from "./api.solitaireAgile";
import { isOwnerPosition, isPool, layoutChart, positionFaces, seatFace } from "./orgChart";

// Triage's seats, apart from their drawing (design "Triage as a deck", the spec
// for the board half): one target per position of the org chart in use, in the
// tree's order, then the builder pool last. Each says what it routes to -- the
// address `Route -Seat` takes, Staff's dot form -- or why it cannot take a card.
// Pure, so the page test reads the rule the page draws.

/** The most targets that get a key: 1 to 6. A seventh or later has no cap and no key. */
export const SEAT_KEYS = 6;

/** The builder pool's first line, and its second: the size it routes to unasked. */
export const POOL_TITLE = "Builder pool";
export const POOL_LINE = "Sonnet by default";

/** Line two of a seat nobody sits in. */
export const VACANT_LINE = "Vacant";

/** The reasons a seat cannot take a card, said the house whyNot way. */
export const WHY_VACANT = "No one sits here yet. Staff it on the Org tab.";
export const WHY_PERSON =
  "Route can't assign a person yet: the org keeps a name, not a GitHub login.";
/** With no Space named, the sentences say "this Space" rather than leave a gap. */
export const whyNoSpaceSeat = (space: string): string =>
  space
    ? `No seat of this position serves ${space}. Staff one on the Org tab.`
    : "No seat of this position serves this Space. Staff one on the Org tab.";
export const noSpaceSeatLine = (space: string): string =>
  space ? `No seat in ${space}` : "No seat in this Space";

/** The pool's three answers (design, "What each drop does"): each a worker label
 *  on the repo, the last with the deep-water label too. The first is the default. */
export interface PoolChoice {
  /** The worker label `Route -Size` writes. */
  size: string;
  /** The button's words. */
  label: string;
  deepWater: boolean;
}
export const POOL_CHOICES: readonly PoolChoice[] = [
  { size: "sonnet", label: "Sonnet", deepWater: false },
  { size: "opus", label: "Opus", deepWater: false },
  { size: "fable", label: "Fable · deep water", deepWater: true },
];
/** The name a pool route is said with in the status line. */
export const poolChoiceName = (choice: PoolChoice): string =>
  choice.deepWater ? "Fable, deep water" : choice.label;

/** Why a pool answer cannot be sent: the repo has no worker label for it. */
export const whyNoWorkerLabel = (choice: PoolChoice): string =>
  `No worker label on this repo routes to ${choice.size}.`;

/** Words an initial skips: "VP of engineering" is VE. */
const SMALL_WORDS = new Set(["of", "the", "and", "a", "an", "for"]);

/** Two letters for a name or a title: the first letters of its first two words, the
 *  small words skipped ("Design lead" DL, "VP of engineering" VE, "Builder pool" BP,
 *  "Example User" EU); one word gives its first two letters ("Owner" OW). */
export function initialsOf(words: string): string {
  const all = words.trim().split(/\s+/).filter(Boolean);
  const big = all.filter((w) => !SMALL_WORDS.has(w.toLowerCase()));
  const use = big.length > 0 ? big : all;
  if (use.length === 0) return "";
  const letters =
    use.length === 1
      ? Array.from(use[0]).slice(0, 2)
      : [Array.from(use[0])[0], Array.from(use[1])[0]];
  return letters.join("").toUpperCase();
}

export interface SeatTarget {
  kind: "seat";
  /** The position's id: the target's key in the page. */
  id: string;
  /** Line one: the position's title. */
  title: string;
  /** Line two: who or what sits there -- a person, a model's name, its Space after it. */
  who: string;
  face: FaceId;
  /** The disc's two letters: the person's, on a seat a person holds; else the title's. */
  initials: string;
  /** `<position>.<seat>`, the address `Route -Seat` takes; "" when it cannot take a card. */
  address: string;
  /** Why it cannot take a card; "" when it can. */
  whyNot: string;
  /** What the role takes on, shown while a card is over the seat and said at rest
   *  (seatHint); "" when there is none. */
  hint: string;
}

export interface PoolTarget {
  kind: "pool";
  id: string;
  title: string;
  who: string;
  face: FaceId;
  initials: string;
  /** The pool's hint, by the same rule as a seat's (seatHint). */
  hint: string;
}

export type Target = SeatTarget | PoolTarget;

/** The face the pool shows when the tree has no pool position: the builders'. */
const BUILDER_POSITION: OrgPosition = {
  id: "builder",
  title: POOL_TITLE,
  prompt: null,
  reportsTo: "",
  defaultModel: null,
  recommend: [],
  level: 4,
  seats: [],
  promptTitle: null,
  promptRef: null,
  promptDescription: null,
  defaultModelName: null,
};

/** Text as a reader compares it: trimmed, spaces folded, case aside. */
const plain = (text: string | null | undefined): string =>
  (text ?? "").trim().replace(/\s+/g, " ").toLowerCase();

/** Whether `words` stand as whole words in `line` (both already plain). */
function saysAsWords(line: string, words: string): boolean {
  const escaped = words.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(^|[^\\p{L}\\p{N}])${escaped}($|[^\\p{L}\\p{N}])`, "u").test(line);
}

/**
 * A seat's hint, one rule for every target (design "Triage as a deck", "Seat
 * hints"): the role file's description, else the position's defaultModel line,
 * else none. A defaultModel line the seat's second line already says -- the line,
 * or its model's name, as whole words in it, case and spaces aside -- is not
 * drawn, so the words are not shown twice. Nothing is invented.
 */
export function seatHint(position: OrgPosition, line2: string): string {
  const description = position.promptDescription?.trim() ?? "";
  if (description) return description;
  const line = position.defaultModel?.trim() ?? "";
  if (!line) return "";
  const shown = plain(line2);
  const said = [plain(line), plain(position.defaultModelName)].filter(Boolean);
  return said.some((s) => saysAsWords(shown, s)) ? "" : line;
}

/** The seat a position shows: its one seat; where it has several, the one whose
 *  `space` is the active Space (the first, if the file gives more than one);
 *  null where it has several and none serves the Space. */
export function shownSeat(position: OrgPosition, space: string): number | null {
  if (position.seats.length === 1) return 0;
  const i = position.seats.findIndex((s) => !!space && s.space === space);
  return i >= 0 ? i : null;
}

/** Who sits in a seat, as line two says it. */
function seatWho(seat: OrgSeat): string {
  if (seat.state === "vacant") return VACANT_LINE;
  const who = seat.person ?? seat.modelName ?? seat.model ?? VACANT_LINE;
  return [who, seat.space ?? ""].filter(Boolean).join(" · ");
}

/** Why a seat cannot take a card: vacant, or a person's other than the owner's. */
function seatWhyNot(position: OrgPosition, seat: OrgSeat): string {
  if (isOwnerPosition(position)) return "";
  if (seat.state === "vacant" || (!seat.model && !seat.person)) return WHY_VACANT;
  if (!seat.model && seat.person) return WHY_PERSON;
  return "";
}

/**
 * Every target, in the order the keys number them: the tree's positions that
 * have seats, in tree order, then the builder pool. A pool of the tree is drawn
 * once, last, as the builder pool; with none in the tree the pool is still
 * there, because its answers are the repo's worker labels, not a seat.
 */
export function seatTargets(positions: OrgPosition[], space: string): Target[] {
  const order = new Map(layoutChart(positions).offices.map((o) => [o.position.id, o.order]));
  const seats: Target[] = [];
  for (const position of positions) {
    if (isPool(position)) continue;
    const at = shownSeat(position, space);
    if (at === null) {
      // No seat serves the Space, but the role is still the role: its hint is said.
      const who = noSpaceSeatLine(space);
      seats.push({
        kind: "seat",
        id: position.id,
        title: position.title,
        who,
        face: seatFace(position, 0, order.get(position.id) ?? 0),
        initials: initialsOf(position.title),
        address: "",
        whyNot: whyNoSpaceSeat(space),
        hint: seatHint(position, who),
      });
      continue;
    }
    const seat = position.seats[at];
    const whyNot = seatWhyNot(position, seat);
    const who = seatWho(seat);
    seats.push({
      kind: "seat",
      id: position.id,
      title: position.title,
      who,
      face: seatFace(position, at, order.get(position.id) ?? 0),
      // A person's seat draws the person's letters; any other, its title's.
      initials: initialsOf(seat.person?.trim() ? seat.person : position.title),
      address: whyNot ? "" : `${position.id}.${seat.id}`,
      whyNot,
      hint: seatHint(position, who),
    });
  }
  const pool = positions.find(isPool) ?? BUILDER_POSITION;
  seats.push({
    kind: "pool",
    id: pool.id,
    title: POOL_TITLE,
    who: POOL_LINE,
    face: positionFaces(pool, order.get(pool.id) ?? 0)[0],
    initials: initialsOf(POOL_TITLE),
    hint: seatHint(pool, POOL_LINE),
  });
  return seats;
}

/** The key that picks the target at `index`, "" past the sixth. */
export const targetKey = (index: number): string => (index < SEAT_KEYS ? String(index + 1) : "");
