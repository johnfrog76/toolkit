"""Configuration and hub-path resolution.

Two jobs, and the second is the reason this file exists:

1. Load ``config.default.json`` + ``config.local.json`` with exactly the merge
   semantics the CLI uses (``Merge-SpacePatch`` in ``utilities.psm1``).
2. Resolve the **hub** -- the prompt store -- from ``promptsRoot`` in that
   config, never from the shape of the repository this code happens to sit in.

The package this was carved from resolved the hub as the parent folder of the
toolkit directory, which silently required the toolkit to live *inside* the
prompt store. It does not have to, and here it does not: the hub is wherever
``promptsRoot`` says, the per-org subfolder is ``spaces[].promptsFolder``, and a
``PROMPTS_ROOT`` environment variable remains only as an explicit override.

When ``promptsRoot`` is unset or points at a folder that is not there, nothing
raises: ``hub_root()`` returns a path that does not exist, ``/env`` says so in
words, and every read route degrades to empty.

The hub may also declare **its own orgs**. ``<promptsRoot>/hub.json`` is
optional, belongs to the engineer's data rather than to the tool, and is read
after ``config.default.json`` and before ``config.local.json`` -- see
``read_hub_manifest`` for the rules and docs/CONFIGURATION.md for the reasoning. A
private org therefore never has to be written into the committed file.
"""

import fnmatch
import json
import os
import re
import shutil
import unicodedata
from pathlib import Path
from typing import Any

from . import log_writer
from .consts import (
    consts,
    docs_readme,
    docs_root,
    env_active_space,
    env_features,
    folder_archive,
    folder_backlog,
    folder_current,
    gh_read_limit_all_issues,
    gh_read_limit_labels,
    gh_read_limit_open_issues,
    org_presets_folder,
    renamed_spaces,
    space_scoped_features,
)

# agent/core/config.py -> agent/core -> agent -> repo root
CORE_DIR = Path(__file__).resolve().parent
AGENT_DIR = CORE_DIR.parent
REPO_ROOT = AGENT_DIR.parent
# The org presets the toolkit ships (docs/hub/org.md, "Org presets"): starting
# trees read from the package, never copied into a hub.
ORG_PRESETS_DIR = REPO_ROOT / org_presets_folder()

DEFAULT_CONFIG_PATH = REPO_ROOT / "config.default.json"
LOCAL_CONFIG_PATH = REPO_ROOT / "config.local.json"

# The agent's on-disk cache is capped by one rule (core/disk_cache.py, prune_seen
# and prune_folder): a record or file unseen for this many days goes, and past
# this many records the oldest-unseen go first. It covers the rows cache (one
# record per blob sha) and the standup's dress cache (one file per dressed reply).
AGENT_CACHE_MAX_RECORDS = 3000
AGENT_CACHE_MAX_AGE_DAYS = 30

# The shipped agentic prompts: the package's ``agentic/`` folder, each prompt a
# ``<name>.prompt.md``, and the index of which way of working each belongs to.
# The CLI's Scripts/Resolve-AgenticPrompt.ps1 names the same folder; the agent
# reads it for pr-suggest (ado/pr_comments.py) and the Studio's Prompts card
# (studio/prompts.py).
AGENTIC_DIR = REPO_ROOT / "agentic"
AGENTIC_INDEX = AGENTIC_DIR / "prompts.json"
PROMPT_SUFFIX = ".prompt.md"

# The module-private copy of the billing script: a path
# relative to the agent's own tree, not to the hub.
BILLING_SCRIPT = AGENT_DIR / "ado" / "Get-WeeklyBilling.ps1"

# The hub's distance from its remote -- ahead, and behind after a fetch -- read
# by the CLI half's script, so every git call it makes goes through
# Invoke-P20TrackerRead (core/hub_sync.py says why).
HUB_SYNC_SCRIPT = REPO_ROOT / "Scripts" / "Get-HubSyncState.ps1"

# Stand-in for "no hub configured". Deliberately a path that cannot exist, so
# every `.exists()` guard already in the read routes does the right thing
# without a second code path.
UNCONFIGURED_HUB = Path("/nonexistent-prompts-root")

# The hub's own manifest. Optional, lives at the hub root, and is the engineer's
# data -- "data separate from software". It declares orgs,
# hub-root folder names and how the store is synced, and nothing else: every
# machine-scoped key (``activeOrg``, ``promptsRoot``, ``email``, ``branchUser``,
# ``wsRoot``, ``web``, ``commands``, top-level ``features``) stays in config,
# and a copy here is ignored with a warning.
HUB_MANIFEST_NAME = "hub.json"
HUB_MANIFEST_KEYS = ("hub", "spaces", "orgs", "folders", "storeSync")

# The container is a SPACE (D-G13, stage 2). Its keys are ``spaces`` -- an
# array in config.default.json and hub.json, an object keyed by slug in
# config.local.json -- and ``activeSpace``. The older spelling, ``orgs`` and
# ``activeOrg``, is what every file on every machine carried before the Space rename,
# so both are READ: a parsed config comes out carrying the canonical (older)
# names the merge reads, the new spelling winning when a file has both. Nothing
# is written here; the writer follows in the next step. MUST mirror
# ``ConvertTo-P20SpaceKeys`` in Scripts/Resolve-HubConfig.ps1 --
# Tests/fixtures/hub-parity-spaces pins the two together.
SPACE_KEYS = (("spaces", "orgs"), ("activeSpace", "activeOrg"))


def space_keys(data):
    """Read the container's keys in both spellings; returns ``data`` itself,
    carrying the NEW names (stage 3): an older file's ``orgs`` / ``activeOrg``
    become ``spaces`` / ``activeSpace`` unless the file already says so, and
    the old keys are dropped so nothing downstream sees two spellings."""
    if not isinstance(data, dict):
        return data
    for new, old in SPACE_KEYS:
        if old in data:
            value = data.pop(old)
            if data.get(new) in (None, ""):
                data[new] = value
    return data
    for new, old in SPACE_KEYS:
        value = data.get(new)
        if value is not None and value != "":
            data[old] = value
    return data


# How the prompt store is kept in sync -- 'git' or 'none'. Whether the hub is a
# git repository is a fact about the HUB, not about the machine reading it, so
# the hub may declare it and both machines then agree without either one having
# to set it locally. A machine may still override (config.local.json), which is
# how a machine that must never push says so. MUST mirror
# Get-P20StoreSyncValues in Scripts/Resolve-HubConfig.ps1.
STORE_SYNC_VALUES = ("git", "none")

# The hub-root siblings the modules read, and the name each one has unless the
# hub says otherwise. One named constant per half, per AGENTS.md's "one place
# for magic strings" -- these used to be nine string literals across two
# languages. MUST mirror $script:DefaultHubFolders in utilities.psm1.
DEFAULT_HUB_FOLDERS = {
    "growth": "growth",
    "manager": "manager",
    "reviews": "reviews",
    "resume": "resume",
    "agentic": "agentic",
    # The Organize add-on's reminders -- named for the data, not the module.
    "reminders": "reminders",
    # The Studio's seed drawer: design notes that belong to no product yet (D-S3).
    "design": "design",
    # The hub's specs (design lifecycle L2): the same four folders a product
    # keeps -- design/, design/archive/, spec/, spec/archive/ -- at the hub's root (D-DL12).
    "spec": "spec",
    # The day's Claude Code usage, one record per day per machine, written by Burn -Log
    # (docs/hub/usage.md).
    "usage": "usage",
}

