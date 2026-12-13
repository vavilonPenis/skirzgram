# SkirzGram

A free Telegram fork. Same decoration surface the paid clients sell — a premium
check, a verified check, a phone number, a rating ring, balances, gift cards with
custom backgrounds — with no activation code, no licence bot, no trial timer, no
per-device binding.

Built from `TelegramMessenger/Telegram-iOS`. The decoration layer is one new
Bazel module (`submodules/SkirzUI`) plus five anchored insertions into the stock
source.

---

## Why this exists

The paid client this was measured against ships the same thing: Telegram 13.2,
stock binary, with a local decoration layer bolted on top and a licence gate in
front of it. Nothing in that gate protects anything — the features are pure
client-side rendering, so the "protection" is a `Bool` that costs money to flip.

SkirzGram flips it for free and takes the gate out entirely.

| | paid client | SkirzGram |
|---|---|---|
| base | Telegram-iOS 13.2 | Telegram-iOS 13.2 |
| activation | code + 24 h trial + device bind | none |
| network for features | bot check | none |
| source | closed | this repo |
| price | $8 per device | free |

---

## What is inside

```
submodules/SkirzUI/            the decoration module
  Sources/
    SkirzModels.swift          profile / gift / theme / rating models
    SkirzStore.swift           per-peer JSON store, atomic writes
    SkirzAccess.swift          access stub (always true) + triple-tap counter
    SkirzRuntime.swift         the only API the patched call sites touch
    SkirzMenu.swift            the sheet: profile, balances, gifts, theme, reset
    SkirzCardView.swift        gift card gradient + draggable stickers
    SkirzProfileBackdrop.swift profile header gradient

integration/                   one manual snippet left
  WalletBalances.swift         stars and GRAM display

tools/
  edits.py                     the 7 call-site rewrites, exact anchors
  edits.json                   the anchors themselves
  imports.py                   adds import SkirzUI to the four files
  wire.py                      adds the module to the app target's deps
  verify_anchors.py            checks every anchor against the real tag
  selftest.py                  runs the pipeline twice, asserts no duplicates

.github/workflows/build.yml    macOS runner: clone, patch, build, upload IPA
scripts/build.sh               same pipeline for a local Mac
```

---

## How the decoration works

The patched call sites never store anything. They ask, and the runtime answers
with the real value unless the local store has an override:

```swift
let resolved = SkirzRuntime.shared.badge(for: peerId, real: (premium, verified))
```

Three properties fall out of that shape:

1. **Additive.** A real Premium subscriber never loses the badge while editing —
   the override is OR'ed, not substituted.
2. **Reversible.** Clearing a field in the menu restores the true value, because
   nothing but the display was ever changed.
3. **Local.** The store is one JSON file in Application Support. No request is
   made, no draft is touched, the account on Telegram's side is untouched.

That last point is the honest boundary: a decorated profile is visible to whoever
looks at this device. It is not visible to anyone else, and it does not change
what the server sends about you.

---

## Build

### On a Mac

```bash
git clone --recursive https://github.com/<you>/skirzgram
cd skirzgram
./scripts/build.sh
```

Needs Xcode 15+, Python 3, and about 10 GB of free disk for the Bazel cache.

### Without a Mac (GitHub Actions)

Push the repo, then run the `build` workflow by hand. It clones Telegram-iOS at
the tag in `TELEGRAM_TAG`, installs the module, applies the snippets, builds
unsigned, and uploads `SkirzGram.ipa`.

### The one thing you must supply

Telegram's repo does not contain production `api_id` / `api_hash` — no fork can
work without its own pair. Get them free:

1. https://my.telegram.org → *API development tools*
2. create an app, any name
3. put the two values into `build-system/skirz-configuration.json`

Without them the IPA builds and installs but login fails. This is the same step
every Telegram fork needs, including the paid ones.

---

## Install

AltStore, Sideloadly, or ESign. AltStore re-signs the unsigned IPA with your own
certificate at install time — no jailbreak, no developer account needed for a
free cert.

Free certificate limits: 7 days per signing, 3 apps, Developer Mode required on
iOS 16+.

---

## Using it

1. Open the app, log in.
2. Tap the **Chats** tab three times, quickly. The sheet opens.
3. Sections:

**Профиль** — Premium check, verified check, phone number, username, work hours,
and a rating ring (level, points, level start, next threshold, days until reset).

**Балансы** — stars and GRAM balances plus a synthetic operation list.

**Подарки** — paste up to 100 `t.me/nft/...` links or slugs; each becomes a card
entry. Pick one to give it a gradient background, then place stickers on it.

**Тема** — profile header gradient, top and bottom colours, text colour, three
presets.

**Сброс** — clear one profile or everything.

Empty field = real value. That is the undo.

---

## Patching details

```bash
python3 tools/verify_anchors.py            # downloads release-13.2, checks all 7 anchors
python3 tools/imports.py  --repo Telegram-iOS   # import SkirzUI x4
python3 tools/edits.py    --repo Telegram-iOS   # the 7 call-site rewrites
python3 tools/wire.py     --repo Telegram-iOS   # add the module to the app target
```

Every script is idempotent, refuses to half-apply, and exits non-zero when an anchor moved. `tools/selftest.py` runs the whole sequence twice on real upstream copies and asserts nothing duplicates.

Anchor names are exact statements, not type declarations, because these edits change behaviour rather than add helpers. When Telegram ships a new tag, `verify_anchors.py` names the exact line that moved and prints what it expected.

---

## Boundaries

- **Local only.** Nothing here changes what other people see, what the server
  stores, or what you can actually do in a chat. A decorated profile is a local
  render.
- **No real transactions.** Balances and operation lists are display values.
  They do not touch Stars, TON, or the gift ledger.
- **No anti-ban claims.** This is a client-side fork; it is not telemetry-free
  beyond what stock Telegram already has, and it does not pretend to be
  invisible to anything.
- **Signing is yours.** A free cert expires weekly. That is an Apple constraint,
  not a SkirzGram one.
- **Upstream moves.** When Telegram ships a new tag, run `tools/verify_anchors.py`
  first and read the report before building.
