#!/usr/bin/env python3
"""Reskin guard: fail if the branch changes anything but presentation.

Compares the working tree against a base ref (origin/main by default):

1. Path allowlist -- only theme/screen/widget files, the visual harness,
   design docs and a few reviewed test/build files may differ at all.
2. Per-file behaviour fingerprint for every changed Dart file under
   lib/: the multiset of string literals, test keys, callbacks, navigation
   calls, provider reads/writes, setState/await/async and control-flow
   keywords must be identical to the base. Moving code is fine; adding,
   dropping or editing any of these is reported.

Entries in ALLOWED_FINGERPRINT_DELTAS were reviewed by hand and are
presentation-only (e.g. a widget now wrapped in ExcludeSemantics).

Usage (from mobile/): python3 -I tool/reskin_guard.py [base-ref]
Exit 0 = clean, 1 = violations.
"""
import collections
import re
import subprocess
import sys

BASE = sys.argv[1] if len(sys.argv) > 1 else "origin/main"

ALLOWED_PREFIXES = (
    "mobile/lib/screens/",
    # Status icons/colours live here; the guard's fingerprint still applies.
    "mobile/lib/utils/status_palette.dart",
    "mobile/lib/widgets/",
    "mobile/lib/config/app_theme.dart",
    "mobile/lib/config/design_tokens.dart",
    "mobile/test_visual/",
    "mobile/tool/",
    "docs/design/",
)
# Reviewed one-offs outside the prefixes above.
ALLOWED_FILES = {
    # Geist replaces the old fixture fonts.
    "mobile/test/support/form_test_fonts.dart",
    "mobile/test/fixtures/fonts/README.md",
    "mobile/test/fixtures/fonts/Geist.ttf",
    "mobile/test/fixtures/fonts/Geist-OFL.txt",
    "mobile/test/fixtures/fonts/BeVietnamPro-OFL.txt",
    "mobile/test/fixtures/fonts/BeVietnamPro-Regular.ttf",
    "mobile/test/fixtures/fonts/PlusJakartaSans-OFL.txt",
    "mobile/test/fixtures/fonts/PlusJakartaSans.ttf",
    # AppColors.teal -> AppColors.accent rename, and the unread-tint literal.
    "mobile/test/booking_detail_screen_test.dart",
    "mobile/test/notifications_screen_test.dart",
    # RESKIN_BUILD side-by-side package.
    "mobile/android/app/build.gradle.kts",
    "mobile/android/app/src/main/AndroidManifest.xml",
    "mobile/android/app/google-services.json",
}
# Approved 2026-11-04: icon set changes (Lucide, then back to outlined
# Material). pubspec + lockfile while the package came and went.
ALLOWED_FILES |= {"mobile/pubspec.yaml", "mobile/pubspec.lock"}
# Approved 2026-11-04 behaviour/content changes, with the tests that pin them:
# - web support content (FAQ, privacy, terms, Facebook contacts) -> the
#   terms/FAQ/privacy assertions and the contact-row keys;
# - home header profile photo (one /me request) -> member home's stub repo
#   answers me() locally so the simulated clock is not reset.
ALLOWED_FILES |= {
    "mobile/test/terms_of_service_screen_test.dart",
    "mobile/test/semantics_identifiers_test.dart",
    "mobile/test/member_home_screen_test.dart",
}

# Test files may change ONLY icon references (Icons.x <-> other Icons.x /
# LucideIcons.y) and the lucide import; enforced line by line below.
ICON_RE = re.compile(r"\b(?:Icons|LucideIcons)\.\w+")
ICON_IMPORT = "import 'package:lucide_icons_flutter/lucide_icons.dart';"

# Never allowed, even under an allowed prefix.
FORBIDDEN = ("mobile/lib/config/test_keys.dart",)

BEHAVIOUR_PATTERNS = {
    "key": r"\bTestKeys\.\w+|\bValueKey\b|\bKey\(",
    "callback": r"\bon[A-Z]\w*\s*:",
    "nav": r"\bcontext\.(?:go|push|pop|replace)\w*\b|\bNavigator\.\w+|\bGoRouter\b",
    "provider": r"\bref\.(?:read|watch|listen|invalidate)\b|\.notifier\b",
    "state": r"\bsetState\b|\bawait\b|\basync\b|\bunawaited\b",
    "flow": r"\bif\b|\belse\b|\bswitch\b|\breturn\b|\bfor\b|\bwhile\b|\btry\b|\bcatch\b|\bthrow\b",
    "semantics": r"\bSemantics\(|\bExcludeSemantics\b|\bMergeSemantics\b|\bsemanticsLabel\b|\btooltip\s*:",
    "enabled": r"\benabled\s*:|\bautofocus\s*:|\bvalidator\s*:|\bkeyboardType\s*:|\binputFormatters\s*:|\bmaxLength\s*:|\bmaxLines\s*:",
}
STRING_RE = re.compile(r"""'(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*\"""")
COMMENT_RE = re.compile(r"//[^\n]*")

