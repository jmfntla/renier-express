#!/bin/sh
# Rebuilds every logo asset from the Canva exports in source/.
# Usage: ./build.sh <output-dir>
set -eu
OUT=$(cd "$1" 2>/dev/null && pwd || (mkdir -p "$1" && cd "$1" && pwd))
HERE=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/canva" "$W/work"
cp "$HERE"/source/logo.pdf "$HERE"/source/logo.png "$W/canva/"
cp "$HERE"/*.py "$W/work/"
python3 -m venv "$W/venv"
"$W/venv/bin/pip" -q install -r "$HERE/requirements.txt"
PY="$W/venv/bin/python -I"
$PY "$W/work/extract.py" "$W"
$PY "$W/work/build_master.py" "$W"
$PY "$W/work/trace.py" "$W"
$PY "$W/work/final.py" "$W" "$OUT"
$PY "$W/work/verify.py" "$OUT" "$W"
