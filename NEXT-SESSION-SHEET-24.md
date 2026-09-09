# Next-session sheet #24

Handoff for whoever (human or agent) picks up `uxvic/rewrite` next.
Written 2026-09-09 from the state of `main` at `1ad336f` ("Release 1.8.0").
Everything below was checked against the repo or the live release on that date;
where something was verified over the network it says so.

---

## 1. Where things stand

| | |
|---|---|
| Shipping version | **1.8.0** (macOS), released 2026-07-17 |
| `main` HEAD | `1ad336f` — release commit, nothing unmerged |
| Open PRs | none |
| Working tree | clean; `main` and this branch point at the same commit |
| Tests | none in the repo (no test target in `RewriteApp.xcodeproj`, no test project under `windows/`) |

The 1.8.0 line added the **standalone windowed app** — conversations sidebar,
persistent named chats, separate Writing/Prompt threads, in-window Settings —
alongside the existing menu-bar popover, plus Smart decide-and-act in Prompt
mode and a refreshed What's New tour (`cfc05c6`).

**Auto-update is healthy.** All three endpoints answered 200 on 2026-09-09:

```
appcast feed   https://raw.githubusercontent.com/uxvic/rewrite/main/appcast.xml
Sparkle zip    https://github.com/uxvic/rewrite/releases/download/v1.8.0/Rewrite-1.8.0.zip
website dmg    https://github.com/uxvic/rewrite/releases/latest/download/Rewrite.dmg
```

---

## 2. Codebase map

- **`RewriteApp/`** — the macOS app (SwiftUI + AppKit, ~5.2k lines of Swift).
  Providers are pluggable behind `RewriteProvider.swift`: Apple on-device,
  hosted gateway, Ollama, Anthropic, Claude Code. `AppSettings.swift` holds
  preferences, `KeychainStore.swift` holds secrets, `Updater.swift` wraps Sparkle.
- **`windows/`** — a separate WPF/.NET 8 app, not a port. It reuses the prompts,
  the Smart logic, the provider contract, and the glass look. Milestones M1 and
  M2 have shipped.
- **`gateway/`** — Cloudflare Worker behind the "Free models" engine, gated on a
  newsletter signup.
- **`docs/`** — the GitHub Pages site. No version string is baked into it, so it
  does not go stale on release.
- **`release.sh`**, **`appcast.xml`**, **`version.json`**, **`UPDATING.md`** — the
  release plumbing. See the gotchas below before using any of it.
- **`design/case-study/iteration-snapshot.md`** — a working log kept as raw
  material for a future written case study. Not code; do not tidy it into prose.

The macOS app now has **two chat pipelines on purpose**. `PopoverView.swift`
(~1,270 lines) keeps its own inline send/stream logic; `ChatEngine.swift` drives
the window and was adapted from it. That duplication was a deliberate choice at
1.8.0 so the new window could not destabilize the popover. Consolidating them is
a real option but it is the riskiest refactor in the repo — treat it as its own
session, not a side errand.

---

## 3. Open items, highest value first

### 3.1 CI never runs — both workflows are pinned to a dead branch

`.github/workflows/macos-build.yml:10` and `.github/workflows/windows-build.yml:9`
both trigger on pushes to `claude/kind-brahmagupta-nii3ih`, a branch that no
longer exists. Nothing compile-checks `main`, and nothing checks any new working
branch either. Since neither app can be built in this environment, those runners
are the only signal that a change compiles — so this silently removed the only
safety net.

Fix: trigger on `main` and on `claude/**`, keeping the existing path filters.
`workflow_dispatch` still works today, so a manual run is the stopgap.

### 3.2 The shipped gateway URL is still a placeholder

`RewriteApp/GatewayConfig.swift:8` reads:

```swift
static let defaultBaseURL = "https://rewrite-gateway.REPLACE-ME.workers.dev"
```

It has never been changed (the file has exactly one commit, from v1.0.0). The
README advertises "Free models (newsletter)" as one of four engines, so unless
every user overrides the base URL in Settings → Free models → Advanced, that
engine points at a host that does not resolve. `UPDATING.md` even lists baking
this in as the last step before a release, which suggests it was meant to happen
and did not.

