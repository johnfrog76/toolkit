"""The quarter's training line: a Space states a requirement, the agent adds up the hours.

``spaces[].features.trainingHoursPerQuarter`` is a Space-scoped key like
``sprintAwareness``. Unset, ``GET /api/growth`` answers
``trainingQuarter: null`` and the page draws nothing -- off means absent. Set, it
answers ``{quarter, hours, required, daysLeft, planned, past}``:

  * a training counts on its END date (``due_date``), inside today's calendar quarter;
  * a training with no parseable date is not counted;
  * ``complete`` hours are banked, ``new`` and ``active`` hours are planned;
  * the quarter's first and last days are inside it, the days either side are not;
  * a ``complete`` training in growth/archive/ is banked too, once, and the page's list
    stays growth/current/;
  * ``past`` is the four quarters before today's, newest first, each with its banked hours and
    whether they meet the requirement as it stands now.

Run directly:  python3 Tests/test_growth_quarter.py
Under pytest:  python3 -m pytest Tests/
"""

import sys
import tempfile
import unittest
from datetime import date, timedelta
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))  # Tests/, for _skipguard and test_growth

from _skipguard import skip_module  # noqa: E402
from _tracker_cli import unreachable  # noqa: E402

try:
    from test_growth import _client

    from agent.core import config  # noqa: F401
    from agent.growth.growth import GrowthItem, space_training_hours, training_quarter
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")


def _training(due: str | None, hours: str | None, status: str = "complete") -> GrowthItem:
    return GrowthItem(
        filename=f"training-{due}.prompt.md",
        type="training",
        title="t",
        date=due or "",
        due_date=due,
        status=status,
        hours=hours,
    )


TODAY = date(2026, 8, 17)  # Q3 2026: 1 July - 30 September, 44 days left


class TrainingQuarterRule(unittest.TestCase):
    def test_no_requirement_is_none(self):
        self.assertIsNone(training_quarter([_training("2026-08-01", "4")], None, TODAY))
        self.assertIsNone(training_quarter([_training("2026-08-01", "4")], 0, TODAY))

    def test_the_answer_names_the_quarter_and_the_days_left(self):
        q = training_quarter([], 8, TODAY)
        self.assertEqual((q.quarter, q.hours, q.required, q.daysLeft, q.planned), ("Q3 2026", 0, 8, 44, 0))

    def test_hours_are_summed_only_inside_the_quarter(self):
        items = [
            _training("2026-07-10", "2"),
            _training("2026-09-01", "4"),
            _training("2026-06-30", "8"),  # Q2
            _training("2026-10-01", "8"),  # Q4
            _training("2025-08-10", "8"),  # a year ago
        ]
        q = training_quarter(items, 8, TODAY)
        self.assertEqual(q.hours, 6)

    def test_a_training_with_no_date_is_not_counted(self):
        q = training_quarter([_training(None, "8"), _training("2026-08-01", "3")], 8, TODAY)
        self.assertEqual(q.hours, 3)

    def test_the_quarters_first_and_last_days_are_inside_it(self):
        inside = training_quarter([_training("2026-07-01", "1"), _training("2026-09-30", "2")], 8, TODAY)
        self.assertEqual(inside.hours, 3)
        outside = training_quarter([_training("2026-06-30", "1"), _training("2026-10-01", "2")], 8, TODAY)
        self.assertEqual(outside.hours, 0)

    def test_the_boundary_is_the_calendar_quarter_not_the_fiscal_year(self):
        q1 = training_quarter([_training("2026-03-31", "5")], 8, date(2026, 1, 2))
        self.assertEqual((q1.quarter, q1.hours, q1.daysLeft), ("Q1 2026", 5, 88))
        q4 = training_quarter([_training("2026-12-31", "5")], 8, date(2026, 12, 31))
        self.assertEqual((q4.quarter, q4.hours, q4.daysLeft), ("Q4 2026", 5, 0))

    def test_only_complete_trainings_are_banked_the_rest_are_planned(self):
        items = [
            _training("2026-08-01", "6", "complete"),
            _training("2026-09-15", "4", "new"),
            _training("2026-09-20", "1.5", "active"),
        ]
        q = training_quarter(items, 8, TODAY)
        self.assertEqual((q.hours, q.planned), (6, 5.5))

    def test_hours_text_is_read_for_its_number(self):
        q = training_quarter(
            [_training("2026-08-01", "2.5 hours"), _training("2026-08-02", "TBA"), _training("2026-08-03", None)],
            8,
            TODAY,
        )
        self.assertEqual(q.hours, 2.5)

    def test_goals_and_talks_are_not_training(self):
        goal = GrowthItem(
            filename="goal-x.prompt.md",
            type="goal",
            title="g",
            date="",
            due_date="2026-08-01",
            status="complete",
            hours="9",
        )
        self.assertEqual(training_quarter([goal], 8, TODAY).hours, 0)