DEFAULT_CORS_ORIGINS = [
    "http://localhost:5174",
    "http://localhost:5173",
]

# The one prefix every route is mounted under. app.py builds the router with
# it, and the SPA fallback refuses a path that starts with it, so a request
# for a route that does not exist answers 404 rather than 200 HTML.
API_PREFIX = consts()["agent"]["apiPrefix"]

# How far one ``gh`` list read goes, from the contract (``consts.json`` ``ghReads``),
# the same numbers the CLI's Standup and Triage read. ``accounting._gh_issues``
# builds its ``--limit`` from these, and ``solitaire/tracker.py`` reads the same
# two to tell whether a kept all-states read is complete (fewer rows than the
# limit means every issue is in it).
ISSUE_LIMIT_OPEN = gh_read_limit_open_issues()
ISSUE_LIMIT_ALL = gh_read_limit_all_issues()
ISSUE_LIMIT_LABELS = gh_read_limit_labels()

# The verbs that write an issue on the tracker. A kept read of the active Space's
# issues (the Studio ledger's entry, which ``/issue-report`` serves) is dropped
# when the bridge runs one, so the count the pane refetches after a close or an
# edit has moved.
TRACKER_WRITE_VERBS = ("NewItem", "EditItem", "CloseItem", "Route")

# The ledger's disk key for the active Space when ``activeSpace`` names none.
ACTIVE_LEDGER_KEY = "active-space"

# The Docs tab's routes and the two roots they read (D-S12). The roots
# are the contract's (consts.json ``docs``) because the web's link resolver
# applies the same rule; the routes are this half's, mounted under API_PREFIX.
DOCS_ROUTE = "/docs"
DOCS_ASSET_ROUTE = f"{DOCS_ROUTE}/asset"
DOCS_README = docs_readme()
DOCS_ROOT = docs_root()


# A shipped Space whose slug changed, old -> new (consts.json spaces.renamed;
# the Azure demo was ``test``), so a machine whose hub.json or
# config.local.json still names the old slug keeps its Space. MUST mirror
# Resolve-P20RenamedSlug and Rename-P20LegacyHubSpaces in
# Scripts/Resolve-HubConfig.ps1 -- Tests/fixtures/space-renamed/table.json pins
# the two together.
RENAMED_SPACES = renamed_spaces()


def renamed_slug(slug: str, slugs) -> str:
    """The slug to read ``slug`` as, given the Spaces that exist.

    An old slug means its new Space while nothing is declared under the old one
    and something is under the new one; every other slug is itself.
    """
    known = set(slugs)
    new = RENAMED_SPACES.get(slug)
    if new and slug not in known and new in known:
        return new
    return slug


def rename_legacy_hub_spaces(hub_spaces: list, shipped_slugs) -> list:
    """The hub's entries, each nameless one under an old slug moved to the new one.

    Such an entry is a patch on the renamed shipped Space -- what
    ``Config -Set spaces.test.org=...`` wrote -- so it is read under the new
    slug, judged against the SHIPPED slugs, keeping its promptsFolder so the
    cards stay where they are. One that carries a ``name`` declares a Space of
    its own and keeps its slug (Tests/fixtures/hub's ``test``).
    """
    shipped = list(shipped_slugs)
    for entry in hub_spaces:
        if "name" not in entry:
            entry["slug"] = renamed_slug(entry.get("slug", ""), shipped)
    return hub_spaces


def _deep_merge(base: dict, patch: dict) -> dict:
    """Recursively merge ``patch`` into ``base`` and return ``base``.

    Nested dicts merge key-by-key, so a per-machine patch that sets one key
    inside a map keeps the default's sibling keys instead of clobbering the
    whole map. Scalars and lists replace wholesale. MUST mirror Merge-SpacePatch
    in utilities.psm1 -- the config-merge suite asserts the two agree.
    """
    for key, val in patch.items():
        existing = base.get(key)
        if isinstance(val, dict) and isinstance(existing, dict):
            base[key] = _deep_merge(dict(existing), val)
        else:
            base[key] = val
    return base


# Feature flags have a scope, and the default scope is the ENGINEER. The owner's rule:
# "nothing other than the ADO flow -- the core experience -- is
# org-dependent." So every flag belongs to the person and lives in the
# top-level ``features`` block, holding steady across ``activeOrg`` (switching
# from an active Space to an archived one must not make Growth appear and
# disappear), EXCEPT the flags that are part of the ADO core itself and
# describe one org's board or store. Those are read from ``spaces[].features``;
# an org cannot set anything else. WHICH flags those are is the contract's
# (consts.json ``features.spaceScoped``), read here and by the CLI's
# ``SpaceScopedFeatures`` alike, so the second org-scoped flag cannot be added
# to one half and not the other.
SPACE_FEATURES = space_scoped_features()


def ado_enabled(space_status: str | None, flag: bool | None, tracker_kind: str | None) -> bool:
    """Is Azure DevOps part of what this machine SHOWS?

    ``docs/modules/ado.md``, and the mirror of the CLI's
    ``Scripts/Test-AdoEnabled.ps1``: ``features.ado`` when someone has set it,
    else whether the ACTIVE org's status is ``active`` AND its tracker -- what
    ``tracker()`` names from the address -- is ``ado``. It follows the org you
    are in, so the machine ``Start`` leaves (in Demo, ``local``) is off, a
    person in their client's org sees what they always saw, and a connected
    GitHub Space, active with a GitHub tracker, is off: its own row says it is
    connected. One shared table, ``Tests/fixtures/ado-enabled/table.json``,
    holds the two halves together.

    It decides what is shown. It gates no route: an ADO route on an org with no
    ADO already answers with its tier sentence, and that is unchanged.
    """
    if flag is not None:
        return bool(flag)
    return space_status == "active" and tracker_kind == "ado"


def tracker(org_url: str | None) -> str:
    """WHICH tracker answers for a board -- derived from its address.

    D-G2, the mirror of the CLI's
    ``Scripts/Resolve-Tracker.ps1``: a board carries one address
    (``spaces[].org``) and the address decides. Blank is ``none`` (a local
    board); a ``github.com`` host is ``github``; every other address is
    ``ado``, which is exactly what every address meant before this rule
    existed (GitHub Enterprise is the spec's open item). WHETHER the tracker
    is contacted stays ``ado_enabled``'s and the tier's business; this only
    names which one would answer. One shared table,
    ``Tests/fixtures/tracker/table.json``, holds the two halves together.
    """
    url = (org_url or "").strip().lower()
    if not url:
        return "none"
    authority = url.split("://", 1)[-1].split("/", 1)[0]
    authority = authority.split("@")[-1].split(":")[0]
    if authority in ("github.com", "www.github.com"):
        return "github"
    return "ado"


