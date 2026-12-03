"""The Dependabot notices workflow and its guard.

``.github/workflows/dependabot-notices.yml`` regenerates THIRD-PARTY-NOTICES.md on a
Dependabot pull request and commits it to the branch. Its safety is in two places, and
both are held here:

* the guard, ``Scripts/third_party_notices.py --guard OLD NEW``: the regenerated page may
  differ from the branch's only between the npm markers and between the pip markers --
  one row per case;
* the workflow's shape: the job that installs packages holds a read-only token, and the
  job that holds the write token never checks out or runs the pull request's code, runs
  the guard before it commits, and starts Verify after.

Run:  python3 -m pytest Tests/test_dependabot_notices.py
"""

import importlib.util
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location("third_party_notices", ROOT / "Scripts" / "third_party_notices.py")
tpn = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(tpn)

WORKFLOW = ROOT / ".github" / "workflows" / "dependabot-notices.yml"

PAGE = (
    "# Notices\n\nWritten by hand.\n\n"
    f"{tpn.BEGIN}\n\n| MIT | `react` | 19.0.0 |\n{tpn.END}\n\nMore by hand.\n\n"
    f"{tpn.PIP_BEGIN}\n\n| MIT | `fastapi` | 0.1.0 |\n{tpn.PIP_END}\n\nThe end.\n"
)


class TheGuard(unittest.TestCase):
    """One row per case: what may change, and what may not."""

    ROWS = [
        ("the same page", PAGE, None),
        ("the npm block rewritten", PAGE.replace("`react` | 19.0.0", "`react` | 19.1.0"), None),
        ("the pip block rewritten", PAGE.replace("`fastapi` | 0.1.0", "`fastapi` | 0.2.0"), None),
        (
            "both blocks rewritten, lines added inside them",
            PAGE.replace("`react` | 19.0.0 |\n", "`react` | 19.1.0 |\n| MIT | `clsx` | 2.1.1 |\n").replace(
                "0.1.0", "0.2.0"
            ),
            None,
        ),
        ("text by hand changed", PAGE.replace("Written by hand.", "Written by someone else."), "outside"),
        ("text after the blocks changed", PAGE.replace("The end.", "The end, and a link."), "outside"),
        ("a heading added between the blocks", PAGE.replace("More by hand.", "More by hand.\n\n## New"), "outside"),
        ("the npm markers taken out", PAGE.replace(tpn.BEGIN, ""), "markers"),
        ("the pip end marker doubled", PAGE.replace(tpn.PIP_END, tpn.PIP_END + "\n" + tpn.PIP_END), "markers"),
    ]

    def test_every_row(self):
        for case, new, want in self.ROWS:
            with self.subTest(case=case):
                why = tpn.generated_only(PAGE, new)
                if want is None:
                    self.assertIsNone(why)
                else:
                    self.assertIsNotNone(why)
                    self.assertIn(want, why)

    def test_a_branch_page_without_its_markers_is_refused(self):
        self.assertIn("on the branch", tpn.generated_only(PAGE.replace(tpn.PIP_BEGIN, ""), PAGE))

    def test_the_command_exits_by_the_guard(self):
        with tempfile.TemporaryDirectory() as tmp:
            old, ok, bad = Path(tmp, "old.md"), Path(tmp, "ok.md"), Path(tmp, "bad.md")
            old.write_text(PAGE, encoding="utf-8")
            ok.write_text(PAGE.replace("19.0.0", "19.1.0"), encoding="utf-8")
            bad.write_text(PAGE.replace("Written by hand.", "Changed."), encoding="utf-8")
            script = str(ROOT / "Scripts" / "third_party_notices.py")

            def guard(new):
                return subprocess.run(
                    [sys.executable, script, "--guard", str(old), str(new)], check=False, capture_output=True, text=True
                )

            good = guard(ok)
            self.assertEqual(good.returncode, 0, good.stdout)
            refused = guard(bad)
            self.assertEqual(refused.returncode, 1, refused.stdout)
            self.assertIn("outside its generated blocks", refused.stdout)

    def test_the_page_in_this_tree_passes_against_itself(self):
        text = (ROOT / "THIRD-PARTY-NOTICES.md").read_bytes().decode("utf-8")
        self.assertIsNone(tpn.generated_only(text, text))


