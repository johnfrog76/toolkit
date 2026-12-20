"""Every hub route reads a file the same way: the guard that keeps it so.

A route lists a folder through ``hub_files`` and opens a named file through
``file_in_folder`` (agent/core/config.py), so a link in the hub that leads out
of the hub is not served, whichever route is asked. This suite reads every
module under ``agent/`` (an AST walk, not a grep) and fails on the two shapes
that would let a new route skip the helper:

1. **A folder listed directly** -- ``.iterdir()``, ``.glob()``, ``.rglob()``,
   ``.walk()``, ``os.scandir``, ``os.listdir``, ``os.walk`` -- anywhere but
   the helpers themselves, unless the folder is rooted in a module constant.
   Call ``hub_files(folder, root)`` instead.
2. **A file read from a path the function made itself** -- ``.read_text()``,
   ``.read_bytes()``, ``.open()``, ``open()``, ``os.open()``, ``FileResponse()``
   on a path that is not one of: a parameter of the function, read as it was
   handed over; the answer of ``hub_files`` or ``file_in_folder`` itself, or a
   name bound only to one (a loop over one included) -- never a path built from
   one, such as its ``.parent``; or an expression rooted in a module constant
   (a name in capitals bound at module level, or ``__file__``: the package's
   own files and the config files -- the hub is resolved per call and is never
   a constant). Call ``file_in_folder(folder, name, root)`` and read what it
   returns.

Function bodies, the lambdas inside them and module-level code are all walked;
a nested function reads its enclosing function's names as that function binds
them, and a function every return of which is a helper's answer counts as a
helper. The guard is a net, not a proof: it cannot see a path built in one
function and handed to another that reads its parameter, nor a read through
``shutil``, ``sqlite3``, ``zipfile`` or a stat such as ``os.stat``.

The allow-list is short and each entry says why the folder is not the hub's:
the machine's own folders (logs, test history, the cache, the temp folder),
``hub.json`` (configuration), and the two routes that keep their own
containment check. A new entry needs the same: a reason a reader can check.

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
HELPER_HOME = {("agent/core/config.py", "file_in_folder"), ("agent/core/config.py", "hub_files")}

# (file, function): why the folder is not one of the hub's.
ALLOW = {
    ("agent/app.py", "spa_fallback"): "the web build's own folder in the package, held inside it by its own check",
    ("agent/core/assets.py", "sweep_stale_uploads"): "the machine's temp folder, where uploads wait",
    ("agent/core/assets.py", "get_asset"): (
        "a Space's assets/ by two names; resolved, then held inside that assets/ folder by its own check"
    ),
    ("agent/core/config.py", "disk_case"): (
        "the hub rule's own case comparison: it reads the names along a path to spell them as the disk does, "
        "and opens no file"
    ),
    ("agent/core/config.py", "read_hub_manifest"): (
        "hub.json, the hub's configuration: read by the config loader the CLI mirrors, not served by a route"
    ),
    ("agent/core/disk_cache.py", "get_json"): "the agent's cache folder on this machine",
    ("agent/core/disk_cache.py", "get_text"): "the agent's cache folder on this machine",
    ("agent/core/disk_cache.py", "prune_folder"): "the agent's cache folder on this machine",
    ("agent/core/git_history.py", "_is_shallow"): (
        "a clone's own git directory (its .git file and commondir), which holds no hub file"
    ),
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


def _name(node: ast.AST) -> str:
    return node.id if isinstance(node, ast.Name) else ""


def _source_call(node: ast.AST) -> bool:
    """A call whose answer IS a helper's: a source, or asyncio.to_thread(source, ...)."""
    if not isinstance(node, ast.Call):
        return False
    if _call_name(node) in SOURCES:
        return True
    return _call_name(node) == "to_thread" and bool(node.args) and _name(node.args[0]) in SOURCES


def _targets(node: ast.AST) -> list[str]:
    """The names an assignment target binds (not a name read inside a subscript)."""
    return [n.id for n in ast.walk(node) if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store)]


def _empty(node: ast.AST) -> bool:
    if isinstance(node, (ast.List, ast.Tuple, ast.Set)):
        return not node.elts
    if isinstance(node, ast.Dict):
        return not node.keys
    return isinstance(node, ast.Call) and _call_name(node) in ("list", "dict", "set") and not node.args


def _is_none(node: ast.AST) -> bool:
    return isinstance(node, ast.Constant) and node.value is None


