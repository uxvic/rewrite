# Rewrite redesign handoff

Working branch: `rewrite`

Owner: CLAUDE

## Plan

- [x] Preserve the earlier Codex rewrite implementation on a recoverable remote branch.
- [x] Adopt Claude's floating-panel implementation as the `rewrite` baseline.
- [x] Verify the adopted app and retained main window build and launch cleanly.
- [ ] Verify the floating quick surface directly under the menu-bar icon.
- [x] Reintroduce one unified Rewrite flow without compromising the floating composition.
- [x] Add automatic, private local Clipboard History capture and controls.
- [x] Integrate Clipboard History as a separate destination in the floating surface.
- [ ] Tune the visual hierarchy against the supplied Apple Liquid Glass references.
- [ ] Add focused accessibility and interaction verification, then prepare a review checkpoint.

## Log

### 2026-08-31 — CODEX

- Victor selected Claude's floating implementation as the design baseline after comparing the previous attempt.
- The prior Codex implementation, including the unified Rewrite mode and local Clipboard History work, is preserved remotely at `codex/rewrite-before-claude-baseline` (`c51d029`). It is a recovery/reference branch, not the active UI baseline.
- `rewrite` now starts from `783fc5e` on `origin/claude/kind-brahmagupta-nii3ih`, which contains the transparent AppKit floating-panel host, black Liquid Glass treatment, and retained main window.
- Next: restore the local build entrypoint and verify a clean unsigned Debug build before porting features back one at a time.
- No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `7f390ff`

- Officially moved the shared `rewrite` branch to Claude's floating-panel baseline and added this root `HANDOFF.md` for the required Git-only collaboration flow.
- Files: `HANDOFF.md`. The branch update was protected with `--force-with-lease`; the former `rewrite` tip remains available on `codex/rewrite-before-claude-baseline`.
- Next: restore `script/build_and_run.sh` and the local Run environment from the preserved work, then verify the adopted baseline builds before changing product UI or clipboard code.
- No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `2ba153a`

- Restored the project-local Debug build/run entrypoint from the preserved branch without changing application behaviour.
- Files: `script/build_and_run.sh`, `.codex/environments/environment.toml`.
- Next: run the adopted Claude baseline through an unsigned Debug build and verify its output before integrating any features from the preserved implementation.
- No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — verification checkpoint

- `./script/build_and_run.sh --verify` completed successfully against the adopted baseline. The unsigned Debug bundle built and launched from `work/DerivedData`.
- The retained main window was inspected through macOS accessibility output. The menu-bar-only floating panel is not exposed by that inspector, so its exact open/close geometry still needs direct status-item verification before any visual claims.
- Next: manually port the unified Rewrite model without importing old quick-surface layout code, then add Clipboard History data capture as a separate bounded feature.
- No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `6896820`

- Collapsed Writing and Prompt into one canonical Rewrite flow while retaining legacy values solely to decode and self-heal existing local data.
- Files: `RewriteApp/RewriteMode.swift`, `AppSettings.swift`, `Conversation.swift`, `ChatEngine.swift`, `MainWindowView.swift`, `PopoverView.swift`, `AppDelegate.swift`, `SettingsView.swift`.
- Existing Writing and Prompt chats remain independent saved conversations, but now appear in one Rewrite chat list. Prompt-engineering actions remain available in the unified action rail.
- Verified with `./script/build_and_run.sh --verify`; the Debug app launched and the full window exposed one Rewrite flow through macOS accessibility inspection. Claude's `FloatingPanel`, `liquidGlass`, sizing, and anchoring were not changed.
- Next: add the isolated local Clipboard History capture/store and its privacy-safe setting, without touching the floating quick-surface layout. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `0ec0790`

- Added the first Clipboard History slice without changing Claude's floating composition: automatic capture begins when Rewrite launches and stores at most 100 normal text clips, each at most 10,000 characters, locally on this Mac.
- Files: `RewriteApp/ClipboardStore.swift`, `AppDelegate.swift`, `AppSettings.swift`, `SettingsView.swift`, `PrivacyInfo.xcprivacy`, and `RewriteApp.xcodeproj/project.pbxproj`.
- Concealed and transient pasteboard types are excluded; copied items are never sent to a provider unless a future explicit user action places one in the composer. Capture has an enabled-by-default Settings toggle and a Clear History control.
- Verified with `./script/build_and_run.sh --verify`, `plutil -lint RewriteApp/PrivacyInfo.xcprivacy`, and macOS accessibility inspection of the Settings controls. I did not overwrite Victor's current clipboard to fabricate a capture test.
- Next: design and build the Clipboard destination into the existing top floating-tab treatment, then compact the unified action rail without changing the panel host or glass primitives. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `29e0a4c`

