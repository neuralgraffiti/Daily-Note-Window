# Daily Note Window V2 Prototype

Daily Note Window 使用一个极轻的 macOS Launcher 唤起 Obsidian 原生编辑器弹窗。

## 0.2.4

- Daily Note 原生窗口显式解除与 Obsidian 主窗口的父子关系。
- 最小化和恢复时都会重新确认窗口独立；目标是黄色按钮只影响 Daily Note 自身。
- 双击 Option、跨 Space 召回、置顶、日期切换和 Obsidian 原生编辑保持不变。

## 0.2.3

- 双击 Option 时，正在输入的窗口会隐藏；后台或其他桌面的窗口会被召回当前桌面并聚焦。
- 召回过程短暂加入所有 Space，随后固定到当前 Space；不会改动窗口所在显示器和尺寸。
- 未置顶、置顶、最小化以及全屏 Space 使用同一套窗口语义。

## 0.2.2

- 双击 Option 在显示与隐藏之间切换，置顶和未置顶使用同一条控制链路。
- 专用窗口隐藏 Obsidian 内嵌反向链接区域，主窗口不受影响。
- 通过目标 pop-out 的 Electron Window ID 精确控制窗口，避免多窗口或重载后命中错误实例。

目标架构：

- `DailyNoteWindowV2Launcher` 只负责双击 Option 和精确唤起。
- Obsidian 插件打开并复用一个专用 pop-out `MarkdownView`。
- Daily Note Markdown 文件仍是唯一真相源。
- 上一天、下一天、点击日期回到今天、局部明暗主题和置顶入口保留。

## 架构

- Launcher：双击 Option、登录启动、后台启动 Obsidian、精确唤起插件 socket。
- Obsidian 插件：复用一个专用 pop-out `MarkdownView`，提供日期切换、局部主题与置顶。
- Markdown 文件：唯一真相源；不建立第二套笔记数据库。

## 当前已验证

- 插件 TypeScript 类型检查与 bundle 通过。
- Launcher Swift 测试与 release build 通过。
- 打包脚本显式重编 release，并验证安装二进制包含当次启动诊断代码，避免复制旧产物。
- Launcher 通过 Unix socket 只创建或复用一个 `612 × 780` 专用 pop-out。
- 专用窗口出现在 Built-in Retina Display，测试主窗口没有被一起带到前台。
- Electron 窗口句柄匹配成功；窗口层级回读为 floating，置顶真实生效。
- Obsidian 原生 MarkdownView 已加载任务列表、嵌套列表、标题、分割线、链接与行内代码。

以下内容仍必须继续验收，不能视为正式可替换：

- 完整冷启动时是否始终不闪出主窗口。
- 失焦后是否只聚焦专用弹窗。
- 上一天、下一天、点击日期回到今天和窗口复用的连续操作。
- 标题折叠、快捷键、图片粘贴、主题与用户正式插件的累计回归。
- 极端窗口尺寸、不同 macOS/Obsidian 版本和多显示器恢复仍需跨设备累计回归。

注意：`show` 的产品语义就是聚焦编辑器，因此会抢键盘焦点。自动 GUI 测试必须安排在用户没有输入时执行；仅把窗口放到另一块显示器并不能隔离键盘焦点。

运行诊断位于：

- `/tmp/com.nar.daily-note-window-startup.log`
- `/tmp/com.nar.daily-note-window-diagnostics.json`
- `/tmp/com.nar.daily-note-window-plugin-diagnostics.json`

## 构建

```bash
npm install
npm run check
swift test
swift build -c release
```

完整构建、图标与 App Bundle：

```bash
./scripts/build-all.sh
```

安装插件与 App：

```bash
./scripts/install-plugin.sh "/absolute/path/to/vault"
./scripts/install-app.sh
open -a "$HOME/Applications/Daily Note Window Standalone.app"
```

## 开发期入口

插件命令：`Show Daily Note Window V2`

Launcher 手动唤起：

```bash
swift run DailyNoteWindowV2Launcher --show
```

直接通过 SwiftPM 运行时不会默认注册双击 Option；打包后的 App 会注册，避免开发进程与正式 App 冲突。
