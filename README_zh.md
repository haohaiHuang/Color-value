# 拾色 ColorValue

[English](README.md) · **简体中文**

在 Mac 上取一个屏幕颜色，复制 HEX，检查文字是否清晰。打开 Studio，还可以把颜色直接用到模板或照片上。

**[下载最新版](https://github.com/haohaiHuang/Color-value/releases/latest/download/ColorValue.app.zip)** · [安装说明](#安装) · [更新履历](docs/CHANGELOG.md) · [Studio 使用指南](docs/Studio.md)

适用于 Apple 芯片 Mac，需 macOS 15.2 或更高版本。

![Studio 模板配色窗口，左侧从参考图取色，中间预览作品，右侧编辑颜色并检查对比度](docs/studio.png)

## v1.3.1 更新

- 拖动 Studio 标题或侧栏留白即可移动窗口。输入框、滑杆、画布和色块保留原来的操作。
- 参考图下方的色块去掉白色内框。移开指针后，当前选色仍保持放大。
- 达标时，Aa 样张与对比度读数并排占满一行。未达标时，仍能对照原色和建议色。
- 加快 HEX 和对比度计算。照片换色在同一张图上连续选取不同物体时，可以复用本机分析结果。

[查看发布说明与实测数据](https://github.com/haohaiHuang/Color-value/releases/latest) · 仅提供最新版安装包，历版变化见[更新履历](docs/CHANGELOG.md)。

## 取色与配色

<p>
  <img src="docs/picker.png" width="46%" alt="拾色面板，当前色为 #466788，可编辑 HEX、调整颜色并复制色值">
  <img src="docs/palette.png" width="44%" alt="配色参考面板，展示角色色、预览、自检和导出">
</p>

| 想做什么 | 操作 |
| --- | --- |
| 复制屏幕上的颜色 | 按 ⌥⌘C，点一下即可复制 HEX。按 Esc 取消。快捷键被占用时，可用面板上的吸管取色。 |
| 修改或转换色值 | 点击大号 HEX，输入 `#466788`、`466788` 或三位简写。回车确认，Esc 还原。默认显示 RGB、HSL 和 OKLCH，可在设置中选择 1 至 5 种格式。 |
| 检查 WCAG 对比度 | 打开「对比度」，分别输入前景色和背景色，或把当前取色填入任一栏。查看正文、大字和图形的判定及文字样张。重新取色不会覆盖这两栏。 |
| 生成配色 | 打开「配色参考」，从当前颜色衍生或选择预设。切换明暗、色阶和和谐配色，按需复制 CSS 变量或 Markdown 角色清单。 |

左键点菜单栏图标可隐藏或唤回面板，右键可直接取色。按 ⌘, 打开设置，选择外观、语言和启动窗口。对比度和配色面板在切换应用时保持展开，按 Esc 或点关闭按钮即可收起。

## Studio 工作台

点击主面板标题旁的「Studio」进入，点「拾色」返回。切换会保留本次编辑，退出前请导出作品。

- **模板配色 · ⌘1**　从六套内置作品中选择一套。点选文字或底色，拖入参考色，预览对比度建议。按 ⌘Z 撤销，完成后可复制 CSS 或导出 PNG。
- **照片换色 · ⌘2**　打开照片，点选物体，用「范围」和「排除误选」修正选区。选择新颜色，按住对比查看原图，最后导出 PNG。

普通取色使用系统取色器，无需录屏权限。冻结屏幕（⇧⌘F）需要录屏权限。内置模板和照片换色在本机处理。macOS 15.2 至 26 使用随包提供的模型，macOS 27 及以上使用系统 Vision。

**可选的截图重建**需要单独配置服务。确认接收方并点击「发送并生成」后才会发送截图。本机代理也可能将截图转交给模型服务商，使用前请检查图片内容和费用。[了解截图重建](docs/Studio.md#从截图生成试色稿)

## 安装

1. 下载 [ColorValue.app.zip](https://github.com/haohaiHuang/Color-value/releases/latest/download/ColorValue.app.zip)。如需校验，将 [SHA256SUMS.txt](https://github.com/haohaiHuang/Color-value/releases/latest/download/SHA256SUMS.txt) 保存到同一目录，在该目录运行 `shasum -a 256 -c SHA256SUMS.txt`。
2. 退出正在运行的旧版，解压后把「拾色.app」拖入「应用程序」。
3. 应用使用本地自签名，未经 Apple 公证。若 macOS 无法验证开发者，请先确认来源和校验值，再按 [Apple 的说明](https://support.apple.com/zh-cn/102445)操作。若出现损坏或恶意软件警告，请停止安装。

### 从源码构建

需要 Apple 芯片 Mac、安装在 `/Applications/Xcode.app` 的完整 Xcode 和 `uv`。从仓库根目录运行以下命令。首次构建会下载 Python 依赖、ONNX Runtime 和离线分割模型。

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
bash scripts/setup-signing.sh
bash ./check.sh
open .build/拾色.app
```

签名脚本会在登录钥匙串中建立本地代码签名身份 `ColorValue Dev`，已有该身份时可跳过。检查脚本会构建、运行测试并打包应用。

## 许可

代码采用 [MIT 许可](LICENSE)。内置照片、字体、模型和依赖库见[第三方资源说明](docs/ThirdParty.md)。