def _item(due: str | None, hours: str | None, status: str, type_: str = "training", name: str | None = None):
    return GrowthItem(
        filename=name or f"{type_}-{due}-{status}.prompt.md",
        type=type_,
        title="t",
        date=due or "",
        due_date=due,
        status=status,
        hours=hours,
    )


class ArchivedTrainingRule(unittest.TestCase):
    """Each negative row has a banked, in-quarter archived training beside it, so a reader
    that ignores the archive fails every row, and one that counts too much fails it too."""

    def _banked(self):
        return _item("2026-08-01", "3", "complete", name="banked.prompt.md")

    def _quarter(self, *archived, items=()):
        return training_quarter(list(items), 8, TODAY, [self._banked(), *archived])

    def test_complete_in_archive_this_quarter_is_banked(self):
        q = training_quarter([], 8, TODAY, [_item("2026-08-01", "3", "complete")])
        self.assertEqual((q.hours, q.planned), (3, 0))

    def test_complete_in_archive_past_quarter_is_not_counted(self):
        self.assertEqual(self._quarter(_item("2026-06-30", "5", "complete")).hours, 3)

    def test_complete_in_archive_with_no_date_is_not_counted(self):
        q = self._quarter(_item(None, "5", "complete"), _item("TBA", "5", "complete", name="b.prompt.md"))
        self.assertEqual(q.hours, 3)

    def test_not_complete_in_archive_is_neither_banked_nor_planned(self):
        q = self._quarter(_item("2026-08-01", "5", "active"), _item("2026-08-02", "2", "new"))
        self.assertEqual((q.hours, q.planned), (3, 0))

    def test_same_filename_in_both_folders_counts_once(self):
        both = _item("2026-08-01", "3", "complete", name="same.prompt.md")
        q = self._quarter(both.model_copy(), items=[both])
        self.assertEqual(q.hours, 6)  # banked 3 + same 3, once

    def test_current_wins_when_the_archive_copy_differs(self):
        cur = _item("2026-08-01", "3", "active", name="same.prompt.md")
        arc = _item("2026-08-01", "3", "complete", name="same.prompt.md")
        q = training_quarter([cur], 8, TODAY, [arc])
        self.assertEqual((q.hours, q.planned), (0, 3))

    def test_archived_goal_or_presentation_is_not_counted(self):
        archived = [_item("2026-08-01", "9", "complete", "goal"), _item("2026-08-02", "9", "complete", "presentation")]
        self.assertEqual(self._quarter(*archived).hours, 3)

    def test_no_archive_answers_as_current_alone(self):
        items = [_training("2026-08-01", "4")]
        a = training_quarter(items, 8, TODAY)
        self.assertEqual(training_quarter(items, 8, TODAY, []), a)
        self.assertEqual(training_quarter(items, 8, TODAY, None), a)
        self.assertEqual(a.hours, 4)