def _module_constants(tree: ast.Module) -> set[str]:
    """Names in capitals bound at a module's top level, by assignment or import, and ``__file__``."""
    out = {"__file__"}
    for node in tree.body:
        if isinstance(node, (ast.Assign, ast.AnnAssign)):
            targets = node.targets if isinstance(node, ast.Assign) else [node.target]
            out |= {n for t in targets for n in _targets(t) if n.isupper()}
        elif isinstance(node, (ast.Import, ast.ImportFrom)):
            out |= {(a.asname or a.name).split(".")[0] for a in node.names if (a.asname or a.name).isupper()}
    return out


def _own_nodes(owner: ast.AST):
    """The nodes of a function's body (or a module's), lambdas in it included,
    not of a function nested in it: that one is walked under its own name."""
    stack = list(ast.iter_child_nodes(owner))
    while stack:
        node = stack.pop()
        yield node
        if not isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            stack.extend(ast.iter_child_nodes(node))


class _Scope:
    """One function's (or the module's) parameters and how each name is bound there."""

    def __init__(self, owner: ast.AST, constants: set[str], parent: "_Scope | None" = None):
        self.constants = constants
        self.parent = parent
        self.params: set[str] = set()
        nodes = list(_own_nodes(owner))
        if isinstance(owner, (ast.FunctionDef, ast.AsyncFunctionDef)):
            args = owner.args
            self.params |= {a.arg for a in [*args.posonlyargs, *args.args, *args.kwonlyargs]}
            self.params |= {a.arg for a in (args.vararg, args.kwarg) if a}
        for node in nodes:
            if isinstance(node, ast.Lambda):
                # A lambda's own arguments are handed over, as a parameter is.
                self.params |= {a.arg for a in node.args.args}
        # name -> the expressions it is bound from; a loop target from its iterable.
        self.bindings: dict[str, list[ast.AST]] = {}
        for node in nodes:
            if isinstance(node, (ast.Assign, ast.AnnAssign)) and node.value is not None:
                targets = node.targets if isinstance(node, ast.Assign) else [node.target]
                for t in targets:
                    for name in _targets(t):
                        self.bindings.setdefault(name, []).append(node.value)
            elif isinstance(node, (ast.For, ast.AsyncFor, ast.comprehension)):
                for name in _targets(node.target):
                    self.bindings.setdefault(name, []).append(node.iter)
            elif isinstance(node, ast.NamedExpr):
                self.bindings.setdefault(node.target.id, []).append(node.value)
            elif isinstance(node, ast.withitem) and node.optional_vars is not None:
                for name in _targets(node.optional_vars):
                    self.bindings.setdefault(name, []).append(node.context_expr)
            elif (
                isinstance(node, ast.Call)
                and isinstance(node.func, ast.Attribute)
                and node.func.attr in ("append", "extend")
                and _name(node.func.value)
                and node.args
            ):
                # rows.append(x) binds rows from x.
                self.bindings.setdefault(node.func.value.id, []).append(node.args[0])
        # An empty list, dict or set says nothing about what a name will hold.
        for name, values in self.bindings.items():
            self.bindings[name] = [v for v in values if not _empty(v)] or values

    def _resolve(self, name: str, test, seen: frozenset) -> bool | None:
        """``test`` over every binding of ``name``, here or in an enclosing
        function; None when it is a parameter or bound nowhere."""
        if self.parent is None and name in self.constants:
            return None  # a module constant: the caller asks the constants
        if name in self.bindings:
            return name not in seen and all(test(b, seen | {name}) for b in self.bindings[name])
        if name in self.params or self.parent is None:
            return None
        return self.parent._resolve(name, test, seen)

    def _param(self, name: str) -> bool:
        if name in self.bindings:
            return False
        return name in self.params or (self.parent is not None and self.parent._param(name))

    def is_result(self, expr: ast.AST, seen: frozenset = frozenset()) -> bool:
        """``expr`` IS a helper's answer (or an element of one), never a path built from it."""
        if _source_call(expr):
            return True
        if isinstance(expr, ast.Await):
            return self.is_result(expr.value, seen)
        if isinstance(expr, ast.Call) and _call_name(expr) in ("sorted", "list", "reversed") and expr.args:
            return self.is_result(expr.args[0], seen)
        if isinstance(expr, ast.Tuple):
            # A row of fields: its path is one of them (positions are not tracked).
            return any(self.is_result(e, seen) for e in expr.elts)
        if isinstance(expr, (ast.ListComp, ast.GeneratorExp)):
            # [f for f in hub_files(...)] is the helper's answer; [f.parent for ...] is not.
            for g in expr.generators:
                if _name(expr.elt) and _name(expr.elt) in _targets(g.target):
                    return self.is_result(g.iter, seen)
            return self.is_result(expr.elt, seen)
        if isinstance(expr, ast.IfExp):
            return all(self.is_result(e, seen) or _is_none(e) for e in (expr.body, expr.orelse))
        if isinstance(expr, ast.BoolOp):
            return all(self.is_result(e, seen) for e in expr.values)
        if isinstance(expr, ast.Name):
            return bool(self._resolve(expr.id, self.is_result, seen))
        return False

    def const_rooted(self, expr: ast.AST, seen: frozenset = frozenset()) -> bool:
        """``expr`` is built from a module constant: one of the package's own files."""
        if isinstance(expr, ast.Name):
            found = self._resolve(expr.id, self.const_rooted, seen)
            if found is not None:
                return found
            return expr.id in self.constants and not self._param(expr.id)
        if isinstance(expr, ast.BinOp):
            return self.const_rooted(expr.left, seen)
        if isinstance(expr, ast.Attribute):
            return self.const_rooted(expr.value, seen)
        if isinstance(expr, (ast.IfExp,)):
            return all(self.const_rooted(e, seen) for e in (expr.body, expr.orelse))
        if isinstance(expr, ast.BoolOp):
            return all(self.const_rooted(e, seen) for e in expr.values)
        if isinstance(expr, (ast.Tuple, ast.List)):
            return bool(expr.elts) and all(self.const_rooted(e, seen) for e in expr.elts)
        if isinstance(expr, (ast.ListComp, ast.GeneratorExp)):
            return self.const_rooted(expr.elt, seen)
        if isinstance(expr, ast.Call) and _call_name(expr) in ("Path", "str", "sorted", "list") and expr.args:
            return self.const_rooted(expr.args[0], seen)
        if isinstance(expr, ast.Call) and isinstance(expr.func, ast.Attribute):
            # A method of a constant-rooted folder (``REPO_ROOT.glob(...)``) lists that folder.
            return self.const_rooted(expr.func.value, seen)
        return False

    def readable(self, expr: ast.AST, seen: frozenset = frozenset()) -> bool:
        """A parameter as handed over, a helper's answer, or a constant-rooted path --
        or a name bound only to one of those."""
        if isinstance(expr, ast.Name) and self._param(expr.id):
            return True
        if self.is_result(expr, seen) or self.const_rooted(expr, seen):
            return True
        if isinstance(expr, ast.IfExp):
            return all(self.readable(e, seen) for e in (expr.body, expr.orelse))
        if isinstance(expr, ast.Call) and _call_name(expr) in ("Path", "str") and expr.args:
            return self.readable(expr.args[0], seen)
        return isinstance(expr, ast.Name) and bool(self._resolve(expr.id, self.readable, seen))


