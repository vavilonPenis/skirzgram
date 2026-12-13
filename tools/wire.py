#!/usr/bin/env python3
"""Add //submodules/SkirzUI:SkirzUI to BUILD files that need it.

    py tools/wire.py --repo C:\\src\\Telegram-iOS

Idempotent. Wires:
  1. The main Telegram app target (Telegram/**/BUILD with name = "Telegram")
  2. Every swift_library BUILD file whose sources include a file that
     imports SkirzUI (derived from anchors.json["imports"]).
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
MANIFEST = HERE / "anchors.json"
DEP = '"//submodules/SkirzUI:SkirzUI",'


def wire_dep(build: Path, repo: Path, check: bool) -> bool:
    """Add SkirzUI dep to the first deps list in build. Returns True if modified/skipped."""
    text = build.read_text(encoding="utf-8", errors="replace")
    if "SkirzUI" in text:
        print(f"[skip] {build.relative_to(repo)} already wired")
        return True
    deps_at = text.find("deps = [")
    if deps_at < 0:
        print(f"[warn] {build.relative_to(repo)}: no deps list found")
        return False
    insert_at = deps_at + len("deps = [")
    updated = text[:insert_at] + "\n        " + DEP + text[insert_at:]
    if not check:
        build.write_text(updated, encoding="utf-8")
    print(f"[ok]   {build.relative_to(repo)}")
    return True


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    repo = args.repo.resolve()
    touched = 0

    # 1. Wire the main Telegram app target
    for build in sorted(repo.glob("Telegram/**/BUILD")):
        text = build.read_text(encoding="utf-8", errors="replace")
        if 'name = "Telegram"' not in text:
            continue
        if wire_dep(build, repo, args.check):
            touched += 1

    if not touched:
        print("no Telegram app target found — nothing wired")
        return 1

    # 2. Wire each intermediate swift_library that imports SkirzUI
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    seen: set[Path] = set()
    for rel in manifest.get("imports", []):
        src = repo / rel
        build = src.parent / "BUILD"
        if not build.exists() or build in seen:
            continue
        seen.add(build)
        wire_dep(build, repo, args.check)

    return 0


if __name__ == "__main__":
    sys.exit(main())
