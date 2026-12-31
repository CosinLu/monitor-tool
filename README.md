# MonitorTool

一个面向 Apple Silicon Mac 的超轻量菜单栏系统监控工具。

## 效果预览

![MonitorTool CPU、内存与 App 占用预览](docs/images/monitor-overview.png)

![MonitorTool 电池与温度预览](docs/images/monitor-battery-temperature.png)

## 下载安装

前往 [Releases](https://github.com/CosinLu/monitor-tool/releases) 下载最新版。

当前版本：

- [MonitorTool.app.zip v1.0.0](https://github.com/CosinLu/monitor-tool/releases/download/v1.0.0/MonitorTool.app.zip)

下载后解压，双击 `MonitorTool.app` 运行，菜单栏会显示监控图标。

## 功能

- 原生 macOS 主窗口（带标准标题栏、可拖动与缩放，支持 Dock 图标和菜单栏图标同时或单独唤出）。
- 菜单栏支持 `waveform.path.ecg` 图标及可选实时指标（CPU / 内存 / 温度），左键切换主窗口，右键打开快捷菜单。
- 独立设置窗口，支持在应用内使用 `Command + ,` 呼出，包含开机自动启动（`SMAppService`）、在 Dock 中显示、在菜单栏显示及实时指标项、刷新频率等配置。
- CPU 使用率与最近 60 秒趋势。
- 内存已用 / 总量 / 可用 / 压力状态。
- CPU / 内存区域可按需查看独立进程占用详情窗口。
- 本 App 当前 CPU 使用率与内存占用。
- 电池电量、充电状态、剩余时间、系统低电量模式。
- 系统热状态与实时温度，优先读取 Apple Silicon HID 传感器。
- HID 不可用时低频短采样尝试 `sudo -n powermetrics`，失败则降级为热状态。
- 可切换刷新频率（省电 / 标准 / 实时），修改后立即生效；窗口关闭或系统休眠时自动降频/暂停采样。
- 支持 `Command + W` 关闭窗口、`Command + Q` 或底部“退出”按钮退出应用。

## 技术栈

- 语言：Swift
- UI：纯 AppKit + CoreGraphics（零 SwiftUI / Combine 依赖，低内存设计，常驻物理内存 < 20 MB）
- 系统数据：Mach API、IOKit、`ProcessInfo`、`ServiceManagement`
- 构建：Swift Package Manager
- 最低系统：macOS 13

## 从源码构建与安装

当前环境没有 `xcodebuild`，因此使用 Swift Package Manager 构建，手动组装并签名 `.app` Bundle，然后直接安装到 `/Applications/MonitorTool.app`（不会在项目目录保留 `.app`）。

```bash
# 一键发布构建、签名并安装到 /Applications/MonitorTool.app
./build.sh

# 运行 App
open /Applications/MonitorTool.app
```

> 注意：推荐始终运行 `/Applications/MonitorTool.app`，以正确加载 `Info.plist`、`AppIcon.icns` 及 macOS 登录项开机自启（`SMAppService`）。App 图标为监控样式（`waveform.path.ecg`），可通过 `generate-icon.swift` 重新生成 `AppIcon.icns`。

## 窗口、Dock 与菜单栏交互

- **Dock 显示**：默认启动后在 Dock 中显示，点击 Dock 图标可唤出主窗口；可在设置中开关“在 Dock 中显示”。
- **菜单栏显示**：默认在菜单栏显示 `waveform.path.ecg` 图标，可在设置中开关“在菜单栏中显示”，并自由勾选在菜单栏实时显示 CPU / 内存 / 温度数值；系统会确保至少保留 Dock 或菜单栏之一显示。
- **快捷键**：应用内支持 `⌘,` 打开独立设置窗口、`⌘1` 显示主窗口、`⌘W` 关闭当前窗口、`⌘Q` 退出应用。
- **主窗口与降频**：关闭或最小化主窗口后应用继续在后台运行，并自动降低采样频率；再次打开时恢复高频刷新。

## 实时温度

App 默认会随每次采样尝试读取 Apple Silicon HID 温度传感器，不需要管理员权限。弹窗打开时按当前刷新频率实时更新温度，关闭后随采样降频。

如果 HID 温度不可用，App 会低频尝试一次短生命周期的 `sudo -n /usr/bin/powermetrics --samplers thermal -n 1 -i 1000` 作为兜底。这个进程不会常驻：最多 60 秒尝试一次，每次采样完成或超时后退出。若系统未给免密 sudo 或 `powermetrics` 输出里没有摄氏温度，温度显示为 `--°C`，并提示“需要权限或不可用，已降级”。

读取成功时，弹窗显示平均温度、最高温度、最低温度、来源和传感器数量。macOS 官方 `ProcessInfo.processInfo.thermalState` 仍会始终展示，因为它是系统公开的热状态信号。

温度更新频率：

- HID 温度随主采样刷新：弹窗打开时按当前刷新频率更新，关闭后降频。
- 自动 `powermetrics` 兜底最多 60 秒尝试一次，避免频繁启动 root 工具。
- 热状态行右侧的“授权刷新”按钮会手动触发一次系统管理员授权弹窗，通过 `osascript ... with administrator privileges` 短时运行 `powermetrics`。App 不保存密码，采样结束后进程退出。

## 电源与采样模式

电池区域会展示电量、充电状态、系统电源模式和 App 采样模式：

- 充电状态会显示为“充电中”“已连接电源”或“使用电池”。
- 系统低电量模式开启时，电池图标和“电源模式”显示为黄色。
- 采样模式显示当前刷新频率：省电、标准或实时。
- 切换刷新频率后，当前采样 Timer 会立即重建并生效。

## 本 App 占用

弹窗中会显示 MonitorTool 自身的 CPU 使用率和内存占用：

- CPU 使用率通过当前进程 user/system CPU time 的采样差值计算。
- 内存使用 Mach `task_vm_info.phys_footprint`，更接近当前进程实际内存足迹。
- 该采样在进程内完成，不额外启动命令行工具。

## 进程详情

CPU 和内存区域提供“查看详情”按钮，用于按需查看当前进程占用：

- CPU 详情按 CPU 使用率排序。
- 内存详情按内存占用排序。
- 进程列表通过一次性 `ps` 采样生成，关闭详情窗口后不持续读取。
- 只展示占用信息，不提供杀进程、清理或卸载功能。

## 隐私

- 不上传、不记录、不分析用户数据
- 不请求辅助功能、全磁盘访问、网络、定位等权限
- 可选使用 `powermetrics` 需要系统授予 root 执行权限；App 不保存密码，不保留 root 后台进程
- 不采集进程列表或读取用户文件

## 退出方式

弹窗底部点击“退出”会调用 `NSApp.terminate(nil)`，正常结束 AppKit 事件循环并释放资源。
