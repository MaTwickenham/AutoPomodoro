# AutoPomodoro

一个为 macOS 设计的极简菜单栏番茄钟。它不依赖手动点“开始计时”，而是根据系统闲置时间自动判断你是否进入专注、短暂停顿或真正离开工位，并在需要休息时用一个不抢键盘焦点的悬浮面板提醒你。

AutoPomodoro 的目标不是“管理任务”，而是尽量少打断、少配置、少操作，让专注计时自然地贴合真实工作节奏。

## 界面预览

### 菜单栏状态与控制

![菜单栏状态与控制](screenshots/任务栏图.png)

顶部状态栏显示当前剩余时间；菜单中可以直接开始、停止、继续、重置或强制休息。

### 到点提醒面板

![到点提醒面板](screenshots/提醒图.png)

到达专注目标后，会弹出一个不抢焦点的毛玻璃悬浮面板，并支持 `Space` 一键进入休息。

### 历史与图表

![历史与图表](screenshots/历史面板.png)

历史面板支持时间范围筛选、统计卡片、趋势图和 CSV 导出，便于回看自己的工作节奏。

### 偏好设置

![偏好设置](screenshots/偏好设置.png)

专注时长、暂停阈值、休息重置阈值、最短记录时长和开机自启动都可以持久化配置。

## 主要功能

- 自动专注检测
  - 基于系统 idle time 判断是否正在工作，无需手动每次开始计时。
- 五种状态流转
  - `专注中`、`短暂停顿`、`已休息`、`提醒中`、`已停止`。
- 菜单栏与 Dock 倒计时
  - 菜单栏显示当前倒计时；Dock 图标会叠加剩余时间或状态标记。
- 非抢焦点提醒面板
  - 使用 `NSPanel` 构建置顶毛玻璃提醒窗，支持 `Space` 一键进入休息。
- 手动控制
  - 支持开始专注、停止专注、继续专注、重置并重新开始、强制休息。
- 历史记录与图表
  - 按日期展示专注记录，并提供常见趋势图表。
- CSV 导出
  - 支持按时间范围导出历史记录为 CSV。
- 参数可调
  - 可自定义专注提醒时长、暂停阈值、休息重置阈值、最短记录时长。
- 开机自启动
  - 支持通过系统服务开启 Launch at Login。
- 睡眠/锁屏保护
  - 系统睡眠、屏幕睡眠、锁屏时会自动停止当前专注并回到休息态，避免后台误计时。

## 状态机说明

应用内部的核心状态如下：

| 状态 | 含义 | 行为 |
| --- | --- | --- |
| `active` | 正在专注 | 累加专注时长 |
| `paused` | 短暂停顿 | 暂停累加，但保留当前进度 |
| `away` | 已休息 | 专注归零，等待休息时长满足后重新进入专注 |
| `reminding` | 需要休息 | 弹出置顶提醒面板 |
| `stopped` | 手动停止 | 保留当前进度，等待用户继续或重置 |

典型流转：

- 正在工作时：`active`
- 短时间离开键盘：`paused`
- 离开足够久：`away`
- 达到专注目标：`reminding`
- 手动临时中断：`stopped`

## 历史与导出

历史面板提供三类能力：

- 数据卡片
  - 当前状态、当前范围统计、全部记录统计。
- 可视化
  - 最近 7 天专注时长柱状图。
  - 当前范围的工作日分布环形图。
  - 最近 14 天专注组数折线图。
- 导出
  - 支持选择 `最近 7 天`、`最近 30 天`、`本月`、`全部记录`、`自定义`。
  - 导出范围会同步作用于：
    - 历史列表
    - 汇总卡片
    - 图表
    - CSV 导出内容

CSV 字段包括：

- `id`
- `start_time`
- `end_time`
- `duration_seconds`
- `duration_minutes`
- `trigger_type`

## 设置项

当前可配置项：

- 专注提醒时长
- 短暂停顿阈值
- 休息重置阈值
- 最短记录时长
- 开机自启动

所有设置使用 `AppStorage` 持久化，历史记录使用 `SwiftData` 存储。

## 技术栈

- SwiftUI
- AppKit
- SwiftData
- Charts
- ServiceManagement
- CoreGraphics idle time API

关键实现点：

- 使用 `CGEventSource.secondsSinceLastEventType` 获取系统闲置时长。
- 使用 `NSPanel` 实现不抢焦点的提醒窗。
- 使用 `MenuBarExtra` 构建菜单栏主入口。
- 使用 `SwiftData` 记录专注 session。
- 使用 `NSSavePanel` 作为 CSV 导出面板。

## 项目结构

```text
AutoPomodoro/
├── AutoPomodoroApp.swift        # App 入口与场景定义
├── PomodoroEngine.swift         # 核心状态机与计时逻辑
├── MenuBarContentView.swift     # 菜单栏内容
├── HistoryView.swift            # 历史面板、图表、CSV 导出
├── SettingsView.swift           # 偏好设置
├── FocusSession.swift           # SwiftData 模型
├── ReminderWindowManager.swift  # 提醒面板管理器
├── FloatingReminderPanel.swift  # 提醒面板 SwiftUI 视图
└── LaunchAtLoginManager.swift   # 开机自启动逻辑
```

## 构建与运行

### 要求

- macOS 15.6+
- 一套支持 SwiftUI / SwiftData / Charts 的较新 Xcode

### 在 Xcode 中运行

1. 打开 `AutoPomodoro.xcodeproj`
2. 选择 `AutoPomodoro` scheme
3. 直接 `Run`

### 命令行构建

```bash
xcodebuild -project AutoPomodoro.xcodeproj \
  -scheme AutoPomodoro \
  -configuration Debug \
  build
```

## 权限与沙盒说明

这个项目启用了 App Sandbox，并允许用户通过系统保存面板导出 CSV。

如果你复制这个 target 或自己重建工程，请确认以下能力配置正确：

- `App Sandbox` 已开启
- `User Selected File` 为 `Read/Write`

否则 `NSSavePanel` 会因为权限不完整而无法显示保存面板。

## 隐私说明

- 所有专注历史默认只保存在本地。
- 应用不依赖云端服务。
- 导出 CSV 仅在用户主动操作时发生。
- 应用只根据系统闲置时间判断状态，不做任务内容分析。

## 适合谁

这个项目适合：

- 希望尽量少点击按钮的人
- 不想维护复杂任务系统的人
- 想要“自动感知专注”而不是“手动打卡”的人
- 想观察自己工作节奏和休息频率的人

## 当前定位

AutoPomodoro 不是一个完整 GTD 工具，也不是一个待办清单系统。它更像一个“自动感知工作状态的休息节奏器”。

如果你想把它扩展成完整产品，下一步比较自然的方向包括：

- 多语言支持
- 更丰富的统计维度
- 每周/每月趋势报告
- 数据导入导出增强
- 更细粒度的提醒策略
