"""Every hub route reads a file the same way: the guard that keeps it so.

A route lists a folder through ``hub_files`` and opens a named file through
``file_in_folder`` (agent/core/config.py), so a link in the hub that leads out
of the hub is not served, whichever route is asked. This suite reads every
module under ``agent/`` (an AST walk, not a grep) and fails on the two shapes
that would let a new route skip the helper:

1. **A folder listed directly** -- ``.iterdir()``, ``.glob()``, ``.rglob()``,
   ``.walk()``, ``os.scandir``, ``os.listdir``, ``os.walk`` -- anywhere but
   the helpers themselves. Call ``hub_files(folder, root)`` instead.
2. **A file read from a path the function made itself** -- ``.read_text()``,
   ``.read_bytes()``, ``.open()``, ``open()``, ``FileResponse()`` on a path that
   is not one of: a parameter of the function (its caller handed it over); a
   name every binding of which comes from ``hub_files`` or ``file_in_folder``
   (or a loop over one); or an expression rooted in a module constant in
   capitals (the package's own files and the config files -- the hub is
   resolved per call and is never a constant). Call ``file_in_folder(folder,
   name, root)`` and read what it returns.

The allow-list is short and each entry says why the folder is not the hub's:
the machine's own folders (logs, test history, the cache, the temp folder) and
the one route that keeps its own containment check. A new entry needs the
same: a reason a reader can check.

Run:  python3 -m pytest Tests/test_hub_reads_guard.py
"""

import ast
import sys
import unittest
from pathlib import Path

PKG_ROOT = Path(__file__).resolve().parents[1]
AGENT = PKG_ROOT / "agent"

LISTING_ATTRS = {"iterdir", "glob", "rglob", "walk"}
LISTING_OS = {"scandir", "listdir", "walk"}
READ_ATTRS = {"read_text", "read_bytes", "open"}
HELPERS = {"hub_files", "file_in_folder"}
# The helpers, and every function under agent/ whose every return is a helper's
# answer (or None): ``_session_location`` returning ``file_in_folder``'s file is
# as good as calling it. Filled by ``_sources()`` once per run.
SOURCES: set[str] = set(HELPERS)

# The helpers themselves.
HELPER_HOME = {
    ("agent/core/config.py", "file_in_folder"),
    ("agent/core/config.py", "hub_files"),
    ("agent/core/config.py", "scan"),
}

# (file, function): why the folder is not one of the hub's.
ALLOW = {
    ("agent/app.py", "spa_fallback"): "the web build's own folder in the package, held inside it by its own check",
    ("agent/core/assets.py", "sweep_stale_uploads"): "the machine's temp folder, where uploads wait",
    ("agent/core/assets.py", "get_asset"): (
        "a Space's assets/ by two names; resolved, then held inside that assets/ folder by its own check"
    ),
    ("agent/core/config.py", "read_hub_manifest"): (
        "hub.json, the hub's configuration: read by the config loader the CLI mirrors, not served by a route"
    ),
    ("agent/core/disk_cache.py", "get_json"): "the agent's cache folder on this machine",
    ("agent/core/disk_cache.py", "get_text"): "the agent's cache folder on this machine",
    ("agent/core/disk_cache.py", "prune_folder"): "the agent's cache folder on this machine",
    ("agent/core/log.py", "get_log_entries"): "the machine's own log folder",
    ("agent/core/log.py", "_parse_test_log"): "the machine's own test log",
    ("agent/core/log.py", "_load_machine_summaries"): "the machine's test-history folder, never the hub",
    ("agent/core/log_writer.py", "write_log"): "the machine's own log file (a write)",
    ("agent/studio/ledger.py", "_forget_removed"): "the agent's cache folder on this machine",
    ("agent/solitaire/org.py", "org_presets"): "the package's samples/org-presets/, or a folder a test names",
}


def _rel(path: Path) -> str:
    return path.relative_to(PKG_ROOT).as_posix()


def _call_name(node: ast.AST) -> str:
    if isinstance(node, ast.Call):
        f = node.func
        if isinstance(f, ast.Name):
            return f.id
        if isinstance(f, ast.Attribute):
            return f.attr
    return ""


def _has_helper_call(node: ast.AST) -> bool:
    for n in ast.walk(node):
        if _call_name(n) in SOURCES:
            return True
        # asyncio.to_thread(fn, ...) is a call to fn.
        if _call_name(n) == "to_thread" and n.args and isinstance(n.args[0], ast.Name) and n.args[0].id in SOURCES:
            return True
    return False


def _targets(node: ast.AST) -> list[str]:
    """The names an assignment target binds (not a name read inside a subscript)."""
    return [n.id for n in ast.walk(node) if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store)]


