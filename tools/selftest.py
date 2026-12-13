"""End-to-end check of the patch pipeline on real upstream files.

Copies the four release-13.2 sources into a throwaway tree, runs imports.py and
edits.py twice, and asserts the markers landed exactly once and the second run
was a no-op.
"""

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORK = ROOT / "work"

CHECKS = {
    "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources/PeerInfoHeaderNode.swift":
        ("PeerInfoHeaderNode.swift", [("SkirzRuntime.shared.badge(for: skirzKey(peer.id", 3), ("private func skirzKey(", 1)]),
    "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources/PeerInfoProfileItems.swift":
        ("PeerInfoProfileItems.swift", [("SkirzRuntime.shared.phone(for: skirzKey(user.id", 1), ("SkirzRuntime.shared.username(for: skirzKey(user.id", 1)]),
    "submodules/TelegramUI/Components/TabBarComponent/Sources/TabBarComponent.swift":
        ("TabBarComponent.swift", [("SkirzTapCounter.shared.registerTap(", 1)]),
    "submodules/TelegramUI/Components/Gifts/GiftItemComponent/Sources/GiftItemComponent.swift":
        ("GiftItemComponent.swift", [("skirzInstallGiftBackdrop(on: self, slug: gift.slug)", 1)]),
}


def run(script: str, repo: Path) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, str(ROOT / "tools" / script), "--repo", str(repo)],
                          capture_output=True, text=True)


def main() -> int:
    missing = [src for src, _ in CHECKS.values() if not (WORK / src).exists()]
    if missing:
        print("run tools/verify_anchors.py first — missing:", ", ".join(missing))
        return 2

    root = Path(tempfile.mkdtemp(prefix="skirz-pipe-"))
    (root / "submodules").mkdir()
    for dest, (src, _) in CHECKS.items():
        target = root / dest
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(WORK / src, target)

    failures = 0
    for attempt in (1, 2):
        for script in ("imports.py", "edits.py"):
            result = run(script, root)
            tail = result.stdout.strip().splitlines()[-1] if result.stdout.strip() else "(no output)"
            print(f"run {attempt} {script}: rc={result.returncode} :: {tail}")
            if result.returncode != 0:
                failures += 1
                print(result.stdout)

    for dest, (src, needles) in CHECKS.items():
        text = (root / dest).read_text(encoding="utf-8")
        imported = "import SkirzUI" in text[:4000]
        print(f"{'ok ' if imported else 'BAD'} import SkirzUI: {src}")
        if not imported:
            failures += 1
        for needle, expected in needles:
            count = text.count(needle)
            ok = count == expected
            print(f"{'ok ' if ok else 'BAD'} {needle[:52]!r}: {count} (want {expected})")
            if not ok:
                failures += 1

    print()
    print("FAILURES:", failures)
    shutil.rmtree(root, ignore_errors=True)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
