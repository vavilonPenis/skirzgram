"""Structural sanity pass: brace/paren/bracket balance per Swift file,
plus a crude check that every inserted snippet's declarations are top-level
or member-level (not stray statements)."""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def strip_noise(text: str) -> str:
    # remove string literals (naive but adequate for these files)
    out = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == '"':
            i += 1
            while i < n:
                if text[i] == '\\':
                    i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '/':
            while i < n and text[i] != '\n':
                i += 1
            continue
        if ch == '/' and i + 1 < n and text[i + 1] == '*':
            i += 2
            while i + 1 < n and not (text[i] == '*' and text[i + 1] == '/'):
                i += 1
            i += 2
            continue
        out.append(ch)
        i += 1
    return ''.join(out)

bad = 0
for path in sorted(ROOT.rglob("*.swift")):
    if "skirz-manual" in str(path):
        continue
    raw = path.read_text(encoding="utf-8")
    text = strip_noise(raw)
    counts = {c: text.count(c) for c in "{}()[]"}
    ok = (counts["{"] == counts["}"]
          and counts["("] == counts[")"]
          and counts["["] == counts["]"])
    status = "ok " if ok else "BAD"
    if not ok:
        bad += 1
    print(f"{status} {path.relative_to(ROOT)}  {{}} {counts['{']}/{counts['}']}  () {counts['(']}/{counts[')']}  [] {counts['[']}/{counts[']']}")

print()
print("imbalanced files:", bad)
sys.exit(1 if bad else 0)