# How do you want to work in this Space? -- the answers a Space may STORE;
# ``team`` is derived from an Azure DevOps address and never stored.
HOW_I_WORK_STORED = ("alone", "agents")
# The one module the answer gates: Team Agile, on only where the answer is agents.
HOW_I_WORK_GATED_FEATURE = "solitaireAgile"


def how_i_work(org_url: str | None, stored: Any = None) -> dict:
    """How do you want to work in this Space? -- the answer, and whether it is asked.

    docs/CONFIGURATION.md, "`spaces[].howIWork`", and the mirror of the
    CLI's ``Scripts/Resolve-HowIWork.ps1``: the tracker the address names
    decides. Azure DevOps is ``team`` and no tracker is ``alone``, both derived
    and locked; a GitHub Space is asked -- ``spaces[].howIWork`` when it says
    ``alone`` or ``agents`` (``chosen``), else ``alone`` (``default``). A stored
    value on a Space whose tracker decides is ignored. One shared table,
    ``Tests/fixtures/how-i-work/table.json``, holds the two halves together.
    """
    kind = tracker(org_url)
    if kind == "ado":
        return {"answer": "team", "source": "derived", "tracker": kind, "locked": True}
    if kind != "github":
        return {"answer": "alone", "source": "derived", "tracker": kind, "locked": True}
    said = stored.strip().lower() if isinstance(stored, str) else ""
    if said in HOW_I_WORK_STORED:
        return {"answer": said, "source": "chosen", "tracker": kind, "locked": False}
    return {"answer": "alone", "source": "default", "tracker": kind, "locked": False}


def apply_how_i_work(features: dict, answer: str) -> dict:
    """The resolved features map with the Space's answer applied, in place.

    Team Agile's switch is the person's; the module is on only where the switch
    is on AND the answer is ``agents``. An absent flag stays absent. The mirror
    of ``Invoke-P20HowIWorkGate``; the shared table's ``gate`` rows hold both.
    """
    if features.get(HOW_I_WORK_GATED_FEATURE) and answer != "agents":
        features[HOW_I_WORK_GATED_FEATURE] = False
    return features


def tracker_owner(org_url: str | None) -> str:
    """The address's FIRST PATH SEGMENT: the GitHub owner, the ADO org name.

    The thing a probe asks after and a report prints. Case preserved -- it is
    a display name as much as an API argument. ``""`` when the address has no
    path (blank, or the legacy ``*.visualstudio.com`` shape whose org lives in
    the host). The CLI's copy is ``Get-P20TrackerOwner`` in
    ``Scripts/Resolve-Tracker.ps1``, held by the same shared table.
    """
    url = (org_url or "").strip()
    if not url:
        return ""
    rest = url.split("://", 1)[-1]
    parts = rest.split("/")
    return parts[1] if len(parts) >= 2 else ""


def tracker_repo_name(org_url: str | None) -> str:
    """The ``owner/name`` an address names, or ``""`` when it names an owner only.

    The third path segment, less a trailing ``.git`` (a clone URL, any case) and
    anything from ``?`` or ``#`` on. The CLI's copy is ``Get-P20TrackerRepoName``
    in ``Scripts/Resolve-Tracker.ps1``; ``Tests/fixtures/tracker/repo-names.json``
    holds the two to one answer.
    """
    owner = tracker_owner(org_url)
    parts = (org_url or "").strip().split("://", 1)[-1].split("/")
    if not owner or len(parts) < 3:
        return ""
    name = re.split(r"[?#]", parts[2], maxsplit=1)[0]
    if name.lower().endswith(".git"):
        name = name[:-4]
    return f"{owner}/{name}" if name else ""


def tracker_repos(org_url: str | None, projects: list[dict] | None) -> list[str]:
    """Every repository a GitHub READ may span -- ``owner/name`` each.

    The mirror of the CLI's ``Get-P20TrackerRepos``: a repo-grained address
    names one; otherwise every ``projects[]`` entry with a ``repo``. A read
    may fan out where a write must name exactly one -- listing issues across
    the board's repos is the WIQL org-wide shape, and wrong-repo ambiguity
    cannot corrupt a read.
    """
    owner = tracker_owner(org_url)
    if not owner:
        return []
    named = tracker_repo_name(org_url)
    if named:
        return [named]
    return [f"{owner}/{p['repo']}" for p in (projects or []) if p.get("repo")]


# The five lanes' display names -- ORG-scoped, like sprintAwareness, because which
# words fit is a fact about the org: a client's ADO board wants "Code Review", the
# sample hub's Demo wants "Waiting". The CONTRACT's words (consts.json `status`)
# are what is stored, compared and served as `status`; these only change what the
# board and the list print. Served keyed by the contract word, so the web never
# has to know the config's camelCase keys (docs/hub/cards.md).
LANE_KEYS = {
    "backlog": "Backlog",
    "active": "Active",
    "inProgress": "In Progress",
    "codeReview": "Code Review",
    "done": "Done",
}


def offered_spaces(spaces: list[dict], active_slug: str, dismissed: bool) -> list[dict]:
    """The orgs a person is OFFERED to pick from -- not the orgs that exist.

    An org marked ``example: true`` is left out when ``isDemoDismissed`` is true,
    unless it is the active Space: never hide where you are. Nothing is removed
    from config. Scripts/Select-OfferedSpaces.ps1 is the CLI's copy, and
    Tests/fixtures/offered-orgs/table.json holds the two to one table.
    """
    return [o for o in spaces if not (dismissed and o.get("example") is True and o.get("slug") != active_slug)]


def switcher_spaces(spaces: list[dict], active_slug: str, dismissed: bool) -> list[dict]:
    """The Spaces the avatar menu's switcher lists: what ``offered_spaces`` offers,
    less a retired one (``status: archive``) unless it is the active Space. Only the
    switcher reads this -- every other list keeps the retired Space, whose cards and
    reviews stay readable. Scripts/Select-OfferedSpaces.ps1 is the CLI's copy, and
    Tests/fixtures/offered-orgs/table.json holds the two to one table.
    """
    return [
        o
        for o in offered_spaces(spaces, active_slug, dismissed)
        if o.get("slug") == active_slug or o.get("status") != "archive"
    ]


def card_types(cfg: dict | None = None) -> tuple[list[str], list[str]]:
    """(type names, file prefixes) from ``workItemTypes`` -- CardType, in config's
    order. Read per request when ``cfg`` is not given, like every other config
    read here, so a type a team adds needs no restart."""
    types = (load_config() if cfg is None else cfg).get("workItemTypes", {}) or {}
    names = [n for n in types if not n.startswith("_")]
    return names, [str((types[n] or {}).get("filePrefix") or "") for n in names]


def lane_names(org: dict | None) -> dict[str, str]:
    """``{contract word: display name}`` for one org -- the contract's own words
    where the org says nothing, its ``laneNames`` where it does."""
    names = {word: word for word in LANE_KEYS.values()}
    raw = (org or {}).get("laneNames")
    if isinstance(raw, dict):
        for key, word in LANE_KEYS.items():
            value = raw.get(key)
            if isinstance(value, str) and value.strip():
                names[word] = value.strip()
    return names


