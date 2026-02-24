# Launchpad (macOS)

一个 macOS Launchpad 复刻项目，使用 SwiftUI 构建，目标是尽可能贴近原生 Launchpad 的布局、交互和动画体验。

> 免责声明：本项目仅用于学习与工程实践，不隶属于 Apple。
> 本项目 100% 由 Codex 完成。

## 功能特性

- 全屏启动与退出动画
- 自动扫描本机应用并分页展示
- 应用拖拽排序（支持跨页）
- 应用分组（Group / Folder）
- Folder 内应用拖出（Ungroup）并回到网格
- Folder 重命名
- 搜索应用（包含 Folder 内应用）
- 多种翻页方式：
  - 触控板横向手势
  - 支持横向滚轮的鼠标
  - 键盘左右方向键
- 空白区域点击退出、`Esc` 退出/返回

## 技术栈

- Swift 5
- SwiftUI
- Observation (`@Observable`)
- AppKit（窗口、图标、应用启动、事件监听）
- Xcode 工程（非 Swift Package）

## 架构概览

- `App/`：应用生命周期、窗口管理、全局事件监听
- `Models/`：`AppItem` / `AppFolder` / `LaunchpadItem` / `LaunchpadPage`
- `Services/`：
  - `ApplicationService`：扫描应用
  - `IconCacheService`：图标缓存与预加载
  - `PersistenceService`：布局持久化
  - `LaunchService`：启动应用
  - `HotKeyService`：全局热键
- `ViewModels/`：核心状态与拖拽/分页/分组逻辑
- `Views/`：主界面、网格、Folder 面板、分页、搜索 UI

## 项目目录

```text
Launchpad/
├── Launchpad/                  # App 源码
│   ├── App/
│   ├── Models/
│   ├── Services/
│   ├── Utilities/
│   ├── ViewModels/
│   └── Views/
├── Launchpad.xcodeproj
├── scripts/
│   └── release-dmg.ts         # 生成 DMG
└── README.md
```

## 快速开始

### 环境要求

- macOS 26.0+（当前工程部署目标）
- Xcode 17+
- Bun（仅在打包 DMG 时需要）

### 使用 Xcode 运行

```bash
git clone <your-repo-url>
cd Launchpad
open Launchpad.xcodeproj
```

在 Xcode 中选择 `Launchpad` Scheme，直接 Run 即可。

### 命令行构建

```bash
xcodebuild \
  -project Launchpad.xcodeproj \
  -scheme Launchpad \
  -configuration Debug \
  -destination 'platform=macOS' \
  build
```

## 打包发布（DMG）

```bash
bun run scripts/release-dmg.ts
```

产物默认输出到 `dist/` 目录。

## 数据与持久化

- 应用扫描目录：
  - `/Applications`
  - `/System/Applications`
  - `/System/Applications/Utilities`
  - `~/Applications`
- 布局持久化文件：
  - `~/Library/Application Support/Launchpad/layout.json`
