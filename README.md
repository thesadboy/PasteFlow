<div align="center">

  <img src="docs/assets/app-icon.png?v=2" width="128" height="128" alt="PasteFlow Logo" style="border-radius: 26px; box-shadow: 0 8px 24px rgba(0,0,0,0.25);" />

  # PasteFlow (流贴)

  **重新想象 macOS 剪贴板的流转体验**  
  更快、更轻、更安全。为极致键盘党、开发者与设计师量身打造的纯原生 macOS 剪贴板管理器。

  [![macOS](https://img.shields.io/badge/macOS-13.0%2B-blue.svg?style=flat-square&logo=apple)](https://apple.com)
  [![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg?style=flat-square&logo=swift)](https://swift.org)
  [![Release](https://img.shields.io/github/v/release/thesadboy/PasteFlow?style=flat-square&color=purple)](https://github.com/thesadboy/PasteFlow/releases)
  [![License](https://img.shields.io/badge/License-MIT-green.svg?style=flat-square)](LICENSE)
  [![Website](https://img.shields.io/badge/Website-GitHub%20Pages-informational?style=flat-square)](https://thesadboy.github.io/PasteFlow/)

  [官方网站 & 在线模拟体验](https://thesadboy.github.io/PasteFlow/) · [下载最新 DMG](https://github.com/thesadboy/PasteFlow/releases) · [问题反馈](https://github.com/thesadboy/PasteFlow/issues)

</div>

---

## ✨ v2.0 核心特性

- **🔐 静态全量加密与本地隐私架构**：
  - 底层采用 **SQLite WAL + AES-256-GCM 透明加密**，主密钥托管于 macOS Keychain，磁盘数据库与富文本/图片文件**零明文落盘**；
  - 自动过滤 1Password / 钥匙串等隐私应用以及系统敏感/瞬态剪贴板标记，绝无外部遥测与数据上传。

- **⚡ 毫秒级全文检索（FTS5 + OCR + Spotlight）**：
  - 内置内存 **SQLite FTS5 trigram** 搜索引擎，万级历史记录下仍可毫秒级中英文子串实时检索；
  - 集成 Apple **Vision** 框架自动对截图与图片进行中英文 OCR 文字识别，图片内文字可直接搜索；
  - 集成 **LinkPresentation** 自动抓取网页链接的标题、站点图标与预览图。

- **📚 Paste Stack（顺序粘贴队列）**：
  - 按 `⇧ ⌘ C` 呼出独立悬浮队列窗口，开启录制后连续复制的多条内容自动入队，按顺序逐条粘贴，适合批量填表与资料搬运。

- **🧊 沉浸式横向卡片流与零焦点争夺**：
  - 基于 `.nonactivatingPanel` 悬浮设计，唤出时不抢占当前应用光标；
  - 支持 **QuickLook 原生空格预览**、**富文本在线编辑**、**多 Pinboard 分组归属**、**URL Scheme（`pasteflow://`）** 与 **Apple 通用剪贴板（Handoff）**。

- **🪟 多维内容与 Finder 文件流转**：
  - 完整支持文本、富文本（RTF / HTML / RTFD）、网页链接、图片、十六进制/RGB 颜色色块以及 Finder 文件列表。

- **🔄 原生无缝自动更新**：
  - 内置 GitHub 镜像代理加速（`gh-proxy.com`），失败时静默回退直连 GitHub Releases API，零第三方依赖；支持界面进度条、自动挂载 DMG 覆盖安装与平滑重启。

---

## ⌨️ 快捷键速查

| 操作 | 快捷键 | 说明 |
| :--- | :--- | :--- |
| **唤出 / 隐藏主面板** | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>V</kbd> | 全局呼出横向卡片流（可在设置中自定义） |
| **唤出 Paste Stack** | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>C</kbd> | 打开顺序粘贴队列悬浮窗（可在设置中自定义） |
| **直接粘贴** | <kbd>↩ Return</kbd> 或 双击卡片 | 自动激活目标 App 并模拟粘贴 |
| **纯文本粘贴** | <kbd>⇧</kbd> <kbd>↩ Return</kbd> | 滤除富文本与排版格式（修饰键可自定义） |
| **快速粘贴前 9 项** | <kbd>⌘</kbd> <kbd>1</kbd> ~ <kbd>⌘</kbd> <kbd>9</kbd> | 按序号瞬时粘贴（修饰键可自定义） |
| **切换 Pinboard 分组** | <kbd>⌘</kbd> <kbd>←</kbd> / <kbd>⌘</kbd> <kbd>→</kbd> | 快速切换分组（可在设置中自定义） |
| **QuickLook 预览** | <kbd>Space</kbd> | 原生快速预览图片/文件/文本内容 |
| **关闭浮层** | <kbd>Esc</kbd> | 快速隐藏面板 |

---

## 🚀 安装与使用

### 方式 1：直接下载安装包（推荐）
前往 [GitHub Releases](https://github.com/thesadboy/PasteFlow/releases) 页面，下载最新的 `PasteFlow.dmg`，双击打开并将 `PasteFlow.app` 拖入 `Applications`（应用程序）目录即可。

### 方式 2：通过源码构建安装
```bash
# 1. 克隆代码仓库
git clone https://github.com/thesadboy/PasteFlow.git
cd PasteFlow

# 2. 运行单元测试
swift test

# 3. 编译并直接安装至 /Applications 启动体验
./scripts/run.sh
```

> **系统要求**：macOS 13.0 (Ventura) 及更高版本（原生支持 Apple Silicon 与 Intel）。

#### ⚠️ 首次打开提示「无法验证开发者」怎么办？
由于开源软件未加入苹果开发者公证，macOS Gatekeeper 会对下载的应用施加隔离属性。可在终端执行：
```bash
xattr -cr /Applications/PasteFlow.app
```
或在访达中按住 Control 点击应用图标选择「打开」。

---

## 🛠️ 项目架构

```
PasteFlow/
├── Sources/PasteFlow/
│   ├── App/          # 入口 main.swift 与 AppDelegate（依赖装配、菜单栏、热键、URL Scheme）
│   ├── Models/       # ClipItem、Pinboard、PasteSettings、快捷键与颜色解析模型
│   ├── Services/     # SQLiteStore(WAL+FTS5)、CryptoVault(AES-GCM)、StorageService、
│   │                 # ClipboardMonitor、EnrichmentService(OCR/Link/Spotlight)、
│   │                 # HotKeyManager、QuickLookController、AsyncImageCache、UpdateManager
│   └── UI/           # Shelf(底部弹层/卡片/预览/富文本编辑)、PasteStack、Settings、Onboarding
├── Tests/PasteFlowTests/  # Swift Testing 单元测试（加密落盘、FTS5 检索、渐进加载、去重与清理）
├── Resources/        # Info.plist 与 AppIcon.icns
├── scripts/          # build.sh（打包 .app）、run.sh（安装运行）、dist.sh（测试+打包 DMG）
├── docs/             # 官方网站 Landing Page（GitHub Pages）
└── Package.swift     # Swift Package 零外部依赖配置
```

---

## 📄 开源许可

本项目遵循 [MIT License](LICENSE) 开源协议。
