#!/usr/bin/env python3
"""Fail if any test file lost assertions against a base commit.

Counts expect( / expectLater( and find.text( / find.textContaining( per
mobile/test file. A wording change should swap the text inside an
assertion, not remove it. Usage (from mobile/): python3 -I tool/test_assert_check.py BASE
"""
import re
import subprocess
import sys

BASE = sys.argv[1]
PATS = {"expect": r"\bexpect(?:Later)?\(", "find.text": r"\bfind\.text(?:Containing)?\("}


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True).stdout


root = git("rev-parse", "--show-toplevel").strip()
paths = [p for p in git("-C", root, "diff", "--name-only", BASE, "--", "mobile/test").splitlines()
         if p.endswith(".dart")]
bad = []
for p in paths:
    a = git("-C", root, "show", f"{BASE}:{p}")
    try:
        b = open(f"{root}/{p}").read()
    except FileNotFoundError:
        b = ""
    for name, pat in PATS.items():
        na, nb = len(re.findall(pat, a)), len(re.findall(pat, b))
        flag = "LOST" if nb < na else "ok"
        print(f"{flag:4} {p}: {name} {na} -> {nb}")
        if nb < na:
            bad.append(p)
sys.exit(1 if bad else 0)