def _modules() -> list[tuple[str, ast.Module]]:
    return [(_rel(p), ast.parse(p.read_text(encoding="utf-8"), filename=_rel(p))) for p in sorted(AGENT.rglob("*.py"))]


def _scopes(tree: ast.Module) -> list[tuple[ast.AST, _Scope]]:
    """(the module, its scope) and (function, its scope) for every function in
    it, each nested one under its enclosing function's scope."""
    constants = _module_constants(tree)
    top = _Scope(tree, constants)
    out: list[tuple[ast.AST, _Scope]] = [(tree, top)]

    def visit(node: ast.AST, parent: _Scope) -> None:
        for child in ast.iter_child_nodes(node):
            if isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef)):
                scope = _Scope(child, constants, parent)
                out.append((child, scope))
                visit(child, scope)
            else:
                visit(child, parent)

    visit(tree, top)
    return out


def _sources() -> None:
    """Grow SOURCES to a fixpoint: a function all of whose returns are a helper's answer."""
    scoped = [pair for _rel_path, tree in _modules() for pair in _scopes(tree)]
    while True:
        grown = False
        for owner, scope in scoped:
            if not isinstance(owner, (ast.FunctionDef, ast.AsyncFunctionDef)) or owner.name in SOURCES:
                continue
            returns = [n for n in _own_nodes(owner) if isinstance(n, ast.Return)]
            values = [r.value for r in returns if r.value is not None and not _is_none(r.value) and not _empty(r.value)]
            if values and all(scope.is_result(v) for v in values):
                SOURCES.add(owner.name)
                grown = True
        if not grown:
            return


