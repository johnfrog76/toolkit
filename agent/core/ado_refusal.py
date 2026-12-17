"""What the Azure DevOps probe was told: reachable, a refused sign-in, or unreachable.

The tier probe asks ``az devops project list``. An organization that refuses the
identity answers in words -- a ``TF400813`` or ``AADSTS<digits>`` code, a 401 said
as a status, or its sign-in page where JSON was asked for -- and that is a
different next step from a service that did not answer: sign in again, check the
Space's tenant, or use a personal access token.

The rule is the CLI's (``Get-P20AdoProbeVerdict``, ``Scripts/Get-AdoToken.ps1``),
and both read its patterns and words from ``consts.json``'s ``signIn`` block, so
``tkEnv``'s ADO Add-on row and ``/env``'s ``checks.adoReachable`` say one refusal in
one sentence. ``Tests/fixtures/ado-refusal/table.json`` holds the two to one table.
"""

from . import consts

# The refusals that signing in again does NOT fix: the identity is not authorised in the
# organization, and a personal account in the wrong tenant. Their next step is the Space's
# tenant or a personal access token (consts.json signIn.refusalNextStep), so the sign-in
# strip stays away. Only the agent reads this list.
NOT_FIXED_BY_SIGN_IN = frozenset({"TF400813", "AADSTS50020"})

REACHABLE = "reachable"
REFUSED = "refused"
UNREACHABLE = "unreachable"


def refusal_code(text: str) -> str | None:
    """The refusal ``text`` names: its code, else the 401 status's label, else the
    sign-in page's, else None. A 401 counts only as a status, never as a number in prose."""
    if not text:
        return None
    m = consts.re_ado_refusal_code().search(text)
    if m:
        return m.group(1)
    if consts.re_ado_refusal_status().search(text):
        return consts.ado_refusal_status_label()
    if consts.re_ado_refusal_page().search(text):
        return consts.ado_refusal_page_label()
    return None


def probe_verdict(returncode: int, stdout: str, stderr: str) -> tuple[str, str | None]:
    """(read, code) for what the probe's ``az`` answered. Exit 0 with a project name is
    reachable and never scanned, so a project named after a code is still an answer."""
    if returncode == 0 and (stdout or "").strip():
        return REACHABLE, None
    code = refusal_code(" ".join(part for part in (stdout or "", stderr or "") if part))
    return (REFUSED, code) if code else (UNREACHABLE, None)


def next_step(slug: str) -> str:
    """The next step after a refusal, naming the Space."""
    return consts.ado_refusal_next_step(slug)


def refusal_block(code: str | None, slug: str) -> dict | None:
    """What a response carries for a refused sign-in: ``{code, nextStep}``, else None.
    One shape for /env's tracker row and every route that resolves the tier."""
    return {"code": code, "nextStep": next_step(slug)} if code else None


def refused_tier_label(code: str, slug: str) -> str:
    """The tier label for a refused sign-in -- the CLI's Env Tier line, word for word.
    The Space is named the way the CLI names it: quoted, else "the active Space"."""
    space = f"'{slug}'" if slug else "the active Space"
    return consts.tier_two_label(consts.ado_refusal_tier_why(space, code))


def access_detail(org_url: str, read: str, code: str | None, slug: str) -> str:
    """The tracker row's sentence: connected, refused with its code and next step, or unreachable."""
    name = org_url.rstrip("/").split("/")[-1]
    if read == REACHABLE:
        return consts.ado_connected_detail(name)
    if read == REFUSED and code:
        return consts.ado_refusal_detail(name, code, slug)
    return consts.ado_unreachable_detail(name)