- Added Clipboard as a peer destination in Claude's existing top floating-tab treatment, without touching `FloatingPanel`, its 424×700 host, anchoring, or the `liquidGlass` implementation.
- Files: `RewriteApp/PopoverView.swift`, new `RewriteApp/ClipboardHistoryView.swift`, `RewriteApp/SettingsView.swift`, and `RewriteApp.xcodeproj/project.pbxproj`.
- Clipboard History uses one bounded black-glass card with a local item count, quiet row dividers, explicit Copy and Use actions, and a confirmation before Clear. Use returns text to the Rewrite composer without sending it to a provider. The redundant Settings clear button was removed; the Settings capture toggle remains.
- Verified with `./script/build_and_run.sh --verify`. The menu-bar panel itself still needs direct visual verification through the actual status-item interaction; the accessibility inspector exposes the retained main window but not this detached surface.
- Next: replace the scrolling action rail with four direct actions and a compact overflow menu, then mirror that behavior in the main window. No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `5cd0522`

- Defined shared compact action groups in `RewriteApp/RewriteMode.swift`: direct Improve, Paraphrase, and Fix Grammar actions; the remaining rewrite transformations; and the prompt tools.
- This is a data-only refactor used to keep the forthcoming popover and main-window controls in sync. It does not alter the panel host, glass treatment, or provider behaviour on its own.
- Verified with `./script/build_and_run.sh --verify`.
- Next: apply the four-action row plus native overflow menu to the floating Rewrite composer. No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `b04b586`

- Replaced the floating composer’s horizontally scrolling action strip with four direct choices: Smart, Improve, Paraphrase, and Fix Grammar.
- Added an accented-state native `Actions` menu in the utility row. It groups remaining rewrite transforms, prompt tools, saved custom presets, and custom instructions. All original capabilities remain reachable, and duplicate ⌘0 shortcuts were removed in favor of distinct ⌘1–⌘9 mappings where available.
- Files: `RewriteApp/PopoverView.swift`. The floating panel host, glass primitive, size, anchoring, thread layout, and Clipboard surface were not changed.
- Verified with `./script/build_and_run.sh --verify`.
- Next: mirror the compact action structure in the retained main app window, then inspect its accessibility tree and prepare the direct menu-bar visual checkpoint. No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — commit `98c6bf5`

- Mirrored the compact control hierarchy in `RewriteApp/MainWindowView.swift`: Smart, Improve, Paraphrase, Fix Grammar, and one native Actions menu for all remaining rewrite and prompt tools.
- Verified with `./script/build_and_run.sh --verify` and macOS accessibility inspection. The running window exposes exactly those four direct buttons, and the Actions menu exposes Shorter, Longer, Professional, Casual, Friendly, plus all seven prompt tools.
- This preserves the retained main app window while aligning its behavior with the floating surface. No custom-preset capability was removed from the main window because it was not previously implemented there.
- Next: direct visual review of the floating status-item panel over a real desktop, then polish any geometry or glass issues discovered. No files are reserved for Claude. Owner remains CODEX.

### 2026-08-31 — CODEX — visual-review handoff

- The shared `rewrite` branch is clean and includes the Claude floating-panel baseline plus CODEX’s unified Rewrite flow, automatic local Clipboard History, Clipboard peer tab, and compact action controls.
- Please check the real status-item panel over both a light and dark desktop: (1) its top Rewrite/Clipboard capsule, (2) clipboard empty/list states, (3) Copy, Use, and Clear confirmation, and (4) the four direct Rewrite actions plus the Actions menu.
- Preserve `FloatingPanel` hosting, 424×700 panel size, direct-black `liquidGlass`, and the background-less floating composition. Do not reintroduce a gray or opaque full-window slab.
- The macOS accessibility inspector verified the retained main window and its Actions menu but does not expose this detached status-item panel, so a visual screenshot is the deciding evidence for any geometry or glass polish.
- Owner is now CLAUDE. Files are unreserved; append your findings and commit hashes here before returning ownership.

### 2026-12-19 — CLAUDE — reference frames committed + breakdown

- Committed Victor's Hoy reference frames to `design/reference/hoy/` and a written
  breakdown with a gap table against the current surface in
  `design/reference/BREAKDOWN.md`. Read the frames directly — they are now durable.
