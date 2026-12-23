# ColorValue

[English](README.md) | [简体中文](README_zh.md)

ColorValue combines screen sampling, WCAG contrast checks, template editing, and photo recoloring in one macOS app.

![ColorValue main panel: live card (click HEX to edit color), color editor, and value rows](docs/hero.png)

## Features

- **[Studio](docs/Studio.md)** — Click *Studio* beside the panel title to edit templates or recolor photos. Click *Picker* beside the Studio title to return. Switching preserves your edits during the session. Choose *Settings → Open at launch* to change the starting window. The picker opens by default. Choose *Settings → Language → English* to switch both interfaces without losing your edits.
- **Sample any color on screen** — click the eyedropper in the title row (or *Pick color* from the menu bar icon's right-click menu) to open the macOS system sampler; one click locks it as the current color. No screen-recording permission needed.
- **Read values instantly** — click the large HEX on the live card to edit the color (applies as you type; Enter or clicking elsewhere confirms, Esc cancels); value rows default to RGB / HSL / OKLCH with copy buttons; an always-open editor (SV area, hue slider, 12 presets) edits the current color.
- **WCAG contrast check** — click *Contrast* in the title row to open the attached panel: Foreground (initially the main panel’s default color) and Background (default pure white), each with HEX input and *Use Current Color*. Three rows (On White / On Black / On Background) show ratio plus body / large AA·AAA and graphics 3:1 grades; four sample lines (18pt/14pt × 400/600); ⓘ opens the WCAG reference table.
- **Color palette** — click *Color palette* to open the right-hand panel: Roles / Tints / Harmony tabs, light & dark. Source is *Current* (derive from the current color) or *Presets* (5 styles). Hover a role swatch for "⋯" → *Fill with Current Color* (in derive mode the pick becomes that role's anchor and the rest re-derive) or *Restore Default*; undo within 6 s and restore all; copy CSS variables and a Markdown role list.
- **Settings** — gear button or ⌘, : Appearance (System / Light / Dark), Language (中文 / English), Value formats (pick 1–5 of 8, fixed order). The settings window docks next to the main panel at the same height.
- **Menu bar** — left-click the palette icon to hide / recall the panel (works over fullscreen apps); right-click to *Pick color* without opening a window, open the Settings submenu (Appearance / Language / Color formats), or quit.
- **Fixed panel height** — 605 pt content height, no jumping when attached panels open; value formats are capped at 5 so every row fits.

![The palette reference panel: roles, mini preview, readability checks, and export](docs/palette.png)

## Requirements

- Apple silicon Mac with macOS 15.2 (Sequoia) or later.
- Source builds require full Xcode at /Applications/Xcode.app, uv, and the ColorValue Dev signing identity. The first build downloads and caches Python dependencies, ONNX Runtime, and the offline segmentation model.

## Install

Grab the latest build from the [Releases](https://github.com/haohaiHuang/Color-value/releases) page — download `ColorValue.app.zip`, unzip, and drag `拾色.app` into `/Applications`.

> **Note:** the release build is signed with a local self-signed identity (`ColorValue Dev`) and is **not notarized** by Apple, so Gatekeeper blocks it on first launch. One-time approval:
>
> 1. Try to open the app once — macOS shows a warning and refuses.
> 2. Open **System Settings → Privacy & Security**, find the blocked-app notice, click **Open Anyway**, and confirm.
>
> If macOS reports the app "is damaged", verify first: make sure it came from this repo's Releases and `codesign -dv /Applications/拾色.app` shows a signature (i.e. the bundle is intact); most of the time it is only the download quarantine flag — move it to `/Applications` and clear it:
>
> ```bash
> xattr -dr com.apple.quarantine /Applications/拾色.app
> ```
>
> You only need to approve once — after that it opens with a double-click. Repeat for each newly downloaded copy.

### Build from source

```bash
# Run from the source root with the prototypes/ directory present

# one-time: create a local signing identity (avoids re-granting permissions on every rebuild)
bash scripts/setup-signing.sh

# build and package 拾色.app
bash scripts/make-app.sh

open .build/拾色.app
```

Prefer running checks first? `bash ./check.sh` builds, runs the test suite, and packages the app in one step.

## Usage

1. **Pick** — click the eyedropper in the title row; the system sampler writes the current color (single click, locked immediately).
2. **Read & edit** — click the large HEX on the live card to edit it: type `#RRGGBB` (also `RRGGBB` / 3-digit shorthand); valid input applies immediately, Enter or a click elsewhere confirms, Esc restores the previous color. Value rows follow your Settings order (RGB / HSL / OKLCH by default) and copy the full value; the editor is always open (drag SV / hue slider or click a preset).
3. **Contrast** — click *Contrast* to open the attached panel: type HEX for Foreground / Background or hit *Use Current Color*; the three rows and samples update live; ⓘ shows the WCAG table.
4. **Palette** — click *Color palette*: switch source (Current / Presets + style dropdown) and light/dark; hover a role swatch for "⋯" → *Fill with Current Color* or *Restore Default*; Tints / Harmony are read-only reference colors (Harmony groups the wheel into Analogous / Complementary / Split-complementary / Triadic); export buttons sit at the bottom of the Roles tab.
5. **Settings** — gear button or `⌘,`: Appearance / Language, and which value formats show in the main panel (1–5).
6. **Menu bar** — left-click the palette icon to hide / recall the panel; right-click to pick a color directly, open the Settings submenu, or quit.

Tip: attached panels and the settings window dock to the right of the main panel (left if no room). Attached panels stay open — clicking outside the app or on the desktop does not close them; close via the entry button, the panel's ×, or Esc inside the app (they also close when the main panel closes or minimizes). Near the bottom of the screen the panel shifts up first, then moves back on close.

## License

MIT — see [LICENSE](LICENSE) for details.

See [third-party credits](docs/ThirdParty.md) for bundled artwork, fonts, models and libraries.