Before changing it, confirm the deployed Worker's real URL — do not guess one
from `gateway/wrangler.toml`. If the Worker was never deployed, the honest fix
is the other direction: say so in the README and hide or disable the engine.

### 3.3 `UPDATING.md` describes a release process the repo no longer uses

The document explains a hosted `version.json` notifier, a separate
`rewrite-releases` repo, and a manual "drag the new app over the old" install.
The app has since moved to **Sparkle**: `RewriteApp/Info.plist` carries
`SUFeedURL` pointing at `appcast.xml` in this repo plus an EdDSA public key, and
`release.sh` builds and signs a Sparkle zip. Anyone following `UPDATING.md`
today would set up the wrong thing.

Related: **`version.json` is vestigial.** `release.sh:109` still writes it and
release commits still bump it, but no shipping code reads it — the only
references left are in `UPDATING.md` and `RELEASE-NOTES-1.4.0.md`. Either
document what still consumes it (the website? nothing?) or drop it from the
release script.

### 3.4 `windows/README.md` is behind the Windows app

Two stale claims, both contradicted by `28cfb28` ("Windows M2: Settings +
History panels") and by the files under `windows/src/Rewrite/Views/`:

- Line 47 tells the reader the settings and API-key UI "lands in M2" and that
  there is no way to set a key today. `SettingsView.xaml` exists and does this.
- The roadmap at line 57 still lists M2 as upcoming.

M3 is the genuine next Windows milestone: global selection-rewrite hotkey and
dictation via `System.Speech.Recognition`. M4 is Velopack auto-update and a
signed installer, which is what turns the CI artifact into something a user can
actually install.

### 3.5 Notarization is still unfinished business

`release.sh` signs ad-hoc by default and only does Developer ID signing plus
`notarytool` submission when `DEVID` and `AC_KEYCHAIN_PROFILE` are set. Until
that runs, first launch shows the "cannot be verified" warning and the README
has to teach right-click → Open. This needs an Apple Developer Program
membership, so it is Victor's call, not a code change.

### 3.6 Cosmetic: the v1.7.2 GitHub release is titled with a shell command

The release name is `git add appcast.xml version.json RewriteApp/Info.plist`.
Harmless, visible on the releases page, fixable in the GitHub UI in ten seconds.

---

## 4. Working constraints in a remote session

- **You cannot build either app here.** No macOS, no Xcode, no Windows, no .NET.
  Swift and C# changes are unverified until a runner compiles them, which is why
  item 3.1 matters more than its size suggests.
- **`release.sh` cannot run from a clone.** It hardcodes `ROOT="$HOME/RewriteApp"`
  (line 20) and expects signing keys in the local keychain. Releases happen on
  Victor's Mac.
- The script does guard against the failure that bit twice before: it refuses to
  build from a dirty tree or one behind `origin`. Leave that guard alone.
- `gateway/` is the one component that could be exercised here, since it is
  TypeScript on Node.

---

## 5. Gotchas worth knowing before you touch things

- Every Swift file on disk is already referenced in `project.pbxproj`. If you add
  one, adding it to the project file is on you — the build will not find it
  otherwise, and no test will tell you.
- The What's New tour keys off the **feature line**, not the full version:
  `Updater.swift:28` maps "1.4.2" to "1.4". A patch release will not re-show the
  tour; a minor bump will.
- The popover and the window persist separately. A change to conversation
  storage needs checking in both `Conversation.swift` and the popover's own
  thread handling.
- There is no lint, no formatter config, and no test suite. Match the
  surrounding style by reading the neighbours.

---

## 6. Notes on this sheet

Sheets 1–23 are not in the repo, and searching Notion and Drive for them turned
up nothing, so this one was rebuilt from the repository itself rather than
continued from the previous sheet's open items. If the earlier sheets live
somewhere I could not see, point me at them and #25 can pick the thread back up.

Nothing here has been acted on. Every item above is a candidate, not a decision.
