# Hoy reference — what the menu-bar surface must look like

Source frames: `design/reference/hoy/`. This is the target for Rewrite's menu-bar
surface. Read the frames, not just this file.

## The one idea

**There is no container.** Clicking the menu-bar icon does not open a window or a
panel. Every message, the composer, and the recording card is its **own floating
piece of glass**, sitting directly on whatever is behind it, each casting its
**own soft shadow**. Between the pieces you see the desktop.

## Anatomy (frame 04 — opening from the menu bar)

1. **Anchor.** The stack drops straight down from the clicked menu-bar item,
   horizontally centred on it, a few points below the bar. Nothing above it.
2. **First element** sits right under the icon (here a bubble, then the composer).
3. **Growth.** More messages stack downward; the composer stays last.

## Bubbles (frames 01, 03, 05)

- **Hug their text.** Width = text + padding, up to a max width. Never stretched to
  the full column. Long text wraps inside the bubble.
- **Shape.** One line → a true capsule (radius = half the height). Multi-line →
  large continuous radius (~28pt). Generous padding (~14pt vertical, ~20pt
  horizontal).
- **Alignment.** Mine on the right, theirs on the left; gaps of ~10–12pt.
- **Material — dark adaptive glass, not paint.** Look at frame 01: the *same*
  bubble material reads **grey** over the light desktop ("ok, Hoy for Mac…") and
  **near-black** over the dark app window ("i can just drop…", "exactly…"). It
  darkens whatever is behind it enough for white text, but lets the backdrop's
  lightness and hue through. A fixed black fill cannot produce the grey one.
- **Edge.** Thin, faint light rim on the top edge; no visible border.
- **Shadow.** Each bubble casts a **large, very soft, dark shadow** (diffuse, ~30–40pt
  blur, slight downward offset). This is the "light blur under the bubble" — it is
  what lifts each piece off the backdrop. It is per element, not one shape behind
  the stack.
- **Text.** White, ~15–17pt regular, comfortable line height.

## Composer (frames 04, 05)

- Its own rounded glass card (~30pt radius), same dark adaptive material — note in
  frame 05 it turns **brown/warm** over the warm photo behind it.
- Top: placeholder ("Note to Tanya…") with the caret.
- Bottom row: a few **icon-only** tools on the left, a **"Drop ⏎"** pill on the right.
  The pill is a dim ghost while empty and becomes **solid blue** once there is
  content (frame 02).
- A soft dark **inner shading along the left edge** — reads as thick glass.
- No chip strip inside the card in the reference.

## Recording card (frames 01, 03)

- Same composition rule: one floating card, own shadow.
- Tinted by what is behind it (pink here, because the artwork behind is pink).
- Top row: quote-bubble glyph + `En`, then the live waveform (dotted silence,
  dense bursts for speech).
- Middle: the live transcript, large.
- Bottom: `Recording 0:05` with a dim dot, and a **Stop ⏎** pill (frame 03) — or
  trash + `Esc`, a translucent `‖ 0:01 ⎵` pill, and **Drop ⏎** (frame 01).
- A soft glow bleeds from the card onto the surroundings.

## Playback + attachments (frame 02)

- Sent voice note becomes a card: ▶ `0:06`, waveform, transcript below.
- Attachments appear as rounded-square thumbnails with ✕ badges inside the
  composer. (Not in scope for Rewrite yet — noted for later.)

## Where the current Rewrite surface differs

| Reference | Rewrite today (`rewrite` branch) | Fix |
|---|---|---|
| No container; desktop visible between pieces | A blurred `contrastBlob` sits behind the whole stack | Remove it; rely on per-element shadows |
| Per-bubble large soft shadow | 14pt shadow per element | ~32pt blur, lower opacity, small y-offset |
| Bubbles hug text | Assistant bubbles are `maxWidth: .infinity` (full-column cards) | Size to content with a max width |
| One-line bubbles are capsules | Fixed 24pt radius everywhere | Capsule for single line, ~28pt otherwise |
| Dark **adaptive** glass (grey on light, black on dark, warm on warm) | Near-solid black fill (`0.9` / `0.82` under `glassEffect`) | Lower the black backing so the backdrop shows through; keep enough darkening for white text |
| Composer: icon tools + "Drop ⏎" pill that goes blue with content | Chip row + tool row + always-violet Send | Ghost pill when empty, accent when content; consider moving chips out of the card |
| Left-edge inner shading on cards | None | Subtle inner gradient on the leading edge |

The Rewrite/Clipboard capsule at the top is a Rewrite-specific addition (requested
by Victor) and stays.
