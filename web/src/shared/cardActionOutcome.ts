/**
 * What happens after a card's action finishes: one polite sentence, and focus
 * somewhere a keyboard can carry on from.
 *
 * A card's menu (shared/CardActions) opens in a portal, and the act it starts
 * often ends with the card gone -- archived, deleted, moved to another lane --
 * so the element that had focus can vanish under it. The menu notes where the
 * act began (`beginCardAction`); the view that ran the act says how it ended
 * (`settleCardAction`). Between them:
 *
 *   - ONE live region for the whole app says the act in its own word, the
 *     word the vocabulary gives it (CardActions ROW `done`): "Archived",
 *     "Moved to In Progress", "Completed", "Deleted", "Copied". A failure says
 *     "Not <word>" and the reason. The view's own result line is then drawn
 *     silent (StatusMessage `silent`), so the act is said once.
 *   - Focus, when it has nowhere to be, lands on the card's own menu trigger
 *     if the card is still on screen (in another lane, too); else the next
 *     card in the same list, or the previous one if it was the last; else the
 *     list's heading. A failure does not move focus -- it only puts focus back
 *     on the trigger if it was lost.
 *
 * Focus is placed with a plain `.focus()`, never against Fluent: nothing is
 * done while a modal dialog is open (it restores focus itself as it closes),
 * and nothing is done while focus is on a real element. Only focus that fell to
 * the page body is caught -- for a few seconds after the act, because the card
 * leaves when the list re-reads, which is after the act's answer.
 *
 * Opening something (Open, Open on <tracker>) leaves the page or the list, and
 * is not noted: an action with no `done` word drops anything pending.
 */

/** The `...` trigger and a flat action button carry this; the menu's is "menu". */
export const TRIGGER_ATTR = "data-card-actions-trigger";
/** A card's box, where it is not an `<li>` (the board's card). */
export const ITEM_ATTR = "data-card-actions-item";
/** A list's box, where it is not a list panel, a group, a region or a section. */
export const SCOPE_ATTR = "data-card-actions-scope";
/** A list's heading, where it is not an `<h1>`-`<h6>` (a list panel's title). */
export const HEADING_ATTR = "data-card-actions-heading";
/** The one live region. */
export const ANNOUNCER_ATTR = "data-card-action-announcer";

const ITEM = `li, [${ITEM_ATTR}]`;
const SCOPE = `[${SCOPE_ATTR}], [data-panel-kind], [role="group"], [role="region"], section`;
const HEADING = `[${HEADING_ATTR}], h1, h2, h3, h4, h5, h6, [role="heading"]`;
const FOCUSABLE =
  'a[href], button:not([disabled]), input:not([disabled]), [tabindex]:not([tabindex="-1"])';
const MODAL = '[role="dialog"][aria-modal="true"], [role="alertdialog"]';

/** How long after the act a lost focus is still caught. */
export const KEEP_FOCUS_MS = 5000;

export interface PendingCardAction {
  trigger: HTMLElement;
  name: string | null;
  list: Element | null;
  index: number;
  scope: Element | null;
  done: string;
}

let pending: PendingCardAction | null = null;
let stopKeeping: ((unsaid?: boolean) => void) | null = null;

/** The one polite region, made once and kept: a region is only read when its text
 *  changes after it is in the page, so the menu makes it as it mounts. */
export function ensureAnnouncer(): HTMLElement | null {
  if (typeof document === "undefined") return null;
  let region = document.querySelector<HTMLElement>(`[${ANNOUNCER_ATTR}]`);
  if (!region) {
    region = document.createElement("div");
    region.setAttribute(ANNOUNCER_ATTR, "");
    region.setAttribute("aria-live", "polite");
    region.setAttribute("aria-atomic", "true");
    Object.assign(region.style, {
      position: "absolute",
      width: "1px",
      height: "1px",
      padding: "0",
      margin: "-1px",
      overflow: "hidden",
      clip: "rect(0, 0, 0, 0)",
      whiteSpace: "nowrap",
      border: "0",
    });
    document.body.appendChild(region);
  }
  return region;
}

let sayTimer = 0;

function say(text: string): void {
  const region = ensureAnnouncer();
  if (!region) return;
  // Emptied first, so the same words twice in a row are read twice.
  region.textContent = "";
  window.clearTimeout(sayTimer);
  sayTimer = window.setTimeout(() => {
    region.textContent = text;
  }, 50);
}

/** What the one live region says now ("" before anything was said). */
export function announced(): string {
  return document.querySelector(`[${ANNOUNCER_ATTR}]`)?.textContent ?? "";
}

/** "Moved to In Progress" -> "Not moved to In Progress". */
export function failedWords(done: string): string {
  return `Not ${done.charAt(0).toLowerCase()}${done.slice(1)}`;
}

