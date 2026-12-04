"""The Solitaire Agile add-on: the ceremonies, played alone, from the tracker.

M0 is one ceremony, the standup (``standup.py``); V1 adds triage (``triage.py``,
the open issues by milestone), and the Releases tab reads the tracker's
milestones with its own counts (``milestones.py``). Each is derived on every request from
what the Space's GitHub tracker says -- read at most once a minute
(``tracker.py``) -- and nothing is stored in the hub
(docs/modules/solitaire-agile.md, "What it owns"). ``api`` is what
``agent/app.py`` mounts; it is gated per request on the engineer-scoped
``features.solitaireAgile`` and answers 404 when that is off -- the status a
module that was never written would give.

The org chart (``org.py``) reads the hub's org file, and the releases read
(``releases.py``) runs the CLI's ``Releases -AsJson`` through the bridge -- the
Space's clone and cards, no tracker -- behind the same gate.

Every route but one is a READ. The CLI's ``Standup`` renders the same text from
the same two data files, and one fixture holds both halves to it. The one that
is not -- attending, in ``remind.py`` -- writes nothing itself either: it
re-arms the standup's Organize reminder by running Organize's own verbs through
the bridge.
"""

from . import (
    milestones,  # noqa: F401 -- registers GET /api/ritual/milestones (the Releases tab)
    org,  # noqa: F401 -- registers GET /api/ritual/org (the org chart, read from the hub's org file)
    releases,  # noqa: F401 -- registers GET /api/ritual/releases (what shipped, read by the CLI's Releases)
    remind,  # noqa: F401 -- registers the reminder's two routes on ``api``
    triage,  # noqa: F401  -- registers GET /api/ritual/triage on the same router (V1)
)
from .standup import api

__all__ = ["api"]
