#!/usr/bin/env bash
# Local macOS build. CI does the same thing on a runner; this script exists so
# a Mac owner can iterate without waiting on Actions.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO="${1:-$HERE/Telegram-iOS}"
TAG="$(cat "$HERE/TELEGRAM_TAG")"

if [ ! -d "$REPO/submodules" ]; then
  git clone --recursive --depth 1 --branch "$TAG" \
    https://github.com/TelegramMessenger/Telegram-iOS "$REPO"
fi

rm -rf "$REPO/submodules/SkirzUI"
cp -R "$HERE/submodules/SkirzUI" "$REPO/submodules/SkirzUI"

python3 "$HERE/tools/apply.py" --repo "$REPO"
python3 "$HERE/tools/wire.py" --repo "$REPO"

if [ ! -f "$REPO/build-system/skirz-configuration.json" ]; then
  cp "$HERE/build-system/skirz-configuration.json" "$REPO/build-system/"
  echo "fill api_id/api_hash in $REPO/build-system/skirz-configuration.json then re-run"
  exit 1
fi

cd "$REPO"
python3 build-system/Make/InstallDependencies.py
python3 build-system/Make/BuildTelegramBazel.py \
  --configurationPath build-system/skirz-configuration.json \
  --skip-codesigning

find build/artifacts -name '*.ipa' -maxdepth 2 -print
