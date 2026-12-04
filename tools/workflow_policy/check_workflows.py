"""Supply-chain rules for GitHub Actions workflows.

Every action is pinned to a full commit SHA (a moved tag can't change what
runs), every workflow says which token permissions it needs (nothing falls
back to a repository default), and no workflow uses pull_request_target,
which runs with secrets on code from forks.

Usage: python3 check_workflows.py [DIR]   (default: .github)

Checks workflows and local actions (action.yml) under DIR, recursively.
The rule is about every action that runs, so a third-party action that
itself uses another action by tag can't be used either: GitHub refuses it
when the repository requires pinned actions.
"""

import pathlib
import re
import sys

USES = re.compile(r"^\s*-?\s*uses:\s*([^\s#]+)")
PINNED = re.compile(r"^[\w.-]+/[\w./-]+@[0-9a-f]{40}$")
JOB = re.compile(r"^  ([A-Za-z_][\w-]*):\s*$")
FORBIDDEN_EVENTS = ("pull_request_target",)


def check_text(name, text):
    problems = []
    lines = text.splitlines()
    for n, line in enumerate(lines, 1):
        m = USES.match(line)
        if m:
            ref = m.group(1).strip("'\"")
            if not ref.startswith("./") and not PINNED.match(ref):
                problems.append(f"{name}:{n}: {ref} is not pinned to a full commit SHA")
    for event in FORBIDDEN_EVENTS:
        if re.search(rf"^\s*{event}\s*:|^on:\s*\[?.*\b{event}\b", text, re.M):
            problems.append(f"{name}: uses {event}")
    if not re.search(r"^permissions:", text, re.M):
        # Then every job needs its own permissions.
        in_jobs, job, has = False, None, {}
        for line in lines:
            if re.match(r"^jobs:\s*$", line):
                in_jobs = True
                continue
            if in_jobs and re.match(r"^\S", line):
                in_jobs = False
            if not in_jobs:
                continue
            m = JOB.match(line)
            if m:
                job = m.group(1)
                has.setdefault(job, False)
            elif job and re.match(r"^    permissions:", line):
                has[job] = True
        for job, ok in has.items():
            if not ok:
                problems.append(f"{name}: job {job} has no permissions (and the workflow has none)")
    return problems


def check_dir(path):
    problems = []
    for f in sorted(pathlib.Path(path).rglob("*.y*ml")):
        problems += check_text(f.name, f.read_text())
    return problems


def main(argv):
    path = argv[1] if len(argv) > 1 else ".github"
    problems = check_dir(path)
    for p in problems:
        print(f"::error::{p}")
    if not problems:
        print(f"Workflows in {path} follow the rules.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
