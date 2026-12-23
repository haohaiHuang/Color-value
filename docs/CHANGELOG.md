# 更新履历 · Changelog

[简体中文](#简体中文) · [English](#english) · [最新版下载 / Latest release](https://github.com/haohaiHuang/Color-value/releases/latest)

## 简体中文

Releases 只提供最新正式版的安装包和 SHA-256 校验文件。此处保留历版更新说明。

### v1.3.1 · 2026-12-23

- 修复 Studio 窗口拖动。两页工作台都能从标题和非交互空白处拖动，输入框、滑杆、色块和画布保持原有操作。[#1](https://github.com/haohaiHuang/Color-value/issues/1)
- 参考色块在悬停、按下或键盘聚焦时放大。去掉白色内框，移开指针后仍突出当前颜色，首尾色块向内展开。[#2](https://github.com/haohaiHuang/Color-value/issues/2)
- 达标时，Aa 样张和对比度读数等宽铺满整行。未达标时保留当前配色与建议配色的对照。[#3](https://github.com/haohaiHuang/Color-value/issues/3)
- 优化 HEX、WCAG 对比度和照片预览计算。macOS 15.2 至 26 上的本机分割助手可复用同图分析结果，空闲约 15 秒后退出。

### v1.3.0 · 2026-12-23

- 合并拾色与 Studio。两边切换可保留本次编辑，设置中可选启动窗口和语言。拾色与对比度前景色默认使用 `#466788`。
- Studio 提供六套可编辑模板、对比度建议、CSS 复制与 PNG 导出。照片换色支持本机点选物体、范围调整、排除误选和撤销。
- 可选的截图重建支持 Codex、Pi 和手动配置的云端服务。可刷新视觉模型列表并在发送前确认接收方。

### v1.2.0 · 2026-12-17

- 对比度和配色参考面板在切换应用时保持展开。支持直接编辑大号 HEX，按 Esc 可还原。
- 修复色相滑块两端裁切。和谐页按近似色、互补色、分裂互补色和三色分组，共 11 个色块。
- 色阶与和谐页隐藏明暗切换，统一面板颜色、字号和间距。

### v1.1.0 · 2026-12-16

- 将对比度检测和配色参考放到主面板旁，支持独立设置前景和背景、查看 WCAG 判定与文字样张。
- 增加角色配色、填入与撤销、CSS 和 Markdown 导出。设置中可选择外观、语言和显示的色值格式。

## English

Only the latest app build and its SHA-256 checksum are available on the Releases page. Earlier changes are recorded here.

### v1.3.1 · 2026-12-23

- Restored window dragging from the title and empty areas in both Studio views. Fields, sliders, swatches and the canvas keep their own interactions. [#1](https://github.com/haohaiHuang/Color-value/issues/1)
- Reference swatches enlarge on hover, press or keyboard focus. The selected color stays enlarged without a white inner border. The end swatches expand inward. [#2](https://github.com/haohaiHuang/Color-value/issues/2)
- Passing contrast results split the full row evenly between the Aa sample and ratio. When a change is needed, the current and suggested colors remain side by side. [#3](https://github.com/haohaiHuang/Color-value/issues/3)
- Improved HEX formatting, WCAG calculations and photo previews. On macOS 15.2 through 26, local segmentation reuses analysis of the same photo and exits after about 15 seconds of inactivity.

### v1.3.0 · 2026-12-23

- Combined the picker and Studio in one app. Switch views without losing edits, choose a startup window and share language settings. The picker and contrast foreground start at `#466788`.
- Added six editable templates, contrast suggestions, CSS copying and PNG export. Photo recoloring includes local object selection, range adjustment, exclusions and undo.
- Added optional screenshot reconstruction through Codex, Pi or a manually configured cloud service. Refresh the vision model list and confirm the recipient before sending.

### v1.2.0 · 2026-12-17

- Attached panels stay open when switching apps. Edit the large HEX value directly and press Esc to restore it.
- Fixed clipping at both ends of the hue slider. Harmony now groups 11 swatches into analogous, complementary, split-complementary and triadic colors.
- Removed the appearance switch from Tints and Harmony and standardized panel colors, typography and spacing.

### v1.1.0 · 2026-12-16

- Added attached contrast and palette panels with separate foreground and background inputs, WCAG grades and text samples.
- Added role colors, fill and undo controls, CSS and Markdown export, and settings for appearance, language and color formats.