class TheWorkflow(unittest.TestCase):
    """The workflow's shape: which job may write, and what it never touches."""

    @classmethod
    def setUpClass(cls):
        # Not skipped when PyYAML is missing: the agent's install brings it
        # (through uvicorn[standard]), and a shape check that quietly skipped
        # would hold nothing.
        import yaml

        cls.yaml = yaml
        cls.text = WORKFLOW.read_text(encoding="utf-8")
        cls.flow = yaml.safe_load(cls.text)
        cls.jobs = cls.flow["jobs"]

    def run_lines(self, job):
        return "\n".join(str(step.get("run", "")) for step in self.jobs[job]["steps"])

    def test_it_runs_on_dependency_files_and_grants_nothing_by_default(self):
        on = self.flow.get("on", self.flow.get(True))  # PyYAML reads a bare `on:` as True
        self.assertEqual(sorted(on["pull_request"]["paths"]), ["agent/requirements.txt", "web/package-lock.json"])
        self.assertEqual(self.flow["permissions"], {})

    def test_both_jobs_answer_only_to_dependabot(self):
        self.assertIn("dependabot[bot]", self.jobs["regenerate"]["if"])
        self.assertIn("github.actor == 'dependabot[bot]'", self.jobs["regenerate"]["if"])
        self.assertEqual(self.jobs["commit"]["needs"], "regenerate")
        # The write job is reached only through the gated one: no always(),
        # which would run it when the gate skipped regenerate.
        self.assertNotIn("always()", self.jobs["commit"]["if"])

    def test_the_job_that_installs_holds_a_read_only_token(self):
        self.assertEqual(self.jobs["regenerate"]["permissions"], {"contents": "read"})
        checkout = self.jobs["regenerate"]["steps"][0]
        self.assertIn("actions/checkout", checkout["uses"])
        self.assertFalse(checkout["with"]["persist-credentials"])
        self.assertIn('pip" install', self.run_lines("regenerate"))

    def test_the_job_that_writes_never_checks_out_the_pull_requests_code(self):
        self.assertEqual(self.jobs["commit"]["permissions"], {"contents": "write", "actions": "write"})
        checkouts = [s for s in self.jobs["commit"]["steps"] if "actions/checkout" in str(s.get("uses", ""))]
        self.assertEqual(len(checkouts), 1)
        self.assertEqual(checkouts[0]["with"]["ref"], "${{ github.event.pull_request.base.ref }}")
        commit_text = self.yaml.safe_dump(self.jobs["commit"])
        self.assertNotIn("${{ github.event.pull_request.head.sha }}\n", str(checkouts[0]))
        self.assertNotIn("pip install", commit_text)
        self.assertNotIn("--write", self.run_lines("commit").replace("--guard", ""))

    def test_the_write_job_guards_then_commits_one_file_then_starts_verify(self):
        lines = self.run_lines("commit")
        guard = lines.index("third_party_notices.py --guard")
        commit = lines.index('repos/$REPO/git/commits"')
        ref = lines.index("--method PATCH")
        verify = lines.index("gh workflow run verify.yml")
        self.assertLess(guard, commit)
        self.assertLess(commit, ref)
        self.assertLess(ref, verify)
        self.assertIn("'tree[][path]=THIRD-PARTY-NOTICES.md'", lines)

    def test_the_bytes_committed_are_the_bytes_the_guard_passed(self):
        # The page from the read-only job is untrusted: it is decoded once, the
        # guard reads that file, and the blob is made from that same file --
        # never from the job output again.
        lines = self.run_lines("commit")
        self.assertIn('--guard "$RUNNER_TEMP/old.md" "$RUNNER_TEMP/new.md"', lines)
        self.assertIn('base64 -w0 "$RUNNER_TEMP/new.md" > "$RUNNER_TEMP/new.b64"', lines)
        self.assertIn('-F content=@"$RUNNER_TEMP/new.b64"', lines)
        steps = self.jobs["commit"]["steps"]
        blob_steps = [s for s in steps if "git/blobs" in str(s.get("run", ""))]
        self.assertEqual(len(blob_steps), 1)
        self.assertNotIn("PAGE", blob_steps[0].get("env", {}))
        self.assertNotIn("$PAGE", blob_steps[0]["run"])

    def test_the_read_and_the_commit_are_pinned_to_the_head_commit(self):
        lines = self.run_lines("commit")
        self.assertIn('-f ref="$HEAD_SHA"', lines)
        self.assertIn('-f "parents[]=$HEAD_SHA"', lines)
        self.assertIn("-F force=false", lines)
        self.assertNotIn("contents/THIRD-PARTY-NOTICES.md?ref=", lines)
        self.assertNotIn("--method PUT", lines)

    def test_a_change_is_read_from_the_merge_base(self):
        # Three dots: what the pull request changed, not what main changed since.
        lines = self.run_lines("regenerate")
        self.assertEqual(lines.count('"$BASE_SHA...HEAD"'), 2)

    def test_nothing_from_the_event_or_a_job_is_pasted_into_a_script(self):
        # A branch name, a title or a job's output is text someone else chose:
        # it reaches a script through env, never as ${{ }} inside run:, so it
        # cannot become a command. No script holds an expression at all.
        for job in self.jobs.values():
            for step in job["steps"]:
                self.assertNotIn("${{", str(step.get("run", "")), step)


if __name__ == "__main__":
    unittest.main()