def effective_features(top_level: dict | None, org_features: dict | None) -> dict:
    """The merged features map /env serves: org-scoped keys (SPACE_FEATURES) from
    the active Space, every other key from the top-level block only. A Space key that
    holds a number (trainingHoursPerQuarter) is a value, not a flag: it stays on the
    Space and is not folded into this boolean map -- see ``space_training_hours``."""
    merged = {k: bool(v) for k, v in (top_level or {}).items() if k not in SPACE_FEATURES}
    for k in SPACE_FEATURES:
        v = (org_features or {}).get(k)
        if isinstance(v, bool):
            merged[k] = v
    return merged


def _warn(detail: str) -> None:
    log_writer.write_log("WARN", "agent/config", detail)


def _resolve_root(raw: str) -> Path:
    """Turn a configured ``promptsRoot`` string into a path, the one way.

    Relative values resolve against the repository root so a committed config
    stays portable. Shared by ``hub_root`` and by the manifest read inside
    ``load_config``, which must look in exactly the same place.
    """
    path = Path(raw).expanduser()
    if not path.is_absolute():
        path = REPO_ROOT / path
    return path


def _sanitise_hub_space(org: dict, label: str) -> dict | None:
    """One entry from ``hub.json``'s ``orgs``, or None if it cannot be used.

    Two fields are load-bearing and an entry without them is skipped rather
    than half-applied: ``slug`` (what the merge and ``SwitchSpace`` key on) and
    ``promptsFolder`` (where its cards live). Feature flags are filtered to the
    org-scoped set -- a hub org may set ``sprintAwareness`` exactly as a shipped
    org may, and an engineer flag there is somebody's flag in the wrong file.
    """
    slug = org.get("slug")
    slug = slug.strip() if isinstance(slug, str) else ""
    if not slug:
        _warn(f"{label}: a Space with no 'slug' was skipped -- a hub Space needs 'slug' and 'promptsFolder'.")
        return None
    folder = org.get("promptsFolder")
    folder = folder.strip() if isinstance(folder, str) else ""
    if not folder:
        _warn(
            f"{label}: org '{slug}' has no 'promptsFolder' and was skipped -- "
            "a hub org needs 'slug' and 'promptsFolder'."
        )
        return None
    org["slug"] = slug
    org["promptsFolder"] = folder

    feats = org.get("features")
    if feats is None:
        return org
    if not isinstance(feats, dict):
        _warn(f"{label}: org '{slug}' has a 'features' that is not an object -- ignored.")
        org.pop("features", None)
        return org
    kept = {}
    for key, val in feats.items():
        if key in SPACE_FEATURES:
            kept[key] = val
        else:
            _warn(
                f"{label}: org '{slug}' sets features.{key}, which is the engineer's flag and not the "
                f"org's -- ignored. It belongs in config.local.json's top-level 'features'."
            )
    if kept:
        org["features"] = kept
    else:
        org.pop("features", None)
    return org


def read_hub_manifest(root: Path | None) -> dict:
    """Read ``<root>/hub.json``. Never raises; a bad file is a warning.

    Returns ``{"manifest": bool, "path": str, "spaces": [...], "folders": {...},
    "storeSync": str}`` where ``orgs`` holds only usable entries, ``folders``
    holds only declared overrides -- the defaults are applied by ``hub_folders``
    -- and ``storeSync`` is "" unless the hub declared a usable one. MUST mirror
    ``Read-P20HubManifest`` in utilities.psm1; Tests/fixtures/hub-parity pins
    the two together.
    """
    result: dict = {"manifest": False, "path": "", "spaces": [], "folders": {}, "storeSync": ""}
    if root is None:
        return result
    path = root / HUB_MANIFEST_NAME
    result["path"] = str(path)
    if not path.is_file():
        return result

    try:
        data = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError) as exc:  # unreadable or malformed JSON is a readable warning, never a crash
        _warn(f"{path}: not valid JSON ({exc}) -- the hub declared nothing. Fix the file or delete it.")
        return result
    if not isinstance(data, dict):
        _warn(f"{path}: expected a JSON object at the top level -- the hub declared nothing.")
        return result

    result["manifest"] = True
    label = str(path)
    data = space_keys(data)

    for key in data:
        if key.startswith("_") or key in HUB_MANIFEST_KEYS:
            continue
        _warn(
            f"{label}: '{key}' is a machine setting, not a hub declaration -- ignored. "
            f"hub.json carries 'spaces' and 'folders'; everything else stays in config.local.json."
        )

    raw_orgs = data.get("spaces", [])
    if raw_orgs and not isinstance(raw_orgs, list):
        _warn(f"{label}: 'spaces' must be an array of Space entries, the shape config.default.json uses -- ignored.")
        raw_orgs = []
    for entry in raw_orgs or []:
        if not isinstance(entry, dict):
            _warn(f"{label}: an entry in 'orgs' is not an object -- skipped.")
            continue
        org = _sanitise_hub_space(dict(entry), label)
        if org is not None:
            result["spaces"].append(org)

    raw_folders = data.get("folders", {})
    if raw_folders and not isinstance(raw_folders, dict):
        _warn(f"{label}: 'folders' must be an object of name -> folder -- ignored.")
        raw_folders = {}
    for key, val in (raw_folders or {}).items():
        if key not in DEFAULT_HUB_FOLDERS:
            known = ", ".join(sorted(DEFAULT_HUB_FOLDERS))
            _warn(f"{label}: 'folders.{key}' is not a hub-root folder this tool reads -- ignored. Known: {known}.")
            continue
        if not isinstance(val, str) or not val.strip():
            _warn(f"{label}: 'folders.{key}' must be a folder name -- ignored, keeping '{DEFAULT_HUB_FOLDERS[key]}'.")
            continue
        result["folders"][key] = val.strip()

    if "storeSync" in data:
        raw_sync = data.get("storeSync")
        value = raw_sync.strip() if isinstance(raw_sync, str) else ""
        if value in STORE_SYNC_VALUES:
            result["storeSync"] = value
        else:
            known = " or ".join(f"'{v}'" for v in STORE_SYNC_VALUES)
            _warn(f"{label}: 'storeSync' must be {known} -- ignored, keeping the configured value.")

    return result


# -- Two per-PROCESS stand-ins for config.local.json ----------------------
# ``PROMPTS_ROOT`` has always been an environment override for WHERE the hub is.
# These two are its siblings for the other two things a smoke run needs to set --
# which Space is active and which flags are on -- so ``Web -Dev -Fixture`` can
# start an agent against Tests/fixtures/hub without rewriting the machine's own
# config.local.json (and without a forgotten restore leaving the real hub
# unplugged). Their NAMES are the contract's (consts.json ``env.activeSpace``,
# ``env.features``); MUST mirror Get-P20ActiveSpaceOverride /
# Get-P20FeaturesOverride in Scripts/Resolve-HubConfig.ps1.
#
# Each REPLACES the one key it names in config.local.json and nothing else: the
# rest of that file (a Space patch, the port, the prefix) still applies.


def active_space_override() -> str:
    """The Space slug the environment names, or ``""`` when it names none."""
    return os.environ.get(env_active_space(), "").strip()