class PastQuarterRule(unittest.TestCase):
    def test_the_four_quarters_before_today_newest_first(self):
        rows = [
            (date(2026, 1, 1), ["Q4 2025", "Q3 2025", "Q2 2025", "Q1 2025"]),
            (date(2026, 3, 31), ["Q4 2025", "Q3 2025", "Q2 2025", "Q1 2025"]),
            (date(2026, 4, 1), ["Q1 2026", "Q4 2025", "Q3 2025", "Q2 2025"]),
            (TODAY, ["Q2 2026", "Q1 2026", "Q4 2025", "Q3 2025"]),
            (date(2026, 12, 31), ["Q3 2026", "Q2 2026", "Q1 2026", "Q4 2025"]),
        ]
        for today, expected in rows:
            with self.subTest(today=today):
                self.assertEqual([p.quarter for p in training_quarter([], 8, today).past], expected)

    def test_no_trainings_is_zero_hours_and_not_met(self):
        past = training_quarter([], 8, TODAY).past
        self.assertEqual([(p.hours, p.met) for p in past], [(0, False)] * 4)

    def test_met_at_exactly_the_requirement_and_above_it(self):
        items = [_training("2026-05-01", "8"), _training("2026-02-01", "9"), _training("2025-11-01", "7.5")]
        past = training_quarter(items, 8, TODAY).past
        self.assertEqual([(p.hours, p.met) for p in past], [(8, True), (9, True), (7.5, False), (0, False)])

    def test_met_judges_the_hours_as_shown_not_the_float_sum(self):
        for parts, required in ((("1.4", "3.3", "3.3"), 8), (("0.2", "0.7", "0.1"), 1)):
            with self.subTest(parts=parts):
                items = [_training(f"2026-05-0{n}", h) for n, h in enumerate(parts, 1)]
                first = training_quarter(items, required, TODAY).past[0]
                self.assertEqual((first.hours, first.met), (required, True))

    def test_a_quarters_first_and_last_days_are_inside_it(self):
        items = [
            _training("2026-04-01", "1"),
            _training("2026-06-30", "2"),
            _training("2026-03-31", "4"),
            _training("2025-07-01", "16"),
            _training("2025-06-30", "32"),  # a fifth quarter back
        ]
        past = training_quarter(items, 8, TODAY).past
        self.assertEqual([p.hours for p in past], [3, 4, 0, 16])

    def test_banked_from_the_archive_once(self):
        both = _item("2026-05-01", "3", "complete", name="same.prompt.md")
        archived = [both.model_copy(), _item("2026-05-02", "2", "complete", name="old.prompt.md")]
        self.assertEqual(training_quarter([both], 8, TODAY, archived).past[0].hours, 5)

    def test_an_incomplete_past_training_is_not_counted(self):
        items = [_training("2026-05-01", "8", "new"), _training("2026-05-02", "8", "active")]
        q = training_quarter(items, 8, TODAY, [_item("2026-05-03", "8", "active")])
        self.assertEqual((q.past[0].hours, q.past[0].met, q.planned), (0, False, 0))


