# ColorValue

**English** · [简体中文](README_zh.md)

Pick a color anywhere on your Mac, copy its HEX value and check text contrast. Open Studio to try the color on a template or recolor an object in a photo.

**[Download the latest build](https://github.com/haohaiHuang/Color-value/releases/latest/download/ColorValue.app.zip)** · [Install](#install) · [Changelog](docs/CHANGELOG.md#english) · [Studio guide in Chinese](docs/Studio.md)

Requires an Apple silicon Mac running macOS 15.2 or later.

![Studio with a reference photo on the left, an editable template in the center and contrast results on the right](docs/studio-en.png)

## What's new in v1.3.1

- Drag the Studio title or empty sidebar space to move the window. Text fields, sliders, the canvas and swatches keep their usual interactions.
- The selected reference swatch stays enlarged when the pointer leaves. The white inner border is gone.
- A passing contrast result now fills the row with an Aa sample and the ratio side by side. When a change is needed, you can still compare the current and suggested colors.
- HEX formatting and contrast calculations are faster. Local segmentation can reuse its analysis when you select another object in the same photo.

[Release notes and measurements](https://github.com/haohaiHuang/Color-value/releases/latest) · Only the latest app build is available for download. See the [changelog](docs/CHANGELOG.md#english) for earlier versions.

## Pick and compare colors

<p>
  <img src="docs/picker-en.png" width="46%" alt="ColorValue picker with editable HEX, a color editor and copy buttons">
  <img src="docs/palette-en.png" width="44%" alt="Palette panel with role colors, a preview, readability checks and export controls">
</p>

| Task | How to do it |
| --- | --- |
| Copy a color from the screen | Press ⌥⌘C and click to copy HEX. Press Esc to cancel. If the shortcut is taken, use the eyedropper in the picker. |
| Edit or convert a color | Click the large HEX value and enter `#466788`, `466788` or three digits. Return confirms and Esc restores the original. RGB, HSL and OKLCH appear by default. Choose one to five formats in Settings. |
| Check WCAG contrast | Open **Contrast**. Enter foreground and background separately or use the current color for either one. Check the samples and grades for body text, large text and graphics. Picking another color leaves both fields intact. |
| Build a palette | Open **Color palette** to derive colors from your pick or start with a preset. Explore light and dark roles, tints and harmonies, then copy CSS variables or a Markdown role list. |

Click the menu bar icon to hide or recall the picker. Right-click to sample directly. Press ⌘, to change the appearance, language or startup window. Attached panels stay open when you switch apps. Use Esc or the close button to dismiss them.

## Studio

Click **Studio** beside the picker title. Click **Picker** to return. Switching views preserves edits during the session. Export your work before quitting.

- **Templates · ⌘1** — Choose one of six built-in designs. Select text or a background, drag in a reference color and preview contrast suggestions. Undo with ⌘Z, copy CSS or export a PNG.
- **Recolor Photo · ⌘2** — Open a photo, click an object and refine the selection with the range and exclusion controls. Try a new color, hold Compare to see the original and export a PNG.

The system eyedropper works without screen recording permission. Freezing the screen with ⇧⌘F requires that permission. Built-in templates and photo recoloring run locally. ColorValue uses a bundled model on macOS 15.2 through 26 and system Vision on macOS 27 or later.

**Optional screenshot reconstruction** requires a configured service. A screenshot is sent only after you confirm the recipient and choose to generate. Local agents may forward images to a model provider. Check the image and potential charges first.

## Install

1. Download [ColorValue.app.zip](https://github.com/haohaiHuang/Color-value/releases/latest/download/ColorValue.app.zip). To verify it, save [SHA256SUMS.txt](https://github.com/haohaiHuang/Color-value/releases/latest/download/SHA256SUMS.txt) in the same folder and run `shasum -a 256 -c SHA256SUMS.txt` there.
2. Quit any running copy. Unzip the download and drag the app into Applications.
3. This build is self-signed and has not been notarized by Apple. If macOS cannot verify the developer, check the source and checksum before following [Apple’s guidance](https://support.apple.com/en-us/102445). Stop if macOS reports damage or malware.

### Build from source

Use an Apple silicon Mac with full Xcode at `/Applications/Xcode.app` and `uv`. Run these commands from the repository root. The first build downloads Python dependencies, ONNX Runtime and the offline segmentation model.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
bash scripts/setup-signing.sh
bash ./check.sh
open .build/拾色.app
```

The signing script creates a local code-signing identity named `ColorValue Dev` in your login keychain. Skip it if you already have that identity. The check script builds, runs the tests and packages the app.

## License

The code is available under the [MIT license](LICENSE). See [third-party credits](docs/ThirdParty.md) for bundled artwork, fonts, models and libraries.