/** The menu: an action with a `done` word was picked from `trigger`'s card. */
export function beginCardAction(trigger: HTMLElement, done: string): void {
  stopKeeping?.();
  ensureAnnouncer();
  const item = trigger.closest(ITEM);
  const list = item?.parentElement ?? null;
  const index = list && item ? Array.from(list.children).indexOf(item) : -1;
  pending = {
    trigger,
    name: trigger.getAttribute("aria-label"),
    list,
    index,
    scope: (list ?? trigger).closest(SCOPE),
    done,
  };
}

/** The act was abandoned (a confirm cancelled), or another kind of act began. */
export function dropCardAction(): void {
  pending = null;
}

/** Forget everything: nothing pending, nothing watched, nothing said. For a test's teardown. */
export function resetCardActionOutcome(): void {
  pending = null;
  stopKeeping?.(true);
  window.clearTimeout(sayTimer);
  const region = document.querySelector(`[${ANNOUNCER_ATTR}]`);
  if (region) region.textContent = "";
}

/** Whether an act from a card's menu is waiting for its answer. */
export function cardActionPending(): boolean {
  return pending !== null;
}

/**
 * The view: the act came back. Says it, and keeps focus somewhere. Returns true
 * when it was an act from a card's menu and has been said -- the view's own
 * result line is then drawn silent. False when nothing was pending: a drag, a
 * page button, a dialog opened some other way -- the view says it as before.
 */
export function settleCardAction(ok: boolean, reason?: string | null): boolean {
  const p = pending;
  pending = null;
  if (!p) return false;
  const words = ok ? p.done : reason ? `${failedWords(p.done)}. ${reason}` : failedWords(p.done);
  keep(p, ok, words);
  return true;
}

function modalOpen(): boolean {
  return document.querySelector(MODAL) !== null;
}

function focusLost(): boolean {
  const a = document.activeElement as HTMLElement | null;
  return !a || a === document.body || !a.isConnected;
}

function usable(el: HTMLElement | null | undefined): el is HTMLElement {
  return !!el && el.isConnected && !(el as HTMLButtonElement).disabled;
}

/** The card's own trigger: the same element, or -- when the card was drawn again
 *  elsewhere, in another lane -- the one trigger with the same name. */
function ownTrigger(p: PendingCardAction): HTMLElement | null {
  if (p.trigger.isConnected) return p.trigger;
  if (!p.name) return null;
  const same = Array.from(document.querySelectorAll<HTMLElement>(`[${TRIGGER_ATTR}]`)).filter(
    (el) => el.getAttribute("aria-label") === p.name,
  );
  return same.length === 1 ? same[0] : null;
}

function triggerIn(item: Element): HTMLElement | null {
  return (
    item.querySelector<HTMLElement>(`[${TRIGGER_ATTR}="menu"]`) ??
    item.querySelector<HTMLElement>(`[${TRIGGER_ATTR}]`) ??
    item.querySelector<HTMLElement>(FOCUSABLE)
  );
}

function neighbour(p: PendingCardAction): HTMLElement | null {
  if (!p.list?.isConnected || p.index < 0) return null;
  const items = Array.from(p.list.children).filter((c) => c.matches(ITEM));
  const next = items[p.index] ?? items[p.index - 1];
  return next ? triggerIn(next) : null;
}

function heading(p: PendingCardAction): HTMLElement | null {
  if (!p.scope?.isConnected) return null;
  const h = p.scope.querySelector<HTMLElement>(HEADING);
  if (h && !h.matches(FOCUSABLE) && !h.hasAttribute("tabindex")) h.setAttribute("tabindex", "-1");
  return h;
}

/** Where focus goes, by the three rules in order. */
export function focusTarget(p: PendingCardAction): HTMLElement | null {
  const own = ownTrigger(p);
  if (own) return own;
  return neighbour(p) ?? heading(p);
}

function keep(p: PendingCardAction, ok: boolean, words: string): void {
  let said = false;
  let observer: MutationObserver | null = null;
  let timer = 0;
  const stop = (unsaid = false) => {
    observer?.disconnect();
    window.clearTimeout(timer);
    if (stopKeeping === stop) stopKeeping = null;
    if (!said && !unsaid) {
      said = true;
      say(words);
    }
  };
  const tick = () => {
    if (modalOpen()) return;
    if (!said) {
      said = true;
      say(words);
    }
    if (!focusLost()) return;
    // A failure leaves the card where it was: focus only goes back to its trigger.
    const target = ok ? focusTarget(p) : ownTrigger(p);
    if (usable(target)) target.focus();
  };
  stopKeeping = stop;
  observer = new MutationObserver(tick);
  observer.observe(document.body, {
    childList: true,
    subtree: true,
    attributes: true,
    attributeFilter: ["disabled", "aria-modal"],
  });
  timer = window.setTimeout(() => stop(), KEEP_FOCUS_MS);
  window.setTimeout(tick, 0);
}
