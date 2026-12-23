"""A gh stand-in's answer for the two reads of a repository's milestones.

The agent reads a repository's milestones (``repos/<repo>/milestones``) and then
the issues that have one (``repos/<repo>/issues``, pull requests marked), so a
stub answers by the path in the argv. ``answer`` takes milestone rows in gh's own
shape and, unless it is given the issues, makes one issue a counted unit of each
row's ``open_issues`` and ``closed_issues``.
"""

import json


def issues_from(rows):
    """One issue per count a milestone row states: gh's issues answer, no pull requests."""
    out = []
    n = 1000
    for r in rows:
        for state, key in (("open", "open_issues"), ("closed", "closed_issues")):
            for _ in range(int(r.get(key) or 0)):
                n += 1
                out.append({"number": n, "state": state, "milestone": {"number": r["number"]}})
    return out


def answer(argv, rows, issues=None):
    """The stdout gh would print for ``argv``: the issues for an issues path, else the rows."""
    if any(str(a).endswith("/issues") for a in argv):
        return json.dumps(issues_from(rows) if issues is None else issues)
    return json.dumps(rows)