def features_override() -> dict | None:
    """The features block the environment supplies, or ``None`` when the files decide.

    A JSON object -- ``{"growth": true}``; ``{}`` means "no flag set", which is
    config.local.json with no ``features`` block. Anything else is a warning and
    is ignored, so a typo falls back to the files rather than switching every
    module off in silence.
    """
    raw = os.environ.get(env_features(), "").strip()
    if not raw:
        return None
    try:
        value = json.loads(raw)
    except ValueError:
        value = None
    if not isinstance(value, dict):
        _warn(f"{env_features()} is not a JSON object -- ignored, config.local.json's features stand.")
        return None
    return value


def read_config_file(path: Path) -> tuple[dict, str]:
    """Read one config file as ``(data, problem)``. Never raises.

    A missing file is ``({}, "")`` -- the ordinary case. An unreadable file,
    malformed JSON or a top level that is not an object is ``({}, <sentence>)``
    and the sentence is also logged, so the caller falls back to the layers
    below and ``/env`` can say why. Same posture as ``read_hub_manifest``.
    """
    if not path.exists():
        return {}, ""
    try:
        data = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError) as exc:
        problem = f"{path.name} is not valid JSON ({exc}) -- ignored, the defaults stand. Fix the file or delete it."
        _warn(f"{path}: {problem}")
        return {}, problem
    if not isinstance(data, dict):
        problem = f"{path.name} must hold a JSON object at the top level -- ignored, the defaults stand."
        _warn(f"{path}: {problem}")
        return {}, problem
    return data, ""


def bare_alias_key(key: str, prefix: str) -> str:
    """A nav alias key without the command prefix a verb spelling carries:
    ``tkHub`` is ``Hub`` under ``tk``, and a bare key that merely starts with
    the prefix's letters (``tkool``) is left alone. ConvertTo-P20BareAliasKey
    (Scripts/Resolve-CliPrefix.ps1) is the CLI's copy."""
    if not prefix or len(key) <= len(prefix) or not key.startswith(prefix):
        return key
    rest = key[len(prefix) :]
    return rest if "A" <= rest[0] <= "Z" else key


def nav_aliases(defaults: dict, local: dict, prefix: str) -> dict[str, str]:
    """The nav shortcuts' paths, bare key -> path as written: the shipped
    ``aliases``, then this machine's laid over them, as utilities.psm1 merges
    them. A key with no path is kept with ""; a reader skips it."""
    out: dict[str, str] = {}
    for layer in (defaults.get("aliases"), local.get("aliases")):
        if not isinstance(layer, dict):
            continue
        for key, entry in layer.items():
            bare = bare_alias_key(str(key), prefix)
            path = entry.get("path") if isinstance(entry, dict) else None
            if path is not None or bare not in out:
                out[bare] = str(path or "")
    return out