class TrainingQuarterRoute(unittest.TestCase):
    """GET /api/growth over a scratch hub, the requirement set on the active Space."""

    def _hub(self, dates_and_hours: list[tuple[str, str, str]]) -> Path:
        hub = Path(self._tmp.name)
        folder = hub / "growth" / "current"
        folder.mkdir(parents=True)
        for n, (due, hours, status) in enumerate(dates_and_hours):
            (folder / f"training-{due}-t{n}.prompt.md").write_text(
                f"# Training Artifact\n\n## Title\n\nT{n}\n\n## Date(s)\n\n{due}\n\n## Hours\n\n{hours}\n\n"
                f"## Status\n\n{status}\n",
                encoding="utf-8",
            )
        return hub

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self._cleanup = []

    def tearDown(self):
        for p in reversed(self._cleanup):
            p.stop()
        self._tmp.cleanup()

    def _client(self, hub: Path, features: dict | None):
        space = {"slug": "test", "status": "local", "promptsFolder": "test"}
        if features is not None:
            space["features"] = features
        client, patches, tmp = _client(hub, extra_default={"spaces": [space]})
        self._cleanup += patches
        self._cleanup_tmp = tmp
        self.addCleanup(tmp.cleanup)
        return client

    def _archive(self, hub: Path, due: str, hours: str, status: str, name: str = "x") -> None:
        folder = hub / "growth" / "archive"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"training-{due}-{name}.prompt.md").write_text(
            f"# Training Artifact\n\n## Title\n\nA\n\n## Date(s)\n\n{due}\n\n## Hours\n\n{hours}\n\n"
            f"## Status\n\n{status}\n",
            encoding="utf-8",
        )

    def test_the_archive_feeds_the_quarter_and_not_the_list(self):
        today = date.today().isoformat()
        hub = self._hub([(today, "4", "Complete")])
        self._archive(hub, today, "3", "Complete")
        body = self._client(hub, {"trainingHoursPerQuarter": 8}).get("/api/growth").json()
        self.assertEqual(body["trainingQuarter"]["hours"], 7)
        self.assertEqual(len(body["items"]), 1)
        self.assertTrue(all(i["title"] != "A" for i in body["items"]))

    def test_an_archived_filename_is_not_served_by_the_detail_route(self):
        today = date.today().isoformat()
        hub = self._hub([(today, "4", "Complete")])
        self._archive(hub, today, "3", "Complete", name="gone")
        client = self._client(hub, {"trainingHoursPerQuarter": 8})
        self.assertEqual(client.get(f"/api/growth/training-{today}-gone.prompt.md").status_code, 404)

    def test_the_archive_is_not_read_without_a_requirement(self):
        today = date.today().isoformat()
        hub = self._hub([(today, "4", "Complete")])
        self._archive(hub, today, "3", "Complete")
        client = self._client(hub, None)
        with mock.patch("agent.growth.growth.growth_archive_dir", side_effect=AssertionError("archive read")):
            body = client.get("/api/growth").json()
        self.assertIsNone(body["trainingQuarter"])

    def test_a_missing_archive_is_current_alone(self):
        hub = self._hub([(date.today().isoformat(), "4", "Complete")])
        q = self._client(hub, {"trainingHoursPerQuarter": 8}).get("/api/growth").json()["trainingQuarter"]
        self.assertEqual(q["hours"], 4)

    def test_no_requirement_answers_null(self):
        hub = self._hub([(date.today().isoformat(), "4", "Complete")])
        body = self._client(hub, None).get("/api/growth").json()
        self.assertIsNone(body["trainingQuarter"])
        self.assertEqual(len(body["items"]), 1)

    def test_a_requirement_answers_the_quarter(self):
        today = date.today()
        year_ago = today - timedelta(days=366)
        hub = self._hub(
            [
                (today.isoformat(), "4", "Complete"),
                (year_ago.isoformat(), "8", "Complete"),
            ]
        )
        q = self._client(hub, {"trainingHoursPerQuarter": 8}).get("/api/growth").json()["trainingQuarter"]
        self.assertEqual((q["hours"], q["required"]), (4, 8))
        self.assertEqual(q["quarter"], f"Q{(today.month - 1) // 3 + 1} {today.year}")
        self.assertEqual(len(q["past"]), 4)
        self.assertEqual(set(q["past"][0]), {"quarter", "hours", "met"})
        # 366 days back is four quarters back or more, never one of the newest three.
        self.assertEqual([p["hours"] for p in q["past"][:3]], [0, 0, 0])
        self.assertGreaterEqual(q["daysLeft"], 0)
        self.assertLessEqual(q["daysLeft"], 92)

    def test_the_route_answers_each_past_quarter(self):
        start = date.today().replace(day=1)
        start = start.replace(month=(start.month - 1) // 3 * 3 + 1)
        labels, ends = [], []
        for _ in range(4):
            end = start - timedelta(days=1)
            ends.append(end.isoformat())
            start = date(end.year, (end.month - 1) // 3 * 3 + 1, 1)
            labels.append(f"Q{(end.month - 1) // 3 + 1} {end.year}")
        hub = self._hub([(ends[0], "8", "Complete"), (ends[2], "3", "Complete")])
        self._archive(hub, ends[3], "9", "Complete")
        q = self._client(hub, {"trainingHoursPerQuarter": 8}).get("/api/growth").json()["trainingQuarter"]
        self.assertEqual(
            q["past"],
            [
                {"quarter": label, "hours": hours, "met": met}
                for label, hours, met in zip(labels, (8, 0, 3, 9), (True, False, False, True))
            ],
        )

    def test_a_requirement_that_is_not_a_positive_whole_number_is_no_requirement(self):
        hub = self._hub([(date.today().isoformat(), "4", "Complete")])
        for bad in (0, -3, True, "eight", None):
            with self.subTest(bad=bad):
                body = self._client(hub, {"trainingHoursPerQuarter": bad}).get("/api/growth").json()
                self.assertIsNone(body["trainingQuarter"])

    @unreachable("az")
    def test_the_number_does_not_leak_into_the_features_flags(self):
        # A Space states the number; the merged features map /env serves is flags only.
        hub = self._hub([])
        client = self._client(hub, {"trainingHoursPerQuarter": 8, "sprintAwareness": True})
        features = client.get("/api/env").json()["features"]
        self.assertNotIn("trainingHoursPerQuarter", features)
        self.assertIs(features["sprintAwareness"], True)
        self.assertEqual(space_training_hours(), 8)


if __name__ == "__main__":
    unittest.main()
