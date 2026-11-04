#!/usr/bin/env python3
"""Compare two folders of semantics dumps (see test_visual/shot_support.dart).

Per screen:
  * ACTION  -- the multiset of interactive nodes (any node with actions or an
    identifier: id, label, value, hint, tooltip, actions, flags) must match.
  * TEXT    -- the multiset of words across every node's label/value/hint
    must match, so text can be regrouped into other nodes but never lost,
    added or changed.
  * order   -- interactive nodes in a different traversal order are reported
    as a warning, not a failure (a reskin may move a button).
Exit 0 when every screen matches, 1 otherwise.
"""
import collections
import os
import re
import sys

base, head = sys.argv[1], sys.argv[2]


def parse(path):
    nodes = [l.rstrip("\n") for l in open(path) if l.strip()]
    action = [n for n in nodes if re.search(r"actions=[a-zA-Z]", n) or n.startswith("id=")]
    words = collections.Counter()
    for n in nodes:
        for key in ("label", "value", "hint", "tooltip"):
            m = re.search(rf"(?:^| \| ){key}=(.*?)(?= \| |$)", n)
            if m:
                # Clock times (rider home's "2:09 PM PHT") move between the
                # base and branch runs; they are not content.
                words.update(
                    "TIME" if re.fullmatch(r"\d{1,2}:\d{2}", w) else w
                    for w in m.group(1).split()
                )
    return action, words


allow_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "parity_allow.txt")
text_allowed = set()
if os.path.exists(allow_path):
    for line in open(allow_path):
        line = line.split("#", 1)[0].strip()
        if line:
            text_allowed.add(line)

fail = False
for name in sorted(os.listdir(base)):
    if not os.path.exists(os.path.join(head, name)):
        print(f"MISSING  {name}")
        fail = True
        continue
    a_act, a_words = parse(os.path.join(base, name))
    b_act, b_words = parse(os.path.join(head, name))
    problems = []
    ca, cb = collections.Counter(a_act), collections.Counter(b_act)
    for n in sorted((ca - cb).elements()):
        problems.append(f"  - action  {n}")
    for n in sorted((cb - ca).elements()):
        problems.append(f"  + action  {n}")
    lost, added = a_words - b_words, b_words - a_words
    if name.split("@")[0].removesuffix(".txt") in text_allowed:
        if lost or added:
            print(f"ok {name}: text differs (approved content change)")
        lost, added = collections.Counter(), collections.Counter()
    if lost:
        problems.append(f"  - text    {' '.join(sorted(lost.elements()))}")
    if added:
        problems.append(f"  + text    {' '.join(sorted(added.elements()))}")
    if problems:
        fail = True
        print(f"== {name}")
        print("\n".join(problems[:40]))
    elif a_act != b_act:
        print(f"~~ {name}: same interactive nodes, different order (check it is only layout)")
for name in sorted(os.listdir(head)):
    if not os.path.exists(os.path.join(base, name)):
        print(f"EXTRA    {name} (no base dump)")
print(f"screens compared: {len(os.listdir(base))}")
print("PARITY FAIL" if fail else "PARITY OK")
sys.exit(1 if fail else 0)