def load_config() -> dict:
    """Resolve the effective config: defaults, then per-machine overrides.

    An unreadable or malformed config file never raises: it is skipped, and the
    sentence lands in ``configProblems`` for ``/env`` to report.
    """
    defaults, default_problem = read_config_file(DEFAULT_CONFIG_PATH)
    defaults = space_keys(defaults)
    local, local_problem = read_config_file(LOCAL_CONFIG_PATH)
    local = space_keys(local)
    config_problems = [p for p in (default_problem, local_problem) if p]
    # The environment's stand-ins, applied to the local layer so every reader
    # below (and every route that reads load_config) sees one answer.
    slug_override = active_space_override()
    if slug_override:
        local["activeSpace"] = slug_override
    flags_override = features_override()
    if flags_override is not None:
        local["features"] = flags_override

    # Resolve active org from orgs array. Apply per-machine overrides first:
    # config.local.json may carry sparse per-org patches keyed by slug
    # (e.g. {"spaces": {"team": {"status": "local"}}}).
    _VALID_STATUSES = {"active", "local", "archive"}

    spaces = [dict(o) for o in defaults.get("spaces", [])]

    # The hub declares its own orgs, and they land BETWEEN the two config files.
    # config.default.json is the team's shipped list, hub.json is the engineer's
    # (a private org must never reach the committed file), config.local.json is
    # this machine's last word on either. Merging by slug means a hub entry
    # either deep-merges over a shipped org or is appended as a new one.
    raw_root = (
        os.environ.get("PROMPTS_ROOT", "").strip()
        or (local.get("promptsRoot") or defaults.get("promptsRoot") or "").strip()
    )
    hub = read_hub_manifest(_resolve_root(raw_root) if raw_root else None)
    by_slug = {o.get("slug"): o for o in spaces}
    rename_legacy_hub_spaces(hub["spaces"], by_slug)
    for hub_space in hub["spaces"]:
        existing = by_slug.get(hub_space["slug"])
        if existing is None:
            spaces.append(hub_space)
            by_slug[hub_space["slug"]] = hub_space
        else:
            _deep_merge(existing, hub_space)

    local_patches = local.get("spaces", {})
    if isinstance(local_patches, list):
        # The two files hold ``orgs`` in two different shapes on purpose: the
        # shipped file's is an ARRAY (the list of orgs, each carrying its own
        # slug), the local file's is an OBJECT keyed by slug (a sparse patch).
        # A reader who mirrors the shipped file writes the array form, which
        # matches nothing -- and used to do so in silence, on the one key that
        # decides which org everything scopes to. Mirrors the same warning in
        # utilities.psm1.
        log_writer.write_log(
            "WARN",
            "agent/config",
            "config.local.json: 'spaces' is an array, so nothing in it was applied. "
            "Patch spaces as an object keyed by slug -- "
            '{"spaces": {"<slug>": {"status": "local"}}} -- not as a list of '
            "entries carrying 'slug'. See docs/CONFIGURATION.md.",
        )
    elif isinstance(local_patches, dict):
        slugs = [o.get("slug") for o in spaces]
        for o in spaces:
            # A patch under a renamed Space's old slug lands first, then one
            # under its new slug, which has the last word.
            for key, patch in local_patches.items():
                if key != o.get("slug") and renamed_slug(key, slugs) == o.get("slug") and isinstance(patch, dict):
                    _deep_merge(o, patch)
            patch = local_patches.get(o.get("slug"))
            if isinstance(patch, dict):
                _deep_merge(o, patch)

    # Validate status values -- an unknown status must never reach Tier 1.
    for o in spaces:
        raw = o.get("status", "")
        if raw and raw not in _VALID_STATUSES:
            log_writer.write_log(
                "WARN",
                "agent/config",
                f"org '{o.get('slug', '?')}': unknown status '{raw}' -- treating as 'local' (fail-closed)",
            )
            o["status"] = "local"

    active_slug = renamed_slug(
        local.get("activeSpace") or defaults.get("activeSpace", ""), [o.get("slug") for o in spaces]
    )
    active_space = next((o for o in spaces if o["slug"] == active_slug), None)
    if not active_space and spaces:
        # Archive orgs are selectable -- include them in the fallback.
        active_space = next((o for o in spaces if o.get("status") in ("active", "local", "archive")), spaces[0])

    # The person's switches, then the active Space's answer applied to the one
    # module it gates. ``howIWork`` carries the answer for /env, with the
    # switch as set -- the Settings control says when the switch is what is off.
    features = effective_features(
        _deep_merge(dict(defaults.get("features", {}) or {}), local.get("features", {}) or {}),
        (active_space or {}).get("features", {}),
    )
    how = how_i_work((active_space or {}).get("org", ""), (active_space or {}).get("howIWork"))
    how["switch"] = features.get(HOW_I_WORK_GATED_FEATURE)
    apply_how_i_work(features, how["answer"])

    cfg = {
        "spaces": spaces,
        "activeSpace": active_space["slug"] if active_space else "",
        "org": (active_space or {}).get("org", ""),
        "status": (active_space or {}).get("status", ""),
        "promptsFolder": (active_space or {}).get("promptsFolder", ""),
        "projects": (active_space or {}).get("projects", []),
        "laneNames": lane_names(active_space),
        "features": features,
        "howIWork": how,
        "email": local.get("email") or defaults.get("email", ""),
        "branchUser": local.get("branchUser") or defaults.get("branchUser", ""),
        "wsRoot": local.get("wsRoot") or defaults.get("wsRoot", ""),
        # What every verb is typed with on this machine. The web UI names real
        # commands ("run tkAgent"), and a prefix is config, never a literal.
        "commandPrefix": local.get("commandPrefix") or defaults.get("commandPrefix", ""),
        "promptsRoot": local.get("promptsRoot") or defaults.get("promptsRoot", ""),
        # This machine's own folder of agentic prompts: the Studio's Prompts
        # card lists what it holds as yours (agentic_extension_path). Local, then
        # the shipped default, as utilities.psm1 merges it.
        "agenticExtensionPath": local.get("agenticExtensionPath") or defaults.get("agenticExtensionPath", ""),
        # config.default.json, then the hub, then this machine. Whether the
        # store is a git repo is a fact about the hub, so the hub can settle it
        # for every machine that reads it; config.local.json still has the last
        # word, which is how one machine says "never push from here".
        "storeSync": (local.get("storeSync") or hub["storeSync"] or defaults.get("storeSync", "")),
        "web": _deep_merge(dict(defaults.get("web", {})), local.get("web", {}) or {}),
        # What the first run shows: firstRun.welcome is the Home banner tkStart
        # turns on and its Dismiss turns off, through Config.
        # Hide the shipped Example org from what is offered (offered_spaces).
        "isDemoDismissed": bool(local.get("isDemoDismissed", defaults.get("isDemoDismissed", False))),
        # The WIP limit (limits.inPlay): a line Status and the board say, never a gate.
        "limits": _deep_merge(dict(defaults.get("limits", {}) or {}), local.get("limits", {}) or {}),
        # Where each Space's repository is cloned on THIS machine
        # (spaceCheckouts.<slug>.path; agent/core/checkout.py). This machine's
        # file only -- never the shipped one, never hub.json -- as utilities.psm1
        # reads it.
        "spaceCheckouts": local.get("spaceCheckouts") if isinstance(local.get("spaceCheckouts"), dict) else {},
        # The nav shortcuts' paths (aliases.<Name>.path), bare-keyed: where a
        # Space's clone is searched for after its configured checkout.
        "navAliases": nav_aliases(defaults, local, local.get("commandPrefix") or defaults.get("commandPrefix", "")),
        "firstRun": _deep_merge(dict(defaults.get("firstRun", {}) or {}), local.get("firstRun", {}) or {}),
        # The deck module's per-machine put-away list (deck.archived): deck ids,
        # written by the deck page's Archive through Config. A list replaces.
        "deck": _deep_merge(dict(defaults.get("deck", {}) or {}), local.get("deck", {}) or {}),
        # The verb table's own metadata. The bridge reads one key off it --
        # bridgeTimeoutSeconds -- and a per-machine config may patch an entry,
        # so it merges rather than being taken from the defaults alone.
        # CardType (docs/hub/cards.md, "The filename"): name -> filePrefix, template,
        # branchSeparator. Configuration, so a team may add a type -- and the agent
        # reads it the way the CLI does (defaults, then this machine's patch), or
        # it could not tell a team's "Chore-12-..." from a file that is not a card.
        "workItemTypes": {
            k: v
            for k, v in _deep_merge(
                dict(defaults.get("workItemTypes", {}) or {}), local.get("workItemTypes", {}) or {}
            ).items()
            if isinstance(v, dict)
        },
        "commands": _deep_merge(
            {k: dict(v) for k, v in (defaults.get("commands", {}) or {}).items() if isinstance(v, dict)},
            local.get("commands", {}) or {},
        ),
        # The hub-root sibling names every module reads, defaults where the hub
        # said nothing, and a plain report of whether a manifest was found.
        "hubFolders": {**DEFAULT_HUB_FOLDERS, **hub["folders"]},
        "hub": {
            "manifest": hub["manifest"],
            "path": hub["path"],
            "spaces": len(hub["spaces"]),
        },
        # One sentence per config file that could not be read (read_config_file).
        "configProblems": config_problems,
    }
    return cfg


# Config is re-read on every request that touches it. The JSON files are tiny
# and on local disk, so the I/O is negligible -- and it matches how the CLI
# reads config on each shell invocation. External edits (a switch-org from
# another shell, a hand-edited config.local.json) take effect on the next
# request instead of waiting for a restart.


def hub_configured() -> bool:
    """Whether a hub root has been named at all (env override or config)."""
    return bool(os.environ.get("PROMPTS_ROOT", "").strip() or (load_config().get("promptsRoot") or "").strip())


def hub_root() -> Path:
    """The prompt store's root.

    ``PROMPTS_ROOT`` in the environment is an explicit override and wins;
    otherwise the value is ``promptsRoot`` from config. A relative value is
    read against the repository root so a committed config stays portable.
    Unconfigured returns a path that does not exist, never ``None``.
    """
    raw = os.environ.get("PROMPTS_ROOT", "").strip()
    if not raw:
        raw = (load_config().get("promptsRoot") or "").strip()
    if not raw:
        return UNCONFIGURED_HUB
    return _resolve_root(raw)


def hub_detail() -> str:
    """One plain sentence about the hub, for ``/env``'s promptsVolume row."""
    if not hub_configured():
        return "promptsRoot is not set in config.default.json or config.local.json"
    root = hub_root()
    return f"{root} -- readable" if root.exists() else f"{root} -- not found"


def resolve_dirs() -> tuple[Path, Path]:
    """Return (current_dir, archive_dir) for the active Space's promptsFolder.

    The two folder names come from ``consts.json`` -- the CLI's
    ``Get-PromptFolders`` and the web's session filter spell them too.
    """
    root = hub_root()
    folder = load_config().get("promptsFolder", "")
    current, archive = folder_current(), folder_archive()
    if folder:
        return (root / folder / current, root / folder / archive)
    return (root / current, root / archive)


def backlog_dir(current_dir: Path) -> Path:
    """The Space's ``backlog/`` -- cards planned, not yet in play -- beside its
    ``current/``. A sibling, as ``archive/`` is; kept out of ``resolve_dirs``'s
    pair so every reader that means "the cards in play" (health, the standup,
    Daily's counts) keeps meaning exactly that. The CLI's Get-PromptFolders
    carries the same third path as ``Backlog``."""
    return current_dir.parent / folder_backlog()


