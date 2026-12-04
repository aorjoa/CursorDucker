<div align="center">

# CursorDucker

**A native, 120 Hz macOS presentation studio in your menu bar.**  
Pointer Highlighter & Fun Pointers · Hold `⌘⇧` Region Expand · Hold `Fn⌃` Callout Arrow · Feathered Spotlight · Zero-Copy Magnifier · Screen Annotation & Whiteboard

![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Zero Dependencies](https://img.shields.io/badge/Dependencies-Zero-2EA44F)
![App Sandbox](https://img.shields.io/badge/App%20Sandbox-Compatible-0A84FF)

<br />

![CursorDucker Hero Showcase](docs/images/hero-showcase.png)

</div>

---

## Screenshots

### Menu Bar Control Center
Toggle every presentation overlay, switch visibility modes, pick a studio preset, or resize your halo right from the menu bar — without stealing focus from your slides or code editor.

<p align="center">
  <img src="docs/images/menubar-popover.png" alt="CursorDucker Menu Bar Popover" width="380" />
</p>

### Pointer Highlighter, Fun Pointers & Live Stage Preview
Test your halo or fun pointer over both **Dark** code editors and **Light** Keynote slides right inside Settings, switch between 6 curated presets (*Studio Amber*, *Coral Ring*, *Electric Sky*, *Neon Prism*, *Emerald*, *Minimal*), pick from 7 handcrafted 120 Hz Fun Pointers (*Pointer Hand*, *Rubber Duck*, *Magic Wand*, *Cat Paw*, *Laser Stick*, *Rocket*, or *Custom Emoji*), and preview 1-ring primary vs. 2-ring secondary clicks.

![Pointer Highlighter Settings](docs/images/settings-pointer.png)

![Fun Pointer Mode Showcase](docs/images/fun-pointers.png)

### Feathered Spotlight
Dim the surrounding screen with a soft feathered cutout around your pointer — works with zero Screen Recording permission and renders at 120 Hz using a 4-band GPU composite.

![Spotlight Settings](docs/images/settings-spotlight.png)

### Zero-Permission Global & Dynamic Shortcuts
Configure global feature toggles and dynamic resize/zoom shortcuts with live conflict detection. Resize shortcuts register only while an overlay is active and release automatically when disabled.

![Keyboard Shortcuts Settings](docs/images/settings-shortcuts.png)

---

## Features

### 1. Pointer Highlighter, Fun Pointers & Click Feedback *(Zero Special Permissions)*
- **Studio visual styles:** Choose *Soft Glow*, *Crisp Ring*, or *Gradient Ring* in Circle, Rounded Square, or Diamond shapes, with configurable outer bloom, subtle inner tint wash, and high-contrast rim so small labels stay readable on both white slides and dark terminals.
- **Fun Pointer Mode:** Present with handcrafted Retina pointers — **Pointer Hand**, **Rubber Duck**, **Magic Wand**, **Cat Paw**, **Laser Stick**, **Rocket**, or **Custom Emoji** — featuring optional teacher's pointer sticks, playful click-nod animations, optional halo ring around the tip, and crisp outline picker controls.
- **Three visibility modes:** **Always Visible**, **While Moving** (smooth idle fade-out, default `1.0 s`), and **Clicks Only** (zero motion tracking until clicked).
- **Hold `⌘ + ⇧` to expand width × height:** Place your cursor at a starting corner, hold `⌘ + ⇧`, and move your cursor to highlight any wide line of code, tall sidebar, or rectangular region in real time — works whether the highlighter is already on or off.
- **Hold `Fn + ⌃` for a live callout arrow:** Anchor a bold tapered presenter arrow where you hold `Fn + ⌃` and drag your cursor to point at anything on screen at 120 Hz — works whether the highlighter is on or off and dismisses cleanly on release.
- **Color-independent click feedback:** Tactile click-squeeze plus distinct **1-ring primary** and **2-ring dashed secondary** ripples anchored at the click point (recognizes right-click, trackpad two-finger click, and `Control + Click`), with a stationary indicator for Reduced Motion.
- **Locked 120 Hz performance:** Pre-baked Retina GPU sprite compositing, VSync coalescing, zero SwiftUI re-renders during motion, and `0%` render CPU when idle or disabled.

### 2. Spotlight *(Zero Special Permissions)*
- Full-screen dimming with a pointer-following clear opening (Circle, Rounded Square, or Diamond), configurable background darkness, soft edge feathering (`0–44 pt`), optional secondary-display dimming, and live resize shortcuts.

### 3. Magnification *(On-Demand Screen Recording Permission)*
- Pointer-following circular or rounded-square lens and full-screen zoom powered by `ScreenCaptureKit` with **zero-copy `IOSurface`** rendering and automatic self-exclusion (no recursive mirror artifacts).
- Independent lens diameter and magnification (`1.5×–6.0×`), customizable border, and optional surrounding dim.

### 4. Screen Annotation, Whiteboard & Export
- **Vector drawing tools:** Select (`V`), Pen (`P`), Translucent Highlighter (`H`), Arrow (`A`), Rectangle (`R`), Ellipse (`O`), and Inline Text (`T`, scroll over text to resize).
- **Clickless Trackpad Touch Drawing:** Enable in **Settings → Annotation** to draw smoothly on a MacBook trackpad without clicking down — choose *Glide at Cursor* or *Trackpad Tablet* mode (`M` to switch modes, hold `Space` to reposition without drawing).
- **Smart modifiers:** `Shift` for straight lines/squares/circles, `Option` for translucent fills, `Control` to invert auto-erase per stroke, and `Fn` (plus Interactive Mode and Caps Lock toggle) to click through to the underlying app.
- **Editing & styling:** 5 customizable favorite colors (`1–5`), random gradients (`G`), thickness (`[` / `]`), marquee/click selection, drag-to-move, copy/paste (`⌘C`/`⌘V`), undo/redo (`⌘Z`/`⌘⇧Z`), auto-erase (`E`), cross-session retention, whiteboard mode (`W`), draggable/hideable HUD palette, and in-session shortcut help (`?`).
- **Annotated screenshots:** Save PNGs to a security-scoped folder or copy directly to the clipboard.

---

## Default Keyboard Shortcuts

All shortcuts can be customized, cleared, or reset to defaults in **Settings → Shortcuts**.

| Action | Default Shortcut | Notes |
| --- | --- | --- |
| Toggle Pointer Highlighter | `⌃⌥H` | Global, zero permissions |
| Hold & Expand Region (Width × Height) | Hold `⌘⇧` + move cursor | Works with highlighter on or off |
| Draw Live Callout Arrow | Hold `Fn⌃` + move cursor | Tapered presenter arrow; works on or off |
| Toggle Spotlight | `⌃⌥S` | Global, zero permissions |
| Toggle Magnification | `⌃⌥Z` | Prompts for Screen Recording on demand |
| Toggle Screen Annotation | `⌃⌥A` | Global, zero permissions |
| Toggle Whiteboard | `⌃⌥W` | Global, zero permissions |
| Save / Copy Annotated Screenshot | `⌃⌥⇧1` / `⌃⌥⇧C` | Whiteboard exports need no permission |
| Increase / Decrease Size | `⌃⌥=` / `⌃⌥-` | Registered only while active |
| Increase / Decrease Zoom | `⌃⌥⇧=` / `⌃⌥⇧-` | Registered only while Magnification is active |

---

## Privacy & Permissions

- **Zero special permissions** are required for Pointer Highlighter, Fun Pointers, Hold `⌘⇧` Region Expand, Hold `Fn⌃` Callout Arrow, Spotlight, Global Shortcuts, and Screen Drawing — all work even when Screen Recording is denied.
- **Screen Recording** is only requested on demand when activating Magnification or capturing an annotated display screenshot.
- **Screen sharing tip:** Share an **Entire Display** (or OBS *Display Capture*) rather than a single app window so remote viewers see overlays. In Keynote, enable *Settings → Slideshow → Allow Mission Control, Dashboard, and others to use screen*.
- All preferences stay local in `UserDefaults`; CursorDucker never stores or transmits pointer positions or click history.

---

## Building, Installing & Testing

Requires **macOS 13.0+**, **Xcode 16+**, and [`xcodegen`](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
# Rebuild Release, replace /Applications/CursorDucker.app, and launch
make reinstall

# Install to a custom folder (e.g. ~/Applications)
make reinstall INSTALL_DIR=~/Applications

# Run all core unit tests and AppKit integration tests
make test

# Regenerate Retina README screenshots into docs/images/
make screenshots

# Uninstall from /Applications
make uninstall
```

---

## Architecture

- **`Packages/CursorDuckerCore`**: Pure Swift + Foundation + CoreGraphics library containing domain models, multi-display geometry (negative origins, mixed DPI, boundary clamping), path builders, deterministic `OverlayStateMachine`, `SettingsStore`, and the vector `AnnotationDocument` engine.
- **`App/`**: Native AppKit + SwiftUI menu bar app (`OverlayPanel`, `DisplayOverlayCoordinator`, Carbon `HotKeyManager`, `PointerEventMonitor`, `ModifierGestureMonitor`, `PointerHaloView`, `SpotlightController`, `ScreenCaptureService`/`MagnificationController`, and `AnnotationSessionController`).
- **`AppTests/`**: XCTest suite verifying `OverlayPanel` flags, dynamic Carbon hotkey registration, display reconciliation, zero-permission isolation, annotation lifecycle, and opt-in Retina README screenshot generation.