class _Function:
    """One function's parameters and how each local name is bound."""

    def __init__(self, fn: ast.AST):
        self.params: set[str] = set()
        args = fn.args
        for a in [*args.posonlyargs, *args.args, *args.kwonlyargs]:
            self.params.add(a.arg)
        if args.vararg:
            self.params.add(args.vararg.arg)
        if args.kwarg:
            self.params.add(args.kwarg.arg)
        # name -> the expressions it is bound from; a loop target is bound from
        # its iterable.
        self.bindings: dict[str, list[ast.AST]] = {}
        for node in ast.walk(fn):
            if isinstance(node, (ast.Assign, ast.AnnAssign)) and node.value is not None:
                targets = node.targets if isinstance(node, ast.Assign) else [node.target]
                for t in targets:
                    for name in _targets(t):
                        self.bindings.setdefault(name, []).append(node.value)
            elif isinstance(node, (ast.For, ast.comprehension)):
                for name in _targets(node.target):
                    self.bindings.setdefault(name, []).append(node.iter)
            elif isinstance(node, ast.NamedExpr):
                self.bindings.setdefault(node.target.id, []).append(node.value)
            elif (
                isinstance(node, ast.Call)
                and isinstance(node.func, ast.Attribute)
                and node.func.attr in ("append", "extend")
                and isinstance(node.func.value, ast.Name)
                and node.args
            ):
                # rows.append(x) binds rows from x.
                self.bindings.setdefault(node.func.value.id, []).append(node.args[0])
        # An empty list, dict or set says nothing about what a name will hold.
        for name, values in self.bindings.items():
            self.bindings[name] = [v for v in values if not _empty(v)] or values

    def checked(self, expr: ast.AST, *, params: bool = True, seen: frozenset = frozenset()) -> bool:
        """Whether ``expr`` is a path the rule accepts: from a helper, rooted in
        a module constant, or (for a read, ``params``) a parameter."""
        if _has_helper_call(expr):
            return True
        if isinstance(expr, ast.Name):
            if expr.id.isupper() or (params and expr.id in self.params):
                return True
            bound = self.bindings.get(expr.id)
            if not bound or expr.id in seen:
                return False
            return all(self.checked(b, params=params, seen=seen | {expr.id}) for b in bound)
        # A path built from a parameter is the function's own: only a parameter
        # read as it was handed over passes.
        if isinstance(expr, ast.BinOp):
            return self.checked(expr.left, params=False, seen=seen)
        if isinstance(expr, ast.Attribute):
            return self.checked(expr.value, params=False, seen=seen)
        if isinstance(expr, ast.IfExp):
            return all(self.checked(e, params=params, seen=seen) for e in (expr.body, expr.orelse))
        if isinstance(expr, ast.BoolOp):
            return all(self.checked(e, params=params, seen=seen) for e in expr.values)
        if isinstance(expr, ast.Await):
            return self.checked(expr.value, params=params, seen=seen)
        if isinstance(expr, ast.Tuple):
            # A row of fields: its path is one of them (positions are not tracked).
            return any(self.checked(e, params=params, seen=seen) for e in expr.elts)
        if isinstance(expr, ast.List):
            return bool(expr.elts) and all(self.checked(e, params=params, seen=seen) for e in expr.elts)
        if isinstance(expr, (ast.ListComp, ast.GeneratorExp)):
            return self.checked(expr.elt, params=params, seen=seen) or any(
                self.checked(g.iter, params=params, seen=seen) for g in expr.generators
            )
        if isinstance(expr, ast.Call) and _call_name(expr) in ("Path", "str", "sorted", "list") and expr.args:
            return self.checked(expr.args[0], params=params, seen=seen)
        if isinstance(expr, ast.Call) and isinstance(expr.func, ast.Attribute):
            # A method of a constant-rooted folder (``REPO_ROOT.glob(...)``) lists that folder.
            return self.checked(expr.func.value, params=False, seen=seen)
        return False


def _own_nodes(fn: ast.AST):
    """The nodes of ``fn``'s body, not of a function nested in it (that one is
    walked, and allowed or not, under its own name)."""
    stack = list(ast.iter_child_nodes(fn))
    while stack:
        node = stack.pop()
        yield node
        if not isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)):
            stack.extend(ast.iter_child_nodes(node))


def _functions() -> list[tuple[str, ast.AST]]:
    out = []
    for path in sorted(AGENT.rglob("*.py")):
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=_rel(path))
        out += [(_rel(path), fn) for fn in ast.walk(tree) if isinstance(fn, (ast.FunctionDef, ast.AsyncFunctionDef))]
    return out


def _sources() -> None:
    """Grow SOURCES to a fixpoint: a function all of whose returns are checked."""
    functions = _functions()
    while True:
        grown = False
        for _rel_path, fn in functions:
            if fn.name in SOURCES:
                continue
            returns = [n for n in _own_nodes(fn) if isinstance(n, ast.Return)]
            values = [r.value for r in returns if r.value is not None and not _is_none(r.value) and not _empty(r.value)]
            if not values:
                continue
            scope = _Function(fn)
            if all(scope.checked(v, params=False) for v in values):
                SOURCES.add(fn.name)
                grown = True
        if not grown:
            return