def org_folder(org_config: dict) -> Path:
    """The hub folder for one org entry from ``spaces[]``."""
    folder = (org_config or {}).get("promptsFolder", "")
    return hub_root() / folder if folder else hub_root()


def hub_folders() -> dict:
    """The hub-root sibling names in force: the declared ones over the defaults."""
    declared = load_config().get("hubFolders") or {}
    return {**DEFAULT_HUB_FOLDERS, **declared}


def hub_folder(name: str) -> Path:
    """The path of one hub-root sibling -- ``hub_folder("growth")``.

    The single accessor the growth, communication and reporting modules read,
    so the name of a hub folder is a declaration in one file rather than a
    string literal at every use.
    """
    return hub_root() / hub_folders().get(name, DEFAULT_HUB_FOLDERS.get(name, name))


def _fold(name: str) -> str:
    """A name as a disk that ignores letter case compares it."""
    return unicodedata.normalize("NFC", name).casefold()


def disk_case(path: str) -> str:
    """``path`` with each folder and file along it spelled as its folder's
    listing spells it, so a hub typed ``.../HUB`` for a folder named ``hub``
    reads ``.../hub``.

    A segment keeps its own spelling when the listing holds it exactly, or
    when the listing holds no other entry -- or more than one -- that differs
    from it only by letter case: a disk that respects case may keep ``hub``
    and ``Hub`` side by side, and then the one typed is the one meant. Once a
    segment is not there, it and every segment after it are kept as written.
    Nothing is asked of the disk beyond its listings, so there is no guess
    about whether it ignores case: a disk that respects case lists the exact
    name for every path that is there. Never raises.
    """
    try:
        parts = Path(path).parts
    except (TypeError, ValueError):
        return path
    if not parts:
        return path
    current = parts[0]
    listing = True
    for seg in parts[1:]:
        name = seg
        if listing:
            try:
                names = os.listdir(current)
            except (OSError, ValueError):
                names = None
            if names is None or seg in names:
                listing = names is not None
            else:
                key = _fold(seg)
                hits = [n for n in names if _fold(n) == key]
                if len(hits) == 1:
                    name = hits[0]
                else:
                    listing = False
        current = os.path.join(current, name)
    return current


def _within_as_written(path: str, root: str, or_same: bool) -> bool:
    try:
        path, root = os.path.normcase(path), os.path.normcase(root)
        if path == root:
            return or_same
        return os.path.commonpath([path, root]) == root
    except ValueError:  # two drives, or a relative and an absolute path
        return False


def path_within(path: str, root: str, *, or_same: bool = False) -> bool:
    """Whether ``path`` lies inside ``root`` by whole segments (``or_same``:
    or is the root itself); both already resolved.

    Compared as written first -- letter case ignored on Windows, through
    ``normcase``, and exact elsewhere -- and, when that says no, again in the
    case the disk reports (``disk_case``), so a hub root typed in another
    letter case still holds the files inside it. Where case is already
    ignored the second comparison can only agree with the first. The CLI's
    ``Test-P20PathWithin`` (Scripts/Resolve-HubLink.ps1) is the same rule.

    ``.`` and ``..`` are taken out of both first, without asking the disk
    (``os.path.normpath``), so ``/x/HUB/../out/f`` is never inside ``/x/hub``."""
    try:
        path, root = os.path.normpath(path), os.path.normpath(root)
    except (TypeError, ValueError):
        return False
    if _within_as_written(path, root, or_same):
        return True
    return _within_as_written(disk_case(path), disk_case(root), or_same)


def _inside_root(path: str, root: str) -> bool:
    """Whether ``path`` lies strictly inside ``root``; both already resolved."""
    return path_within(path, root)


def real_root(root: Path | str) -> str:
    """``root`` with every link resolved, for ``is_hub_file(..., resolved=True)``:
    a list resolves the hub once, not once per entry."""
    return os.path.realpath(root)


def is_hub_file(path: Path | str, root: Path | str | None = None, *, resolved: bool = False) -> bool:
    """Whether the entry at ``path`` is a file a route may open.

    With ``root`` given, it is when its real path -- every link resolved, in
    the entry itself or in any folder above it -- is a regular file inside the
    real ``root``. So a link to a file or a folder inside the root still
    works, and so does a root that is itself reached through a link, while a
    link that leads out of the root (the entry, or a folder it is in), a
    broken link and a directory do not. ``resolved=True`` says ``root`` is
    already ``real_root(root)``. With no ``root``, only a regular file that is
    not a link is. The one rule a route's list and its open both apply, so a
    list never offers a row the open would refuse. Never raises.
    """
    try:
        if root is None:
            return os.path.isfile(path) and not os.path.islink(path)
        target = os.path.realpath(path)
        return os.path.isfile(target) and _inside_root(target, root if resolved else os.path.realpath(root))
    except (OSError, ValueError, TypeError):
        return False


def file_in_folder(folder: Path, name: str, root: Path | None = None) -> Path | None:
    """The file in ``folder`` whose name is exactly ``name``, or None.

    The name is compared with the entries of the folder's own listing and is
    never joined onto the folder, so the file that is opened is always an
    entry of that folder, whatever the requested name contains: a separator,
    ``..``, a colon or an absolute path simply matches no entry. The match is
    exact, letter case included, on every disk. The entry must pass
    ``is_hub_file``: with ``root`` given, its real path -- links resolved,
    the folder's own included -- is a regular file inside ``root``; with no
    ``root``, a regular file that is not a link. A directory never matches. A
    folder that is missing or cannot be read has no files, and nothing is
    raised.
    """
    if not name or not isinstance(name, str):
        return None
    try:
        with os.scandir(folder) as entries:
            for entry in entries:
                if entry.name == name:
                    return Path(entry.path) if is_hub_file(entry.path, root) else None
    except (OSError, ValueError):
        return None
    return None


def name_matches(name: str, pattern: str, normcase=os.path.normcase) -> bool:
    """Whether a file's ``name`` matches ``pattern`` the way this platform's
    ``Path.glob`` matches it: letter case exact where the platform's paths
    are (macOS and Linux), ignored where they are not (Windows, through its
    ``normcase``). ``normcase`` is a parameter so the rule can be stated for
    every platform on any one."""
    return fnmatch.fnmatchcase(normcase(name), normcase(pattern))


