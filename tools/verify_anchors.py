"""Verifies every anchor in edits.json against the real upstream files.

Downloads the four targets at TELEGRAM_TAG into work/ when they are missing, so
this runs fresh on any machine and on every CI job.
"""

import json
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / "work"
TAG = (ROOT / "TELEGRAM_TAG").read_text(encoding="utf-8").strip()
BASE = f"https://raw.githubusercontent.com/TelegramMessenger/Telegram-iOS/{TAG}/"

MANIFEST = json.loads((ROOT / "tools" / "edits.json").read_text(encoding="utf-8"))


def local_name(rel: str) -> str:
    return rel.rsplit("/", 1)[-1]


def fetch(rel: str) -> Path:
    WORK.mkdir(exist_ok=True)
    dest = WORK / local_name(rel)
    if not dest.exists():
        print(f"[..] fetching {local_name(rel)}")
        with urllib.request.urlopen(BASE + rel, timeout=120) as response:
            dest.write_bytes(response.read())
    return dest


def main() -> int:
    bad = 0
    for entry in MANIFEST["edits"]:
        path = fetch(entry["file"])
        text = path.read_text(encoding="utf-8", errors="replace")
        hits = text.count(entry["find"])
        status = "ok " if hits == 1 else "BAD"
        if hits != 1:
            bad += 1
        print(f"{status} {entry['name']}: {hits} match(es)")
        if hits != 1:
            print("  ---- expected ----")
            for line in entry["find"].split("\n"):
                print("  |" + line)

    print()
    print("failed:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
