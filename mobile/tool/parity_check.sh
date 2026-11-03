#!/usr/bin/env bash
# Behaviour-parity check for the visual refresh.
#
# Renders every test_visual harness screen with PARITY=true on this branch
# AND on a clean checkout of the base commit (origin/main by default), then
# diffs the semantics dumps: every node's identifier, text, actions and flags.
# The reskin may change how screens look; it must not change these lists.
#
# Usage: tool/parity_check.sh [base-ref]     (run from mobile/)
# Exit 0 = identical, 1 = differences (printed), 2 = setup error.
set -uo pipefail

BASE_REF="${1:-origin/main}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"            # .../mobile
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
BASE_DIR="${PARITY_BASE_DIR:-${TMPDIR:-/tmp}/renier-parity-base}"
FR="$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")"
DEFINES=(--dart-define=PARITY=true --dart-define=API_BASE_URL=https://example.test
         --dart-define=FLUTTER_ROOT="$FR")

# Fresh detached checkout of the base, outside the main repo folder.
if [ -d "$BASE_DIR" ]; then
  git -C "$REPO" worktree remove --force "$BASE_DIR" >/dev/null 2>&1 || rm -rf "$BASE_DIR"
fi
git -C "$REPO" worktree add --detach "$BASE_DIR" "$BASE_REF" >/dev/null 2>&1 \
  || { echo "could not check out $BASE_REF"; exit 2; }
cp "$HERE/.env" "$BASE_DIR/mobile/.env" 2>/dev/null || true
rm -rf "$BASE_DIR/mobile/test_visual"
cp -R "$HERE/test_visual" "$BASE_DIR/mobile/test_visual"
rm -rf "$BASE_DIR/mobile/test_visual/parity" "$BASE_DIR/mobile/test_visual/shots"

run() { # $1 = mobile dir
  (cd "$1" && flutter pub get >/dev/null 2>&1
   rm -rf test_visual/parity
   for f in test_visual/*_test.dart; do
     flutter test "$f" --update-goldens "${DEFINES[@]}" >/dev/null 2>&1
   done)
}
echo "rendering base ($BASE_REF)..."; run "$BASE_DIR/mobile"
echo "rendering branch..."; run "$HERE"

A="$BASE_DIR/mobile/test_visual/parity"; B="$HERE/test_visual/parity"
python3 -I "$HERE/tool/parity_compare.py" "$A" "$B"
