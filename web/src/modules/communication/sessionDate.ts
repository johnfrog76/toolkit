/**
 * How a session's date reads, and the title it makes: one place for both.
 *
 * The Meetings panel, the read view and the session page each name a session
 * by its series and its date, and the confirm that closes one asks about it by
 * the same title. Formatted in one place, the row, the page and the question
 * cannot drift apart.
 */

/** An ISO date (yyyy-mm-dd) as the weekday, month and day: read as a local date, never as UTC. */
export function formatSessionDate(iso: string): string {
  const [year, month, day] = iso.split("-").map(Number);
  return new Date(year, month - 1, day).toLocaleDateString("en-US", {
    weekday: "long",
    month: "long",
    day: "numeric",
  });
}

/** What a meeting is called: its series (the 1:1 when there is none), then its
 *  date. With no date it is the series alone, with no separator. */
export function meetingTitle(series: string | null | undefined, iso: string): string {
  const name = series || "1:1";
  return iso ? `${name} — ${formatSessionDate(iso)}` : name;
}
