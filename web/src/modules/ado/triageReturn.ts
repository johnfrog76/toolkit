// What Triage routed, for the Backlog list's "back from Triage" line. Held in
// this module's memory and nowhere else: it lives as long as the page does, so
// nothing of it survives a reload, and nothing is written.
//
// Triage notes each issue a Route answer wrote (noteRouted). The Backlog list,
// when it mounts, peeks at the issues routed since it last looked
// (routedSinceSeen) -- a pure read, safe to call twice -- and then marks them
// seen (markSeen), which says whether there was anything to see, once. So a
// list opened again later does not repeat the line, and a list opened after
// more routing shows only what is new.

let unseen: number[] = [];

/** Triage wrote a Route answer on issue `n`. An issue routed twice counts once. */
export function noteRouted(n: number): void {
  if (!unseen.includes(n)) unseen = [...unseen, n];
}

/** The issues routed since the Backlog list last looked, in the order they were routed. */
export function routedSinceSeen(): number[] {
  return unseen;
}

/** The Backlog list has looked: true when there was something to see, and only the first time. */
export function markSeen(): boolean {
  const had = unseen.length > 0;
  unseen = [];
  return had;
}
