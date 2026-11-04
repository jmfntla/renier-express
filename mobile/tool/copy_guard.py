#!/usr/bin/env python3
"""Copy guard: review gate for the admin plain-language pass.

The reskin guard forbids any string change. This pass changes wording on
purpose, so this gate splits a diff against a base commit into:

- STRING deltas (reported for review, never a failure), and
- BEHAVIOUR deltas: keys, callbacks, navigation, provider calls,
  setState/await/async, control flow, semantics and input settings
  (the reskin guard's fingerprint). These fail unless the file is listed
  with --behaviour, i.e. the phase brief allowed behaviour work there.

It also fails on a changed path outside mobile/lib, mobile/test, mobile/tool
and docs/, and on any change to mobile/lib/config/test_keys.dart unless
--allow-keys is passed.

Usage (from mobile/):
  python3 -I tool/copy_guard.py BASE [--behaviour PATH ...] [--allow-keys]
                                     [--strings-only]
PATH is repo-relative (mobile/lib/...). Exit 0 = clean, 1 = violations.
"""
import argparse
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "reskin_guard", os.path.join(HERE, "reskin_guard.py"))
rg = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rg)

ALLOWED_PREFIXES = ("mobile/lib/", "mobile/test/", "mobile/tool/",
                    "mobile/test_visual/", "docs/")
KEYS_FILE = "mobile/lib/config/test_keys.dart"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("base")
    ap.add_argument("--behaviour", nargs="*", default=[])
    ap.add_argument("--allow-keys", action="store_true")
    ap.add_argument("--strings-only", action="store_true",
                    help="print only the string deltas")
    args = ap.parse_args()

    root = rg.git("rev-parse", "--show-toplevel").strip()
    changed = [l for l in rg.git("-C", root, "diff", "--name-only",
                                 args.base, "--").splitlines() if l]
    untracked = [l for l in rg.git("-C", root, "ls-files", "--others",
                                   "--exclude-standard").splitlines() if l]
    problems, report = [], []
    for path in sorted(set(changed + untracked)):
        if not path.startswith(ALLOWED_PREFIXES):
            problems.append(f"PATH   {path}: outside the allowed areas")
        if path == KEYS_FILE and not args.allow_keys:
            problems.append(f"KEYS   {path}: test keys changed")
    for path in sorted(set(changed + untracked)):
        if not (path.startswith("mobile/lib/") and path.endswith(".dart")):
            continue
        base_src = rg.git("-C", root, "show", f"{args.base}:{path}")
        try:
            head_src = open(f"{root}/{path}").read()
        except FileNotFoundError:
            head_src = ""
        a, b = rg.fingerprint(base_src), rg.fingerprint(head_src)
        removed = sorted((a["string"] - b["string"]).elements())
        added = sorted((b["string"] - a["string"]).elements())
        if removed or added:
            report.append(f"\n## {path}")
            report += [f"  - {s}" for s in removed]
            report += [f"  + {s}" for s in added]
        if args.strings_only:
            continue
        for cat in sorted((set(a) | set(b)) - {"string"}):
            for tok in sorted(set(a[cat]) | set(b[cat])):
                delta = b[cat][tok] - a[cat][tok]
                if not delta:
                    continue
                line = (f"BEHAV  {path}: {cat} {tok!r} "
                        f"base={a[cat][tok]} branch={b[cat][tok]}")
                if path in args.behaviour:
                    report.append(f"  (allowed) {line}")
                else:
                    problems.append(line)
    print("# String deltas (review)" if report else "# No string deltas")
    print("\n".join(report))
    if problems:
        print("\n# Violations")
        print("\n".join(problems))
        print(f"\n{len(problems)} copy-guard violation(s) against {args.base}")
        return 1
    print(f"\ncopy guard OK against {args.base}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
