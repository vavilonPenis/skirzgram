#!/usr/bin/env python3
"""Add //submodules/SkirzUI:SkirzUI to the Telegram app target's deps.

    py tools/wire.py --repo C:\\src\\Telegram-iOS

Idempotent. Prints every BUILD file it touched. If no target with
`name = "Telegram"` is found it exits non-zero and the CI job stops — a silent
skip would produce an IPA without the module and nobody would notice until
install.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

DEP = '"//submodules/SkirzUI:SkirzUI",'


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()

    repo = args.repo.resolve()
    touched = 0

    for build in sorted(repo.glob("Telegram/**/BUILD")):
        text = build.read_text(encoding="utf-8", errors="replace")
        if 'name = "Telegram"' not in text:
            continue
        if "SkirzUI" in text:
            print(f"[skip] {build.relative_to(repo)} already wired")
            touched += 1
            continue

        # The app target is the one carrying the Telegram name; its deps list is
        # the first `deps = [` after that declaration.
        name_at = text.find('name = "Telegram"')
        deps_at = text.find("deps = [", name_at)
        if deps_at < 0:
            print(f"[warn] {build.relative_to(repo)}: no deps list near the target")
            continue

        insert_at = deps_at + len("deps = [")
        updated = text[:insert_at] + "\n        " + DEP + text[insert_at:]
        if not args.check:
            build.write_text(updated, encoding="utf-8")
        print(f"[ok]   {build.relative_to(repo)}")
        touched += 1

    if not touched:
        print("no Telegram app target found — nothing wired")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
