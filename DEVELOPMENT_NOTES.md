# PasteFlow v2.0 开发文档

> 本文档记录了 PasteFlow v2.0 全新重构后的核心架构、存储与安全设计、模块职责及构建发布流程。

---

## 项目简介

PasteFlow 是一款纯原生 macOS 剪贴板历史管理工具。v2.0 版本全面重构了底层架构，采用 **SQLite WAL + AES-256-GCM 静态加密 + 内存 FTS5 trigram 全文检索 + Vision OCR + Paste Stack**，同时保持零第三方外部依赖。

- **当前版本**：`v2.0.0` (Build 9)
- **Bundle ID**：`com.nick.pasteflow`
- **URL Scheme**：`pasteflow://`（兼容 `pasto://`，支持 `pasteflow://stack`、`pasteflow://search?q=...`）
- **最低系统要求**：macOS 13.0 (Ventura)
- **构建方式**：Swift Package Manager（`swift-tools-version: 6.0`，Swift 5 language mode）

---

## 目录结构

```
PasteFlow/
├── Sources/PasteFlow/
│   ├── App/
│   │   ├── main.swift                  # NSApplication 手动启动入口
│   │   └── AppDelegate.swift           # 依赖注入装配中心、菜单栏、热键、URL Scheme、自动更新入口
│   ├── Models/
│   │   ├── Models.swift                # ClipItem、ClipItemKind、Pinboard、HistoryRetention、ColorParser、ShortcutBinding
│   │   └── PasteSettings.swift         # UserDefaults 偏好设置与 SMAppService 开机自启
│   ├── Services/
│   │   ├── CryptoVault.swift           # AES-256-GCM 透明加解密（Keychain 主密钥，魔数 PFLOWENC1）
│   │   ├── SQLiteStore.swift           # WAL 模式加密 SQLite + 内存 FTS5 trigram 搜索引擎
│   │   ├── StorageService.swift        # 历史数据读写、去重、渐进式冷启动加载、富文本外置与保留期清理
│   │   ├── ClipboardMonitor.swift      # 0.25s 剪贴板轮询、PasteStackModel、直接粘贴(CGEvent)、Handoff 识别
│   │   ├── EnrichmentService.swift     # Vision OCR、LinkPresentation 链接预览、CoreSpotlight 索引
│   │   ├── HotKeyManager.swift         # Carbon RegisterEventHotKey 全局快捷键管理
│   │   ├── QuickLookController.swift   # QLPreviewPanel 快速预览控制器
│   │   ├── AsyncImageCache.swift       # ImageIO 异步缩略图下采样与内存缓存
│   │   ├── SoundManager.swift          # 复制/粘贴音效反馈
│   │   └── UpdateManager.swift         # 原生 GitHub Releases API 检查更新与静默 DMG 安装
│   └── UI/
│       ├── Shelf/                      # 底部横向弹层（ShelfPanel/ShelfView/ClipCardView/PreviewPanel/MoreMenuPanel/RichTextEditorSheet）
│       ├── PasteStack/                 # 顺序粘贴队列悬浮窗（PasteStackWindow）
│       ├── Settings/                   # macOS 系统设置风格多 Tab 设置窗口（SettingsView/SettingsTabs/SettingsComponents）
│       └── Onboarding/                 # 首次启动权限与快捷键引导页（OnboardingWindow）
├── Tests/PasteFlowTests/
│   └── PasteFlowTests.swift            # Swift Testing 单元测试套件
├── Resources/
│   ├── Info.plist                      # 应用元信息（v2.0.0 / Build 9）
│   └── Assets/AppIcon.icns             # 应用图标
├── scripts/
│   ├── build.sh                        # Release 编译 + 组装 .app + 符号裁剪 + 代码签名
│   ├── run.sh                          # 调用 build.sh + 安装到 /Applications/PasteFlow.app + 启动
│   └── dist.sh                         # 运行 swift test + build.sh + 生成 dist/PasteFlow.dmg + 输出 SHA256
└── Package.swift
```

---

## 核心架构设计

### 1. 静态加密存储与冷启动渐进加载
- **存储路径**：`~/Library/Application Support/PasteFlow/`
  - `pasteflow.sqlite` — SQLite WAL 数据库，仅明文存储结构索引列（`id`、`kind`、`content_hash`、`created_at`、`last_used_at`、`is_pinned`），实体 JSON 载荷全部经 AES-256-GCM 加密后写入 `encrypted_payload`。
  - `images/`、`blobs/` — 图片与大体积富文本（RTF / HTML / RTFD）外置加密文件，目录权限 `0700`，文件权限 `0600`。
- **密钥管理**：`CryptoVault` 使用 macOS Keychain（service: `com.nick.pasteflow.vault`）托管 256-bit 主密钥；读取异常时不会覆盖已有密钥，保障数据安全。
- **渐进加载**：冷启动时同步加载前 200 条最新记录并建入内存 FTS5，其余历史记录在后台线程异步解码合并，启动即用。

### 2. 毫秒级全文检索（FTS5 Trigram）
- `SQLiteStore` 维护一个纯内存的 `:memory:` FTS5 虚表（`tokenize='trigram'`），同时索引标题、正文、OCR 识别文字、URL 与来源应用名，支持中英文任意子串实时匹配且不落盘任何明文索引。

### 3. 剪贴板捕获与自动粘贴
- `ClipboardMonitor` 以 0.25s 间隔轮询 `NSPasteboard.general.changeCount`，自动过滤：
  - 自身写入（`skipChangeCount`）
  - 敏感/瞬态剪贴板标记（`ConcealedType` / `TransientType` 等）与用户配置的忽略应用列表
  - 识别 Apple 通用剪贴板（Handoff）与覆盖层截屏工具来源
- 粘贴时通过 `CGEvent` 模拟 `Cmd+V`（需要辅助功能权限），支持原样粘贴与纯文本粘贴，并支持 **Paste Stack** 顺序队列模式。

### 4. 自动更新（GitHub Releases）
- `UpdateManager` 直连 `https://api.github.com/repos/thesadboy/PasteFlow/releases/latest`，在菜单栏「检查更新…」与「设置 → 关于」中均已接入，支持下载进度条、自动挂载 DMG 覆盖 `/Applications/PasteFlow.app`、清除隔离属性并重启应用。

---

## 构建、测试与发布

```bash
# 运行单元测试（Swift Testing）
swift test

# 开发调试：编译、安装到 /Applications 并启动
./scripts/run.sh

# 仅编译打包 build/PasteFlow.app
./scripts/build.sh

# 发布打包：运行测试 + 编译 + 生成 dist/PasteFlow.dmg
./scripts/dist.sh
# 若需跳过测试：
SKIP_TESTS=1 ./scripts/dist.sh
```

> **签名提示**：`scripts/build.sh` 会自动检测本机是否有名为 `"local dev"` 的自签证书；存在时优先使用该证书签名（可避免开发期辅助功能权限反复失效），否则回退为 ad-hoc 签名（`-`）。