def _empty(node: ast.AST) -> bool:
    if isinstance(node, (ast.List, ast.Tuple, ast.Set)):
        return not node.elts
    if isinstance(node, ast.Dict):
        return not node.keys
    return isinstance(node, ast.Call) and _call_name(node) in ("list", "dict", "set") and not node.args


def _is_none(node: ast.AST) -> bool:
    return isinstance(node, ast.Constant) and node.value is None


def _tree_findings(tree: ast.AST, rel: str) -> list[str]:
    """Each place in one module that lists or reads around the helper."""
    out: list[str] = []
    for fn in ast.walk(tree):
        if not isinstance(fn, (ast.FunctionDef, ast.AsyncFunctionDef)):
            continue
        key = (rel, fn.name)
        if key in HELPER_HOME or key in ALLOW:
            continue
        scope = _Function(fn)
        for node in _own_nodes(fn):
            if not isinstance(node, ast.Call):
                continue
            f = node.func
            where = f"{rel}:{node.lineno} ({fn.name})"
            is_os = isinstance(f, ast.Attribute) and isinstance(f.value, ast.Name) and f.value.id == "os"
            if is_os and f.attr in LISTING_OS:
                out.append(f"{where}: os.{f.attr} lists a folder -- call hub_files(folder, root) instead")
            elif is_os:
                continue
            # A package folder (rooted in a constant) is not the hub's; a
            # parameter is not enough here -- a caller can hand in a hub folder.
            elif isinstance(f, ast.Attribute) and f.attr in LISTING_ATTRS:
                if not scope.checked(f.value, params=False):
                    out.append(f"{where}: .{f.attr}() lists a folder -- call hub_files(folder, root) instead")
            elif isinstance(f, ast.Attribute) and f.attr in READ_ATTRS:
                if not scope.checked(f.value):
                    out.append(
                        f"{where}: .{f.attr}() reads a path this function built -- take it from "
                        "file_in_folder(folder, name, root) or hub_files(folder, root) instead"
                    )
            elif (
                isinstance(f, ast.Name)
                and f.id in ("open", "FileResponse")
                and node.args
                and not scope.checked(node.args[0])
            ):
                out.append(
                    f"{where}: {f.id}() opens a path this function built -- take it from "
                    "file_in_folder(folder, name, root) or hub_files(folder, root) instead"
                )
    return out


def findings() -> list[str]:
    _sources()
    out: list[str] = []
    for path in sorted(AGENT.rglob("*.py")):
        rel = _rel(path)
        out += _tree_findings(ast.parse(path.read_text(encoding="utf-8"), filename=rel), rel)
    return out


class EveryHubRouteReadsAFileTheSameWay(unittest.TestCase):
    def test_no_module_lists_or_reads_a_hub_folder_around_the_helper(self):
        found = findings()
        self.assertEqual(found, [], "\n" + "\n".join(found))

    def test_every_allow_list_entry_names_a_function_that_exists(self):
        names = set()
        for path in AGENT.rglob("*.py"):
            tree = ast.parse(path.read_text(encoding="utf-8"))
            names |= {
                (_rel(path), n.name) for n in ast.walk(tree) if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef))
            }
        self.assertEqual(sorted(set(ALLOW) - names), [], "an allow-list entry names no function")
        self.assertTrue(all(reason.strip() for reason in ALLOW.values()))

    def test_the_guard_sees_each_shape(self):
        """A scratch module with each shape the rule refuses, and each it allows."""
        source = """
import os
from pathlib import Path
REPO = Path(".")

def lists(folder):
    return list(folder.iterdir()) + list(folder.glob("*.md")) + os.listdir(folder)

def builds_and_reads(hub):
    path = hub / "resume.md"
    return path.read_text()

def reads_a_param(path):
    return path.read_text()

def reads_from_the_helper(folder, root):
    f = file_in_folder(folder, "x.md", root)
    return [p.read_text() for p in hub_files(folder, root)] + [f.read_text()]

def reads_a_constant():
    return (REPO / "x.json").read_text()

def opens_a_built_path(hub):
    return open(hub / "x.md")
"""
        _sources()
        hits = [line.split(": ", 1)[0] for line in _tree_findings(ast.parse(source), "scratch.py")]
        self.assertEqual(
            hits,
            [
                "scratch.py:7 (lists)",
                "scratch.py:7 (lists)",
                "scratch.py:7 (lists)",
                "scratch.py:11 (builds_and_reads)",
                "scratch.py:24 (opens_a_built_path)",
            ],
        )


if __name__ == "__main__":
    sys.exit(unittest.main())