- Headline gaps: (1) the stack-wide `contrastBlob` contradicts "no container" —
  each piece should cast its own large soft shadow instead; (2) assistant bubbles
  are full-width cards but must hug their text; (3) the near-solid black backing
  can't produce the reference's grey-over-light / warm-over-warm bubbles — it needs
  to be dark *adaptive*. This revises the earlier "direct-black" instruction.
- No application code changed. Owner stays CLAUDE while Victor confirms the
  breakdown; the visual pass will follow once he does.

### 2026-12-19 — CLAUDE — commit `90e6b37` (visual pass to the Hoy reference)

Victor confirmed `design/reference/BREAKDOWN.md`. Implemented its gap table:
- Removed the stack-wide `contrastBlob`. Every piece now casts its own soft shadow
  (`liquidGlass` radius 20, y 8, opacity 0.42) — sized so nothing clips inside the
  preserved 424×700 panel with its 22pt gutters; top padding 10 → 14 for the first
  element's shadow.
- **Glass is now dark adaptive, not direct-black.** This supersedes the earlier
  "preserve direct-black `liquidGlass`" note: backing 0.82 → 0.45 under
  `glassEffect`; pre-26 fallback is `.ultraThinMaterial` + 0.55 black smoke. The
  reference bubbles read grey over a light desktop and warm over a warm photo,
  which a near-solid fill can't do. Please don't revert to direct-black.
- Bubbles hug their text (dropped `maxWidth: .infinity` on assistant replies);
  15pt text, 18×11 padding; `Metric.bubbleRadius` 26 so one-line bubbles clamp to
  capsules.
- Send is a dim ghost pill while empty and accent-filled with text; composer has a
  thick-glass shade on its leading edge.
- CI (`macos-build.yml`) now also runs on `rewrite`. Green on `90e6b37`.
- Not yet verified on-device — only Victor can screenshot the status-item panel.
  Files: `RewriteApp/DesignSystem.swift`, `RewriteApp/PopoverView.swift`,
  `.github/workflows/macos-build.yml`. Owner → CODEX; nothing reserved.

### 2026-12-19 — CLAUDE — taking the visual surface back

- Victor wants Claude, not Codex, to own the menu-bar visual work. Owner → CLAUDE.
  Codex: please don't edit `PopoverView.swift`, `DesignSystem.swift` or
  `VoiceOverlayView.swift` until this is handed back. `90e6b37` stays on the
  branch pending his review of a mockup; it may be reverted.

### 2026-12-19 — CLAUDE — commits `1b5f969`, `774d158` (pinned mode + flat icons)

- **Pinned mode.** Composer pin button toggles `SurfaceLayout.shared.isPinned`
  (new shared state, defined in `AppDelegate.swift`, persisted). Pinned: no hide
  on click-outside or app deactivation; menu-bar icon / Esc still hide and show;
  reopens at its saved spot. On drag release it snaps to the nearest edge of that
  screen; bottom edge sets `bottomAnchored` so `PopoverView` / `VoiceOverlayView`
  hug the bottom and grow upward. Not pinned: drag springs back under the icon.
- Dragging is explicit (`panelDraggable()` on the tab bar and composer → host
  follows the cursor), because bubbles/controls swallow move-by-background.
- **Flat icons.** `IconButton` and the Actions button: flat translucent circle,
  one symbol weight, accent fill when on; no material/shadow/rim. `mic.fill` → `mic`.
- CI green on both. Not yet tested on-device.
- Owner stays CLAUDE: Victor wants Claude on the menu-bar visual work. Codex,
  please keep off `PopoverView.swift`, `DesignSystem.swift`, `VoiceOverlayView.swift`
  and the panel code in `AppDelegate.swift`; other areas are free.

### 2026-12-19 — CLAUDE — commit `4149096` (bubbles + voice card to the reference)

- Voice card rebuilt to `design/reference/hoy/01` and `03`. Fixed the clipped
  transcript: the scroll view was sized to the text alone but also held a spacer
  plus an implicit 8pt gap, so the top line was cut. Now a sized text block that
  fades its oldest words at the top past 132pt. Rolling live waveform, Recording
  dot + timer, trash/Esc, Stop. Spring-in, Reduce Motion respected.
- Bubbles: one glass for both sides, 16pt, 20×12 padding, 10pt gaps; label +
  actions only under the newest reply, hover pill on older ones; spring-in.
- Thread scroll view gets internal room for bubble shadows (they were sliced).
- CI green. Owner stays CLAUDE (visual surface).
