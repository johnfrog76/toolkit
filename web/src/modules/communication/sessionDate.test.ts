import { formatSessionDate, meetingTitle } from "./sessionDate";

// A session's date and title, formatted in one place for the row, the pages
// and the confirm that names the meeting.
describe("a session's date and title", () => {
  it("reads the date as a local date: weekday, month and day", () => {
    expect(formatSessionDate("2026-12-04")).toBe("Friday, December 4");
  });

  it("names the series, else the 1:1, then the date", () => {
    expect(meetingTitle("", "2026-12-04")).toBe("1:1 — Friday, December 4");
    expect(meetingTitle(undefined, "2026-12-04")).toBe("1:1 — Friday, December 4");
    expect(meetingTitle("client-weekly", "2026-12-04")).toBe("client-weekly — Friday, December 4");
  });

  it("with no date is the series alone, with no separator", () => {
    expect(meetingTitle("", "")).toBe("1:1");
    expect(meetingTitle(null, "")).toBe("1:1");
    expect(meetingTitle("client-weekly", "")).toBe("client-weekly");
  });
});
