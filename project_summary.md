# BySide 项目概况与架构文档

## 1. 项目简介
**BySide** 是一款跨平台的桌面伴侣应用，允许用户通过移动设备（或另一台电脑）远程控制 PC 的音量、媒体播放，并监控系统性能。项目采用 **C/S 架构**，由运行在 PC 上的 **Agent** 服务端和运行在移动设备上的 **Client** 客户端组成。

## 2. 技术架构概览

### 2.1 通信协议
*   **传输层**: TCP Socket (基于 WebSocket 协议或自定义 JSON 协议) / UDP (用于设备发现)。
*   **数据格式**: JSON。客户端发送指令（如 `setVolume`, `getPerformance`），服务端返回状态更新。
*   **发现机制**: UDP 广播，允许客户端自动发现局域网内的 Agent。

### 2.2 目录结构
*   **`agent/`**: 服务端代码 (C# .NET 8.0)
*   **`client/`**: 客户端代码 (Flutter)

---

## 3. 核心模块详解

### 3.1 服务端 (Agent) - C#
负责与 Windows 系统底层 API 交互，提供控制和监控能力。

*   **核心服务**:
    *   **`AudioService.cs`**: 使用 **NAudio** 和 **CoreAudio API** (MMDevice API) 管理音频会话。
        *   *功能*: 获取主音量/应用音量、静音控制、提取应用图标。
        *   *优化*: 实现了 **图标缓存机制** (`Dictionary<int, string>`)，避免重复提取图标导致的内存泄漏。
    *   **`PerformanceService.cs`**: 使用 `System.Diagnostics.PerformanceCounter` 和 Win32 API (`GlobalMemoryStatusEx`)。
        *   *功能*: 监控 CPU、内存可用量、GPU (3D引擎) 使用率。
        *   *优化*: 包含 **GPU 实例数量检测**，当检测到过多 GPU 引擎时发出警告（大于 50 个实例时），防止过度占用资源。
    *   **`MediaService.cs`**: (推测) 用于控制媒体播放（上一曲/下一曲/暂停）及获取媒体信息。
    *   **`ScreenCaptureService.cs`**: 提供屏幕截图功能 (GDI+ / BitBlt)。

*   **性能特点**:
    *   长期运行的后台服务。
    *   资源敏感型操作（如 GPU 计数器、GDI 图标提取）已进行针对性优化。

### 3.2 客户端 (Client) - Flutter
负责展示 UI 和用户交互，通过 WebSocket 与 Agent 通信。

*   **状态管理**:
    *   **`AppProvider`**: 全局状态管理器 (Provider 模式)。
        *   维护连接状态 (`SocketService`)。
        *   维护数据缓存：`_audioSessions` (音频列表), `_performanceInfo` (性能数据), `_mediaInfo` (媒体信息)。
        *   **逻辑处理**: 包含置顶/隐藏应用的逻辑 (`_pinnedApps`, `_hiddenApps`)，以及可见音频会话的排序逻辑。

*   **主要界面**:
    *   **`ConnectionScreen`**:
        *   *布局*: 垂直布局，顶部为手动连接 (IP/Port)，底部为设备扫描列表。
        *   *功能*: UDP 设备发现，手动 IP 连接。
    *   **`HomeScreen`**:
        *   *导航*: 使用固定宽度 (250) 的 `NavigationDrawer` 侧边栏。
        *   *页面*: 承载音量、媒体、性能三个子页面。
    *   **`VolumeScreen`**:
        *   *功能*: 主音量滑块，应用音量列表。
        *   *交互*: 支持应用置顶 (Pin)、隐藏 (Hide)。隐藏的应用收纳在底部折叠栏中。
    *   **`MediaScreen`**:
        *   *功能*: 媒体封面显示、播放控制。
        *   *优化*: 图片加载启用了 `gaplessPlayback` 防止闪烁。
    *   **`PerformanceScreen`**:
        *   *布局*: 双列网格自适应布局 (Expanded + Column/Row)。
        *   *展示*: CPU、内存、GPU 实时折线图 (fl_chart)。
        *   *优化*: 图表移除了过渡动画 (`duration: 0`) 以消除视觉变形，确保数据平滑滚动。

---

## 4. 当前功能状态 (最新)

| 模块 | 功能点 | 状态 | 备注 |
| :--- | :--- | :--- | :--- |
| **连接** | UDP 自动发现 | ✅ | |
| | 手动 IP 连接 | ✅ | 界面已优化为垂直布局 |
| **音量** | 主音量控制 | ✅ | |
| | 应用音量控制 | ✅ | |
| | 应用管理 (置顶/隐藏) | ✅ | 状态暂存于内存，重启重置 |
| **媒体** | 播放/暂停/切歌 | ✅ | |
| | 封面/元数据显示 | ✅ | |
| **性能** | CPU/内存/GPU 监控 | ✅ | GPU 监控已恢复，带警告机制 |
| | 历史趋势图表 | ✅ | 动画已优化，无溢出问题 |
| **UI/UX** | 品牌标识 (BySide) | ✅ | 全局统一 |
| | 响应式布局 | ✅ | 性能页卡片自适应填充高度 |
