# Reminders -- the file

The shape of one reminder, and how every reader reads it. The Organize add-on writes and reads these;
its document is [`docs/modules/organize.md`](../modules/organize.md). This file is about the FOLDER.

## Where

`<promptsRoot>/reminders/current/` for open reminders, `reminders/archive/` for done ones -- a hub-root
sibling of `growth/` and `manager/`, **never under an org**, and keyed by no slug: an org is an Azure
DevOps idea and a reminder has no work item, repo or board. The folder's name is the hub's to declare
(`hub.json` `folders.reminders`, default `reminders`; `tkConfig -Set folders.reminders=<name> -Hub`).
A hub that has never had a reminder has no folder, and that is not an error.

## One reminder, one file

```text
reminders/current/K7M2-review-sprint-goals.md
```

```markdown
# Review sprint goals

---

**Due:** 2026-09-24T14:00:00-07:00
**Source:** ado
**Ref:** 41
**Created:** 2026-09-23
```

| Part | Rule |
| --- | --- |
| The filename | `<ID>-<slug>.md`. The id is the short id a card with no work item gets -- four characters, at least one letter and one digit, uppercase, `consts.json` `regex.cardId` -- read by the ONE id rule, no type prefix. A file whose name carries no id is not a reminder |
| The H1 | the title. No H1: the filename stands in |
| `**Due:**` | `YYYY-MM-DD` (a floating local day, due at its end) or `YYYY-MM-DDTHH:mm:ss±HH:MM` (a moment: the writer's wall clock and the offset in force for it, so one instant on every machine). A line written before the offset existed, `YYYY-MM-DDTHH:MM`, still reads as local. Absent: no due date. `consts.json` `stamps.due`, pattern `regex.dueLine`; [Times, offsets and zones](#times-offsets-and-zones) |
| `**Source:**` | where it came from, a free tag -- `manual` by default. Shown as the row's tag, **never followed** |
| `**Ref:**` | an optional pointer inside that source (a card's id, a meeting date), free text. When the whole of it is the id of a card in the active Space, the reader resolves it to that card and the web links to it; anything else is shown as written ([the module's document](../modules/organize.md#a-ref-that-names-a-card)) |
| `**Created:**` | the day it was written |
| `**Closed:**` | written when it is archived, after the move, by the one shared stamp writer |

**Open versus done is the folder.** A snooze rewrites `**Due:**` and nothing else -- being pushed is not
a new reminder. The bytes are the card's: UTF-8 with no BOM, LF on create, the file's own ending on edit
(`Write-CardText`). A person may edit the file by hand; nothing positional depends on its lines.

## How it is read

**Nothing derived is stored.** The bucket -- overdue, today, upcoming -- and the words "Yesterday" or
"2:00 PM" are worked out at read time against the local clock; a file that stored them would be wrong by
morning. The bucket rule is implemented twice -- `Get-P20ReminderBucket` in `Scripts/Reminder-Rules.ps1` and
`reminder_bucket` in `agent/organize/reminders.py` -- and held from both halves by one table,
`Tests/fixtures/reminders/buckets.json`:

| Due | Bucket |
| --- | --- |
| none | upcoming |
| a date before today | overdue |
| today's date, no time | today -- a date is due at the END of its day |
| a later date | upcoming |
| a time whose minute has passed | overdue |
| a time later today, or this very minute | today |
| a time on a later day (midnight included) | upcoming |

A due with an offset is converted to the reader's clock first, and the table is applied to that wall clock
([Times, offsets and zones](#times-offsets-and-zones)).

## Times, offsets and zones

A reminder is due at the same moment on every machine that reads the hub.

**What is written.** Every writer of a timed due -- `NewReminder -Due`, `Reminders -Due`, `Reminders -Snooze` in
every form, and the standup's reminder through them -- writes `YYYY-MM-DDTHH:mm:ss±HH:MM`: the writer's
**local wall clock**, and the offset in force for that wall time on that date (`TimeZoneInfo.GetUtcOffset`).
Never `Z`, never UTC, and the wall clock is never shifted, so a reader that has not learned the offset still shows
the time that was typed. A date alone stays `YYYY-MM-DD`. `-Due` accepts what it always did (a date, a date and time
with `T` or a space, a snooze word) and the writer adds the offset; a value typed with its own offset
(`2026-12-24T09:00:00+05:30`, or `Z`) is accepted and stored canonically, the seconds added and `Z` written as `+00:00`. `tomorrow` and `nextweek` are 09:00 with
THAT day's offset; `1h` is an hour on the instant, so it stays an hour across a clock change.

**What is read** -- by both halves, one rule, `Tests/fixtures/reminders/buckets.json`:

- an offset (or `Z`) makes the due an INSTANT. It is converted to the reader's local time and the bucket table above
  is applied to the converted wall clock. A due whose converted time falls on another day buckets by that day;
- no offset: local, exactly as before. Every reminder written before the offset existed reads this way, and
  **still floats**: it is due at the same wall time in whatever zone reads it, until it is edited or snoozed;
- a date alone: a floating local day, unchanged;
- a malformed offset (`-8:00`, `+25:00`, minutes past 59) is not an instant: the line reads as the local `HH:MM`
  before it, never refused and never hidden. Seconds are optional on read and dropped for a local value;
- the ledger and `GET /api/reminders` **sort by the instant**; an offset-less due sorts as its local wall time and a
  date as the start of its day, so a hub read in one zone orders exactly as it did (an offset-less wall time in a clock-change hour sorts at the standard offset, the way the writer would have written it);
- what is DISPLAYED is the reader's clock, never the stored text: `Reminders` prints `YYYY-MM-DD HH:MM`, and the
  route serves `due` as `YYYY-MM-DD` or `YYYY-MM-DDTHH:MM` -- the shape it always had, so the web is unchanged. The
  Edit dialog sends `-Due` only when its local value changed, and an unchanged reminder keeps its stored line.

**Daylight saving.** A wall time that does not exist (the hour skipped in spring) and one that happens twice
(the hour repeated in autumn) both take the zone's **standard** offset -- what .NET's `GetUtcOffset` answers for an
invalid or ambiguous time. So `2026-03-08T02:30` in a US Pacific zone is written `-08:00`, which is 03:30 after
the change. Only the CLI writes, so only it has this rule; the agent holds the same instants by reading the
offset it finds. The fixture's `dst` and `dstSnooze` rows pin the writer in a zone built from fixed rules (never an
IANA name, which Windows PowerShell 5.1 has none of), and the `offsets` rows pin the reader of a gap-written and an
overlap-written line.

**Mixed versions.** A line written with an offset, read by a build from before it, gives `YYYY-MM-DDTHH:MM`, the
wall time as typed: that build's pattern stops before the seconds and never looks past them. The fixture keeps a
copy of that old PATTERN (`legacyDueLine`) and both suites assert what it reads from a new line; the code of the
earlier build itself was checked by hand, not run.

**The same moment is no change.** `Reminders <id> -Due <when>` compares instants before it writes: a line with no
offset that reads as the same local moment is left alone (`[=] Unchanged`, the file untouched), so a line is never
rewritten just to add an offset.

**A hand-written range.** A due someone wrote by hand as `**Due:** <date>T09:00-10:00`, meaning a range, reads as an
offset now when it has the shape of one (`-10:00`): the time before it is the wall clock and `-10:00` is the zone.
The rule does not guess intent; a range is better written in the title.

## Samples and fixtures

`samples/hub/reminders/current/` -- three, for a first run: one with a due date far enough out to read as
upcoming whenever it is copied, one with none, and `D1WK-welcome-to-your-first-day.md`, which ships with
none and is the one file `tkStart` edits after copying -- `**Due:** <today>`, a day, through
`Set-P20CardLine`, in the copy only. So it lands in Today on the day the hub is made. `Tests/fixtures/hub/reminders/current/` -- three plus a
file with no id, and deliberately no `archive/`.