# file -> {category: {token: allowed_delta}} where delta = branch - base.
ALLOWED_FINGERPRINT_DELTAS = {
    "mobile/lib/widgets/app_ui.dart": {
        # New kit widgets added in this branch carry their own logic; their
        # behaviour is checked by parity, not by this per-file count.
        "*": None,
    },
    # Theme data only: WidgetState resolvers for switch/checkbox colours and
    # colorScheme roles that the token scan mistakes for callbacks.
    "mobile/lib/config/app_theme.dart": {"*": None},
    # The wordmark moved from DashboardBrandBar's default into each home's
    # GreetingHeader(eyebrow:) -- same text, same screen.
    "mobile/lib/screens/admin/admin_home_screen.dart": {
        "string": {"'Renier Express'": 1},
    },
    "mobile/lib/screens/member/member_home_screen.dart": {
        "string": {"'Renier Express'": 1},
    },
    "mobile/lib/screens/rider/rider_home_screen.dart": {
        "string": {"'Renier Express'": 1,
                   # fallback name for the header avatar (initials + photo)
                   "'Rider'": 2},
    },
    # Approved content port from renier-express-web (owner, 2026-11-04).
    "mobile/lib/screens/common/support_screens.dart": {"*": None},
    "mobile/lib/screens/common/terms_of_service_screen.dart": {"*": None},
    # Approved: HomeProfileAvatar (photo with monogram fallback, one /me).
    "mobile/lib/widgets/profile_avatar.dart": {"*": None},
    # Segmented progress: a loop over the steps, and the Semantics wrapper
    # LinearProgressIndicator used to build (role progressBar, 0..100, value).
    "mobile/lib/widgets/booking_steps/booking_step_header.dart": {
        "flow": {"for": 1, "if": 1},
        "semantics": {"Semantics(": 1},
        "string": {"'${((step + 1) / titles.length * 100).round()}'": 1,
                   "'0'": 1, "'100'": 1},
    },
}


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True).stdout


def strip(src):
    src = re.sub(r"^\s*import [^\n]*$", "", src, flags=re.M)
    out = []
    for line in src.splitlines():
        # drop // comments that are not inside a string (good enough here)
        if "//" in line:
            strings = list(STRING_RE.finditer(line))
            idx = line.find("//")
            if not any(m.start() < idx < m.end() for m in strings):
                line = line[:idx]
        out.append(line)
    return "\n".join(out)


def fingerprint(src):
    src = strip(src)
    fp = collections.defaultdict(collections.Counter)
    for s in STRING_RE.findall(src):
        fp["string"][s] += 1
    code = STRING_RE.sub("''", src)
    for cat, pat in BEHAVIOUR_PATTERNS.items():
        for tok in re.findall(pat, code):
            fp[cat][re.sub(r"\s+", "", tok)] += 1
    return fp


def main():
    root = git("rev-parse", "--show-toplevel").strip()
    changed = [
        l for l in git("-C", root, "diff", "--name-only", BASE, "--").splitlines() if l
    ]
    untracked = [
        l
        for l in git("-C", root, "ls-files", "--others", "--exclude-standard").splitlines()
        if l
    ]
    problems = []
    for path in sorted(set(changed + untracked)):
        if path.startswith("mobile/test/") and path.endswith(".dart") and path not in ALLOWED_FILES:
            base_src = git("-C", root, "show", f"{BASE}:{path}")
            try:
                head_src = open(f"{root}/{path}").read()
            except FileNotFoundError:
                head_src = ""
            norm = lambda src: [
                ICON_RE.sub("ICON", l)
                for l in src.splitlines()
                if l.strip() != ICON_IMPORT
            ]
            if norm(base_src) != norm(head_src):
                problems.append(f"TEST  {path}: changes beyond icon references")
            continue
        if path in FORBIDDEN or not (
            path.startswith(ALLOWED_PREFIXES) or path in ALLOWED_FILES
        ):
            problems.append(f"PATH  {path}: not allowed to change in a reskin")
    for path in sorted(set(changed)):
        if not (path.startswith("mobile/lib/") and path.endswith(".dart")):
            continue
        allowed = ALLOWED_FINGERPRINT_DELTAS.get(path, {})
        if "*" in allowed:
            continue
        base_src = git("-C", root, "show", f"{BASE}:{path}")
        try:
            head_src = open(f"{root}/{path}").read()
        except FileNotFoundError:
            head_src = ""
        a, b = fingerprint(base_src), fingerprint(head_src)
        for cat in sorted(set(a) | set(b)):
            for tok in sorted(set(a[cat]) | set(b[cat])):
                delta = b[cat][tok] - a[cat][tok]
                if delta and allowed.get(cat, {}).get(tok) != delta:
                    problems.append(
                        f"FPRINT {path}: {cat} {tok!r} base={a[cat][tok]} branch={b[cat][tok]}"
                    )
    if problems:
        print("\n".join(problems))
        print(f"\n{len(problems)} reskin-guard violation(s) against {BASE}")
        return 1
    print(f"reskin guard OK against {BASE} ({len(changed)} changed files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
