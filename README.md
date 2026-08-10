# Daily Note Window

> 把 Obsidian Daily Note 变成一个可以随时召回的轻量 macOS 浮动窗口。

[![Beta](https://img.shields.io/badge/status-beta-f05a5a)](https://github.com/Nar101/Daily-Note-Window/releases)
[![CI](https://github.com/Nar101/Daily-Note-Window/actions/workflows/ci.yml/badge.svg)](https://github.com/Nar101/Daily-Note-Window/actions/workflows/ci.yml)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111)](docs/INSTALL.md)
[![MIT License](https://img.shields.io/badge/license-MIT-3da639)](LICENSE)

<p align="center">
  <img src="docs/assets/daily-note-window-hero.png" width="720" alt="Daily Note Window showing a privacy-safe demo note">
</p>

Daily Note Window 保留 Obsidian 原生 Markdown 编辑能力，同时提供一个接近 Raycast 的轻量入口：双击 `Option` 显示或隐藏今日日记。

## 特性

- 双击 `Option` 全局显示/隐藏。
- 直接编辑真实 Daily Note Markdown 文件，不建立第二份数据。
- 复用 Obsidian 原生编辑器：标题折叠、任务列表、图片、链接、快捷键和插件能力保持一致。
- 上一天、下一天，点击日期回到今天。
- 置顶、局部深浅色和可调整窗口。
- 从其他 macOS Space 召回，不改变原显示器和窗口尺寸。
- 最小化和恢复时显式保持 Daily Note 窗口无父窗口关系。

## 它不是什么

Daily Note Window 不是一款独立 Markdown 编辑器，也不是快捷摘录输入框。它是一款 **Obsidian-powered macOS utility**：

- Obsidian 插件负责打开并复用原生 `MarkdownView`。
- 轻量 macOS Launcher 负责全局双击 `Option` 和唤起 Obsidian。
- Markdown 文件始终是唯一真相源。

```mermaid
flowchart LR
    A["Double Option"] --> B["macOS Launcher"]
    B -->|"local Unix socket"| C["Obsidian plugin"]
    C --> D["Native MarkdownView pop-out"]
    D <--> E["Daily Note Markdown file"]
```

## Beta 要求

- macOS 14 或更高版本。
- Obsidian 1.8 或更高版本。
- 当前 Release 中的 Launcher 为 Apple Silicon (`arm64`) 构建。
- Launcher 需要“辅助功能”和“输入监听”权限才能识别全局双击 `Option`。

安装、升级、权限与卸载说明见 [docs/INSTALL.md](docs/INSTALL.md)。

## 已知限制

- 编辑窗口运行在 Obsidian 进程中，macOS 台前调度可能仍将它与 Obsidian 归为同一应用组。
- Beta App 为 ad-hoc 签名，未经 Apple 公证；Gatekeeper 可能需要手动确认。
- 当前同一时间只支持一个 Vault 占用 Launcher socket；多 Vault 选择尚未产品化。
- 双击 `Option` 暂时固定，还没有图形化快捷键设置。
- 未进入 Obsidian 社区插件市场，Beta 需要手动安装。

## 隐私

Daily Note Window 不上传笔记，不包含遥测，不运行网络服务。Launcher 只监听修饰键与“是否形成其他键鼠组合”，不记录键入内容。详见 [PRIVACY.md](PRIVACY.md)。

## 开发

```bash
npm ci
npm run check
swift test
./scripts/build-all.sh
./scripts/package-release.sh
```

详细架构与边界见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)，参与开发见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## Roadmap

- 图形化选择 Vault 与快捷键。
- Developer ID 签名、公证和更友好的安装器。
- Intel/Universal 构建与更完整的多显示器回归。
- 根据 Beta 反馈决定是否提交 Obsidian 社区插件市场。

## License

[MIT](LICENSE) © 2026 Nar