READ_HINT = "take it from file_in_folder(folder, name, root) or hub_files(folder, root) instead"
LIST_HINT = "call hub_files(folder, root) instead"


def _tree_findings(tree: ast.Module, rel: str) -> list[str]:
    """Each place in one module that lists or reads around the helper."""
    out: list[str] = []
    for owner, scope in _scopes(tree):
        name = getattr(owner, "name", "<module>")
        if (rel, name) in HELPER_HOME or (rel, name) in ALLOW:
            continue
        for node in _own_nodes(owner):
            if not isinstance(node, ast.Call):
                continue
            f = node.func
            where = f"{rel}:{node.lineno} ({name})"
            is_os = isinstance(f, ast.Attribute) and _name(f.value) == "os"
            if is_os and f.attr in LISTING_OS:
                out.append(f"{where}: os.{f.attr} lists a folder -- {LIST_HINT}")
            elif is_os and f.attr == "open":
                if node.args and not scope.readable(node.args[0]):
                    out.append(f"{where}: os.open() reads a path this function built -- {READ_HINT}")
            elif is_os:
                continue
            # A package folder (rooted in a constant) is not the hub's; a
            # parameter is not enough here -- a caller can hand in a hub folder.
            elif isinstance(f, ast.Attribute) and f.attr in LISTING_ATTRS:
                if not scope.const_rooted(f.value):
                    out.append(f"{where}: .{f.attr}() lists a folder -- {LIST_HINT}")
            elif isinstance(f, ast.Attribute) and f.attr in READ_ATTRS:
                if not scope.readable(f.value):
                    out.append(f"{where}: .{f.attr}() reads a path this function built -- {READ_HINT}")
            elif (
                isinstance(f, ast.Name)
                and f.id in ("open", "FileResponse")
                and node.args
                and not scope.readable(node.args[0])
            ):
                out.append(f"{where}: {f.id}() opens a path this function built -- {READ_HINT}")
    return out


def findings() -> list[str]:
    _sources()
    out: list[str] = []
    for rel, tree in _modules():
        out += _tree_findings(tree, rel)
    return out


SCRATCH = """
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

def a_local_in_capitals(hub):
    ROOT = hub / "x"
    return (ROOT / "y.md").read_text()

def built_from_a_helper(folder, root):
    return (file_in_folder(folder, "x.md", root).parent / "other.md").read_text()

def reads_in_a_lambda(hub):
    return sorted([hub], key=lambda h: (h / "x.md").read_text())

def os_opens(hub):
    return os.open(hub / "x.md", os.O_RDONLY)

def next_to_this_file():
    here = Path(__file__).parent
    return (here / "x.json").read_text()

def outer(folder, root):
    f = file_in_folder(folder, "x.md", root)

    def inner():
        return f.read_text()

    return inner()

(REPO / "a.json").read_text()
(Path.home() / "b.json").read_text()
"""


class EveryHubRouteReadsAFileTheSameWay(unittest.TestCase):
    def test_no_module_lists_or_reads_a_hub_folder_around_the_helper(self):
        found = findings()
        self.assertEqual(found, [], "\n" + "\n".join(found))

    def test_every_allow_list_entry_names_a_function_that_exists(self):
        names = set()
        for rel, tree in _modules():
            names |= {(rel, n.name) for n in ast.walk(tree) if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef))}
        self.assertEqual(sorted(set(ALLOW) - names), [], "an allow-list entry names no function")
        self.assertTrue(all(reason.strip() for reason in ALLOW.values()))

    def test_the_guard_sees_each_shape(self):
        """A scratch module with each shape the rule refuses, and each it allows."""
        _sources()
        hits = sorted(line.split(": ", 1)[0] for line in _tree_findings(ast.parse(SCRATCH), "scratch.py"))
        self.assertEqual(
            hits,
            sorted(
                [
                    "scratch.py:7 (lists)",
                    "scratch.py:7 (lists)",
                    "scratch.py:7 (lists)",
                    "scratch.py:11 (builds_and_reads)",
                    "scratch.py:24 (opens_a_built_path)",
                    "scratch.py:28 (a_local_in_capitals)",
                    "scratch.py:31 (built_from_a_helper)",
                    "scratch.py:34 (reads_in_a_lambda)",
                    "scratch.py:37 (os_opens)",
                    "scratch.py:52 (<module>)",
                ]
            ),
        )


if __name__ == "__main__":
    sys.exit(unittest.main())