def hub_files(folder: Path | str, root: Path | str, pattern: str = "*", *, recursive: bool = False) -> list[Path]:
    """The files of ``folder``'s own listing that ``is_hub_file`` takes against
    ``root``, whose names match ``pattern`` as ``Path.glob`` would on this
    platform (``name_matches``), sorted by path.

    The one way a route lists a folder before it reads what is there, so a list
    never offers a file the open would refuse. ``root`` is the hub's
    (``hub_root()``) for a folder in the hub, and the root a folder belongs to
    otherwise -- a clone's, the package's, the machine's own prompt folder.

    ``recursive`` walks the folders below too, as ``Path.rglob`` did: a folder
    that is a link is never entered, wherever it leads (a file that is a link
    is taken by the usual rule). The hub is resolved once per call and each
    folder once: a plain file in a folder whose real path is inside ``root``
    is inside it too, so only a link is resolved on its own. A folder that is
    missing or cannot be read has no files, and nothing is raised.
    """
    real = real_root(root)
    real_cased: list[str] = []  # the hub in the disk's case, worked out once, when first needed
    out: list[Path] = []

    def inside_hub(here: str) -> bool:
        # path_within(here, real, or_same=True), with the hub spelled once per call.
        if _within_as_written(here, real, True):
            return True
        if not real_cased:
            real_cased.append(disk_case(real))
        return _within_as_written(disk_case(here), real_cased[0], True)

    # A pattern with no wildcard is a name, and Path.glob asks the disk for it,
    # so a disk that ignores letter case (macOS's, by default) finds REVIEW.md
    # for review.md: the same answer here.
    literal = not any(c in pattern for c in "*?[")

    def literal_here(where: str, name: str) -> bool:
        if not literal or name.casefold() != pattern.casefold():
            return False
        try:
            a, b = os.lstat(os.path.join(where, name)), os.lstat(os.path.join(where, pattern))
        except OSError:
            return False
        return (a.st_dev, a.st_ino) == (b.st_dev, b.st_ino)

    pending = [os.fspath(folder)]
    while pending:
        where = pending.pop()
        here = os.path.realpath(where)
        inside = inside_hub(here)
        try:
            with os.scandir(where) as listing:
                entries = list(listing)
        except (OSError, ValueError, TypeError):
            continue
        for entry in entries:
            try:
                link = entry.is_symlink()
                if not link and entry.is_dir(follow_symlinks=False):
                    if recursive:
                        pending.append(entry.path)
                    continue
                if not name_matches(entry.name, pattern) and not literal_here(where, entry.name):
                    continue
                if link:
                    ok = is_hub_file(entry.path, real, resolved=True)
                else:
                    ok = inside and entry.is_file(follow_symlinks=False)
            except OSError:
                continue
            if ok:
                out.append(Path(entry.path))
    return sorted(out)


def agentic_extension_path() -> Path | None:
    """The machine's own folder of agentic prompts (``agenticExtensionPath``),
    resolved, or None when none is set or it does not exist.

    Absolute, ``~``-relative, or relative to the hub -- the rule
    Get-P20AgenticExtensionPath in Scripts/Resolve-AgenticPrompt.ps1 applies,
    where a tuned copy of a shipped prompt wins on this machine.
    """
    raw = str(load_config().get("agenticExtensionPath") or "").strip()
    if not raw:
        return None
    if raw.startswith("~"):
        rest = raw[1:].lstrip("/\\")
        path = Path.home() / rest if rest else Path.home()
    else:
        path = Path(raw)
        if not path.is_absolute():
            if not hub_configured():
                return None
            path = hub_root() / path
    return path.resolve() if path.is_dir() else None


def hub_manifest_detail() -> str:
    """One plain sentence about ``hub.json``, for ``/env``'s hubManifest row."""
    hub = load_config().get("hub") or {}
    if not hub.get("manifest"):
        return "no hub.json -- Spaces come from config alone"
    count = hub.get("spaces", 0)
    return f"hub.json read -- {count} Space{'s' if count != 1 else ''} declared"


def cors_origins() -> list[str]:
    """Dev-server origins allowed to call the API. Config-driven, same
    defaults as before (5173 / 5174) so nothing changes if config is silent."""
    web = load_config().get("web", {}) or {}
    origins = web.get("corsOrigins")
    if isinstance(origins, list) and origins:
        return [str(o) for o in origins]
    return list(DEFAULT_CORS_ORIGINS)


def anthropic_api_key() -> str:
    """The model key, from the environment and nowhere else.

    ``ANTHROPIC_API_KEY`` first; ``CLAUDE_API_KEY`` is the fallback name
    ``.env.example`` documents for a machine where something else already
    owns the first, and ``Scripts/Invoke-PRReview.ps1`` reads the pair in the
    same order. A key never comes from a file this tool writes.
    """
    for name in ("ANTHROPIC_API_KEY", "CLAUDE_API_KEY"):
        value = (os.environ.get(name) or "").strip()
        if value:
            return value
    return ""


def anthropic_configured() -> bool:
    """Whether the model-assisted routes have a credential to work with."""
    return bool(anthropic_api_key())


def in_play_limit(cfg: dict | None = None) -> int | None:
    """The WIP limit, ``limits.inPlay``: a whole number of 1 or more, else ``None``.

    Unset, zero, negative, a bool or anything that is not a whole number reads as no
    limit (the opt-in rule), exactly as ``Scripts/Get-InPlayLine.ps1`` reads it. It is
    a line the board and ``Status`` SAY, never a gate: nothing here refuses a card.
    """
    raw = ((cfg if cfg is not None else load_config()).get("limits") or {}).get("inPlay")
    if isinstance(raw, bool):
        return None
    text = str(raw)
    if not re.fullmatch(r"\s*[+-]?[0-9]+\s*", text):
        return None
    n = int(text.strip())
    return n if n >= 1 else None


def deck_archived(cfg: dict | None = None) -> list[str]:
    """The decks this machine has put away, ``deck.archived``: deck ids, in order,
    each once. Anything that is not a list of non-empty strings reads as none --
    a hand-edited value never breaks ``/env``. The deck file is not read or written:
    the list is a machine preference, written by the deck page through ``Config``.
    """
    raw = ((cfg if cfg is not None else load_config()).get("deck") or {}).get("archived")
    if not isinstance(raw, list):
        return []
    out: list[str] = []
    for item in raw:
        if isinstance(item, str) and item.strip() and item.strip() not in out:
            out.append(item.strip())
    return out


def start_work_launch() -> bool:
    """Whether ``StartWork <id> -Launch`` has a session to start: ``claude`` on the
    PATH (D-AR13). The launch row in ``Scripts/Get-OptionalSurfaces.ps1`` (keyed by
    consts.json ``startWork.launchEnvFlag``) is the same rule -- on where the tool is
    found, not configured otherwise. Asked of THIS process's PATH on purpose: the
    page's button runs the verb through the bridge, whose child pwsh inherits it.
    """
    return shutil.which("claude") is not None


def claude_projects_root() -> Path:
    """Where Claude Code keeps its session files on this machine: the projects
    folder of its configuration directory -- ``CLAUDE_CONFIG_DIR``'s (trimmed)
    when that is set, else ``~/.claude``'s. The CLI's ``Get-P20ClaudeProjectsRoot``
    (Scripts/Read-ClaudeUsage.ps1) is the same rule; whether it exists or not is
    the caller's question."""
    configured = (os.environ.get("CLAUDE_CONFIG_DIR") or "").strip()
    base = Path(configured) if configured else Path.home() / ".claude"
    return base / "projects"


def claude_usage() -> bool:
    """Whether this machine has Claude Code session files to read: the projects
    folder is there, as a folder. The Claude Code usage row in
    ``Scripts/Get-OptionalSurfaces.ps1`` (keyed by consts.json ``usage.envFlag``)
    is the same rule, and Tests/fixtures/usage/projects-root.json holds both to
    one table. ``GET /api/env`` carries it; ``GET /api/usage/burn`` is 404 and the
    System page draws no burn tile where it is false. Opens nothing in the folder.
    """
    return claude_projects_root().is_dir()
