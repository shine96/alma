# HarmonyOS 端：安卓功能清单 + 验收标准（v1）

- 基线：`D:\code\alma` @ `f5f83328a`（2026-12-26），`android-native/` 主代码 386 个 `.kt`，单测 284 个测试类
- HarmonyOS 目标：ArkTS/ArkUI，`compatibleSdkVersion` 6.0.0(20)，`deviceTypes: phone / tablet / 2in1`
- 口径：**用户可感知功能 1:1**（同一后端 HTTP + WebSocket 协议、同一交互语义），不要求 1:1 搬 Kotlin 代码

## 一、安卓端功能清单（按域分级）

优先级：**P0** = 不做就不是 Alma；**P1** = 日常主路径，第一版必须有；**P2** = 二版补齐；**P3** = 可选/彩蛋

### A. 配对与连接（`pairing/` `relay/` `networking/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| A1 | 扫码配对（相机权限、二维码解析 `alma://connect`） | `QRScannerView` `PairingLink` | P0 |
| A2 | 手动粘贴配对链接；明文 `u=` 与加密 `u=&k=&e2e=1` 两种格式 | `PairingLink` `PairingView` | P0 |
| A3 | 端到端加密中继隧道（RelayCrypto / RelayTunnel） | `relay/*` | P0 |
| A4 | 局域网直连 + 中继 + tailnet 多路线，按 RTT 选路（1.3× 迟滞防抖） | `RouteChoice` `RoutePreference` `LanDirect` `HedgedDial` | P1 |
| A5 | 多台电脑：配对列表、切换、每 30s 在线探测、每台独立状态 | `AppPresence` `AppModel.pairings` | P1 |
| A6 | 连接状态提示：重连中 / 本地路线 / 离线，不白屏 | `ReconnectingNote` `LocalRouteNote` | P0 |
| A7 | 深链唤起：`alma://connect` 冷启动与热启动 | `AndroidManifest` intent-filter | P1 |

### B. 线程列表（`threads/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| B1 | 线程列表：按时间分组、排序、折叠 | `ThreadsView` `ThreadGrouping` `ChatSort` `ThreadGroupRows` | P0 |
| B2 | 文件夹 / 项目：新建项目、项目排序、更多文件夹 | `NewProjectSheet` `ProjectOrderView` `MoreFolders` | P1 |
| B3 | 归档、最近删除（恢复 / 彻底删除） | `ArchivedThreadsView` `RecentlyDeleted` | P1 |
| B4 | 重命名、删除、多选批量操作 | `RenameThread` `ThreadPickBar` | P1 |
| B5 | 新建会话、搜索/过滤、会话调色板 | `ChatPalette` `ListShape` | P0 |
| B6 | 平板/宽屏分栏侧栏（列表 + 会话双栏） | `SplitSidebar` | P1 |
| B7 | 新回复未读提示、后台会话列表 | `NewReplies` `BackgroundSessionsView` | P1 |
| B8 | 上次页面恢复（重启回到上次线程） | `NavRestore` | P1 |
| B9 | 我的 Bot 侧栏 | `BotsSidebar` | P2 |

### C. 聊天会话（`chat/` `markdown/` `design/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| C1 | 实时流式输出（WS 增量合并、发送速度节流、打字节奏） | `ThreadSocket` `DeltaAccumulator` `StreamSpeed` `PacedText` | P0 |
| C2 | 消息台账规则（快照合并、tombstone、live write 标记、发送身份 key、补洞重同步）——**CLAUDE.md 的 P0 规则，必须等价实现并带单测** | `ThreadLedger` `RowKeys` `GapResync` `CompactionHeal` | P0 |
| C3 | 发送 / 排队 / 失败重发 / 撤销 / 回复 | `SendOutbox` `StopSendGuard` `SendSettle` `SwipeReply` | P0 |
| C4 | 生成中停止、重试、编辑重发（路径替换） | `RetryStatus` `MissedTurn` | P1 |
| C5 | Markdown：代码块高亮+复制+折行、表格（横屏全屏）、Mermaid、链接菜单、长文折叠、流式渲染 | `markdown/*` | P1 |
| C6 | 工具调用折叠组、回合折叠、状态胶囊、活动时间线 | `ToolGroupSummaries` `TurnFold` `TurnRail` `TurnStatusCapsules` `ActivitySegment` | P1 |
| C7 | 审批卡片、提问卡片、子任务/子代理视图、技能抽取卡片 | `ApprovalCard` `QuestionCard` `SubagentViews` `SkillExtractionCard` | P1 |
| C8 | 上下文用量环、压缩提示 | `ContextUsage` `CompactionInline` | P1 |
| C9 | 附件：相册/文件选择、剪贴板图片粘贴、图片查看器、图片标注/涂鸦 | `ChatFileParts` `ClipboardImagePaste` `ImageViewer` `ImageAnnotateView` `FileViewer` | P1 |
| C10 | 输入区：草稿持久化、发送历史、快捷短语、Prompt 优化、定时发送、@引用 | `ComposerDrafts` `ComposerHistory` `QuickPhrases` `PromptOptimizer` `ScheduledSend` `ComposerReferences` | P1 |
| C11 | 模型 / Agent 选择器、会话速度 | `ModelPickerView` `ComposerPickers` `ComposerSpeed` | P1 |
| C12 | 语音：按住说话、录音转写、TTS 朗读、语音消息播放 | `HoldToTalk` `VoiceRecorder` `LocalASR`/`DoubaoASR` `VoicePlayback` `VoiceOut` | P1 |
| C13 | 实时翻译（模型可选） | `LiveTranslate` | P2 |
| C14 | 图片/视频查看与视频导出 | `ImageViewer` `VideoExport` | P2 |
| C15 | 分享到 Alma（图片/视频/文本/文件） | `ShareTarget` | P1 |
| C16 | 会话内查找（找消息 / Agent 搜索） | `AgentSearch` `AgentFind` | P2 |
| C17 | 节日彩蛋（圣诞等） | `Christmas*` | P3，不移植 |

### D. Agent 视图（`agents/` `lead/` `legion/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| D1 | Agent 首页/机队列表 | `AgentsHomeView` `AgentFleet` `AgentListsView` | P1 |
| D2 | Agent 单页：对话流、dock、文件、PR、目标、rewind、recap、待处理 | `AgentScreen` `AgentDockSheet` `AgentFilesSheet` `AgentPR` `AgentGoal` `AgentRewind` `AgentRecap` `AgentPendingTab` | P1 |
| D3 | 终端视图（ansi 光标、reflow、字号、配色） | `TerminalView` `TerminalTextSize` | P2 |
| D4 | herdr 编码代理：启动、选择器、迁移、休眠设置 | `AgentLaunch` `AgentLaunchPicker` `AgentMigration` `HerdrSleepSetting` | P2 |
| D5 | Swarm 图 / 时间线 / 子代理 sheet / 变更 diff | `AgentSwarmView` `AgentTimeline` `AgentSubagentSheet` `AgentTurnChanges` | P2 |
| D6 | Lead 多线程调度视图 | `lead/LeadDetail` `LeadViews` | P2 |
| D7 | Legion 名册/小队 | `legion/LegionViews` | P2 |
| D8 | Boards 看板 | `BoardsView` `BoardModels` | P2 |
| D9 | 模拟器视图、worktree、游戏（WebGame/AgentGames） | `SimulatorView` `WorktreeSheet` `WebGame` | P3 |

### E. 个人助理（`personal/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| E1 | 首页 / Today 概览 | `PersonalHomeView` `TodayView` `PersonalToday` | P2 |
| E2 | 例程（routines）卡片与列表 | `RoutinesView` `PersonalRoutineCard` | P2 |
| E3 | 记忆浏览 | `MemoryView` | P2 |
| E4 | 活动时间线 / 运行记录 | `PersonalActivityView` `PersonalRunsView` | P2 |
| E5 | 个人 Bot：列表、新建会话、头像、形象 | `BotsViews` `BotNewChat` `MascotView` | P2 |
| E6 | Bot IM 对话 | `BotIMChat` | P2 |

### F. 远端屏幕 / 工件（`artifacts/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| F1 | 远程屏幕实时画面（RTC / WS 双通道） | `ScreenLiveView` `ScreenLiveModel` `RtcLink` | P2 |
| F2 | 远端键鼠：触控板、鼠标、键盘、快捷键、游戏手柄、滚动条 | `ScreenMouse` `ScreenKeys` `ScreenLaptopKeyboard` `ScreenGamePad` `ScreenScrollStrip` | P2 |
| F3 | 画面质量 / 帧率 / 全屏 / 适配 / 画中画 | `ScreenQuality` `ScreenFullView` `ScreenPhoneFit` `ScreenPIP` | P2 |
| F4 | 隐私屏、解锁、冻结检测、窗口选择器 | `ScreenPrivacy` `ScreenUnlock` `ScreenFreezeWatch` `ScreenWindowPicker` | P2 |
| F5 | 远程浏览器实时视图 + 历史 | `BrowserLiveView` `BrowserHistory` `BrowserPIP` | P2 |
| F6 | 文件预览、行级 diff、Git 变更 | `FilePreviewView` `LineDiff` `DiffBlocks` `FileChangesView` `GitAPI` | P2 |
| F7 | HTML 预览、代码框、工作区 sheet | `HtmlPreview` `CodeBox` `WorkspaceSheet` `WorkspaceTabStrip` | P2 |

### G. 设置（`settings/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| G1 | 连接：当前电脑、配对列表、连接日志、刷新/忘掉 | `SettingsView` `ConnectionLogView` | P0 |
| G2 | 通知偏好与免打扰 | `NotifyPrefs` | P1 |
| G3 | 外观：主题（浅/深/跟随）、文字大小、动效、背景、App 图标 | `Theme` `TextSize` `BackgroundModel` `AppIconSettings` | P1 |
| G4 | 语言：English / 简体中文（跟随系统），**无日文** | `L10n` `locales_config` | P1 |
| G5 | 功能开关 Features to Show（11 个 id：bots/boards/legion/goals/scheduledSend/promptOptimize/git/terminal/browser/outputs/simulator） | `Features.kt` | P1 |
| G6 | 语音输入/输出设置 | `VoiceInputSettings` | P1 |
| G7 | 编码代理设置 | `CodingAgentsSettings` | P2 |
| G8 | 关于/版本、App 更新、桌面端更新提示 | `AppUpdate` `DesktopUpdate` | P1 |
| G9 | 实时翻译模型设置 | `ProvidersSettings` `LiveTranslateSection` | P2 |

### H. 系统集成（`app/` `support/`）

| ID | 功能 | 安卓依据 | 级别 |
|---|---|---|---|
| H1 | 应用图标（多套） | `AppIconManager` | P3 |
| H2 | 长按快捷方式 | `Shortcuts` | P1 |
| H3 | 桌面小部件（快捷对话） | `AlmaQuickChatWidgetProvider` | P2 |
| H4 | 前台服务保活 + 通知内快捷回复 | `AlmaMessagingService` `ReplyKeepAlive` | P1 |
| H5 | 推送（安卓走 FCM） | `PushNotifications` | P2（鸿蒙见 §3） |
| H6 | 实时活动通知 | `LiveUpdate` | P3 |
| H7 | 系统返回手势、方向、触感、高刷 | `HardwareKeys` `OrientationLock` `Haptics` `HighRefresh` | P1 |
| H8 | 崩溃安全模式（连续两次启动失败进安全页） | `LaunchGuard` `CrashLog` | P1 |
| H9 | 手机 / 平板 / 2in1 断点与分栏 | `SplitSidebar` `SettingsGrid` | P1 |

---

## 二、验收标准

### 2.1 平台级（硬门禁，逐条可测）

| 编号 | 验收项 | 通过判据 |
|---|---|---|
| P-1 | 工程可构建 | 在 `harmony-native/` 执行 `hvigorw assembleHap` 成功产出 HAP，无 ArkTS 编译错误；不依赖私有源 |
| P-2 | SDK 底线 | `build-profile.json5` 的 `compatibleSdkVersion` = `6.0.0(20)`；`module.json5` 的 `deviceTypes` ⊇ `phone`, `tablet`, `2in1`；无低于 API 20 不存在的 API |
| P-3 | 无 GMS 依赖 | 构建与运行不引入 Google 服务；推送、语音、通知均使用系统能力或后端转发 |
| P-4 | 形态适配（**范围已收窄，2026-12-26 14:53 Owner**） | **本轮判定 = 平板**：≥600vp 双栏、横竖屏切换后选中会话与滚动位置不丢、无裁切/重叠（关键页面无写死宽度）。**手机 360vp 单栏 = 本轮不判**；**2in1 可调窗口 + 键鼠 = 本轮不判**（代码路径保留） |
| P-5 | 权限降级（**本轮记「本轮不判」**） | 原判据：相机、麦克风、通知运行时申请；拒绝相机时仍能手动粘贴配对链接完成配对。**本轮不测手机形态、也不安排相机拒绝走查 → 记「本轮不判」**（不写通过、也不写失败） |
| P-6 | 语言 | English / 简体中文跟随系统切换，可在设置手动覆盖；所有可见文案有中文翻译，缺译回退英文 |
| P-7 | 异常兜底 | 断网 / 后端不可达 / 配对失效 / WS 断开：有文案提示 + 自动重试；不白屏、不闪退 |
| P-8 | 质量门禁 | `ThreadLedger` 等价单测（快照合并、tombstone、RowKeys 发送身份、LiveOrder、FetchRace）+ `PairingLink` 解析 + `RouteChoice` 选路，测试可跑且全绿 |
| P-9 | 真机（Owner 2026-12-26 11:25：不使用模拟器测试） | **真机**完成一次：配对 → 线程列表 → 打开会话 → 发消息 → 收流式回复 → 断线重连。模拟器上跑出的结果不计入验收 |

### 2.2 功能级（按域，Given-When-Then 摘录）

**A 配对与连接**
- A1：Given 配对列表为空；When 打开扫码对准桌面端二维码；Then ≤3s 完成配对并进入会话列表
- A2：When 粘贴 `alma://connect?u=...&k=...&e2e=1`；Then 解析成功走加密隧道；明文链接走直连
- A3：Given 桌面端给出 e2e 配对链接 `alma://connect?u=<relay>&k=<code>&e2e=1`；When 平板扫码/粘贴并 Connect；Then ≤3s 进入在线，发一条消息有回复，断线后提示可见并可自动重连不白屏（细则见 §六 A3）
- A6：When Mac 侧断开或地址非法/不可达；Then 顶部或连接页出现可见提示（不是永久 Connecting…），恢复后自动消失且会话内容不丢，可回到手动输入重试（细则见 §六 A6）

**B 线程列表**
- B1：When 打开首页；Then 线程按分组倒序排列、可折叠，1000 条线程滚动不掉帧
- B3：When 归档某线程；Then 会话列表移除、归档页可见、可恢复

**C 聊天**
- C1：When 发送一条消息；Then 乐观气泡立即出现，流式返回逐段追加，最终不重复（postmortem 364「不双浮」）
- C2：When 流式过程中切走再切回；Then 消息不丢、不重复、顺序正确
- C3：When 断网发送；Then 气泡显示失败态可重发，重发只产生一条
- C5：When 收到含代码块 + 表格 + Mermaid 的回复；Then 代码可复制/折行，表格可全屏，Mermaid 可渲染
- C7：When 后端下发审批卡片；Then 可同意/拒绝并回传后端
- C9：When 剪贴板复制图片后长按输入框；Then 可粘贴、标注并发送
- C12：When 按住说话并松开；Then 语音转文字填入输入框（或按配置直接发送），中文不乱码

**D / E / F / G / H**
- D2：When 打开 Agent 页；Then 可查看对话、文件、待处理项，返回不丢状态
- F1：When 在会话中打开远程屏幕；Then 实时画面可见，可点击/拖动/输入文字，断线自动重连
- G1：When 打开设置；Then 显示当前电脑与版本号，可断开重连；连接页的服务器地址/端口可读可改、保存后立即生效、冷启动读回上次地址（细则见 §六 G1）
- G5：When 在 Features to Show 关掉某项；Then 对应入口消失

### 2.3 不移植 / 等价替代（PR 里需登记）

| 安卓做法 | HarmonyOS 替代 | 说明 |
|---|---|---|
| Jetpack Compose | ArkUI 声明式 | 用 Navigation + 状态管理重写，不搬代码 |
| OkHttp / OkHttp WS | `@ohos.net.http` / `@ohos.net.webSocket` | 需支持 TLS 与长连接保活 |
| FCM 推送 | HarmonyOS Push Kit（需 AGC 签名）或前台保活 + 本地通知 | 依赖签名决策，见 §4 |
| APK 增量自更新 | AppGallery 更新 或 HAP 安装 | 二期 |
| sherpa-onnx / 豆包 ASR | Core Speech Kit 本地识别（或云端 ASR） | 需实测中英文覆盖 |
| Android 桌面小部件 | 服务卡片（Form Kit） | 二期 |
| 状态栏 insets | `expandSafeArea` + 沉浸式 | 2in1 上单独验证 |

---

## 三、切分建议（配合项目经理排期）

- **Slice 1 / M0 打通**：工程骨架 + 配对（A1/A2/A6）+ 线程列表（B1/B5）+ 聊天主链路（C1/C2/C3）+ 最小设置（G1/G4）
- **Slice 2 / M1 可用**：附件、Markdown 全量、审批/提问卡、重试、多电脑、分栏、通知保活
- **Slice 3 / M2 完整**：Agent 页、语音、远端屏幕/浏览器、个人助理、小部件、推送
- **Slice 4 / M3 收口**：P3 项（彩蛋、模拟器、游戏）按需

## 四、需 Owner 拍板（4 件事）

1. **bundleName**：✅ 已定（Owner，2026-12-26 10:20）—— **`com.jiyu.alma`**（取代暂定值 `now.alma.harmony`；不要复用上行仓库的 `me.yetone.alma`）。签名前改 `harmony-native/AppScope/app.json5`。
2. **签名 / 上架**：是否要 AppGallery 分发签名？决定 Push Kit 能否用、真机安装方式。
   - 现状：真机安装必须用签名 HAP；v1 暂定不依赖 Push Kit，先用本地通知。
3. **1:1 的边界**：远端屏幕 / 浏览器 / 个人助理这些 P2，是 v1 必须可用，还是允许 v1 先交付 P0/P1？
   - 暂定：P2（design / artifacts 等长尾）归入 backlog，不阻塞 v1 验收。
4. **语音方案**：允许用鸿蒙 Core Speech Kit 替代 sherpa-onnx 吗（中英文需实测）。
   - 暂定：允许，使用 Core Speech Kit。

## 五、验收记录（Owner 决定与实测数据）

### 已定事项
| 项 | 结论 | 时间 | 状态 |
|---|---|---|---|
| bundleName | `com.jiyu.alma`（Owner 拍板，取代暂定 `now.alma.harmony`，不复用 `me.yetone.alma`） | 2026-12-26 10:20 | ✅ 已落地：`AppScope/app.json5` 已改；`hvigorw assembleHap` BUILD SUCCESSFUL；解包 `module.json` 的 `bundleName` = `com.jiyu.alma`；全仓搜 `me.yetone.alma`/`now.alma.harmony` 无残留（`/build/` 除外）；提交 `c6f4a8473` 已推 `origin/feat/harmony-native` |
| 仓库地址 | `https://github.com/shine96/alma` | 2026-12-26 10:13 | ✅ origin 已改，`feat/harmony-native` 可推 |
| 2in1 方案 | 方案 A：补装 DevEco 2in1 模拟器镜像；装不上再要真机 | 2026-12-26 10:18 | ✅ 镜像 HarmonyOS 6.0.0(20) 已下载，实例 AlmaPC 已创建并启动（hdc 127.0.0.1:5555，实测 devicetype=2in1 / apiversion=20），@ops-engineer 2026-12-26 10:29 报 |
| 签名 | 真机只能装签名 HAP；需 Owner 在 DevEco 登录华为开发者账号做一次自动签名 | 2026-12-26 10:18 | ⏳ `signingConfigs` 为空，等 Owner 在 DevEco 界面点一次自动签名。**模拟器（2in1）不需签名**，unsigned HAP 已装并启动成功（@ops-engineer 2026-12-26 10:29 报） |
| 新增角色 | @ops-engineer（安装/签名/镜像/环境）、@test-engineer（按本清单执行验证并出报告） | 2026-12-26 10:19 | 两角色均已进群（@test-engineer = @bot-0a4827，已核对清单 run `84293d8119`） |
| 测试设备范围 | **不使用模拟器测试**：验收只在真机上进行，模拟器（phone Customize_01、2in1 AlmaPC）的结果仅作开发期自查参考，不计入验收结论 | 2026-12-26 11:25（Owner） | ⚠️ 真机 = 平板 MLR-AL00；手机真机待 Owner 接入；2in1 见下条 |
| 设备范围补充 | **手机端由 Owner 上真机；电脑端（2in1）后续再说** | 2026-12-26 11:26（Owner） | ⏳ 手机真机接入后按 P-4 手机断点 + P-9 走查（同样需要签名 HAP）；2in1 记为「暂缓验证」，**不阻塞 v1 验收**；验收第 1 条覆盖范围变为「平板 + 手机真机通过，2in1 暂缓」 |
| **形态范围定稿（覆盖上两条）** | **2in1 / 电脑端先不做；手机先不测** | 2026-12-26 14:53（Owner） | ✅ 本轮验收 = **平板单形态**。手机（P-4 360vp、P-5 相机降级）、2in1（P-4 2in1 + 键鼠）一律记 **「本轮不判」**，不占走查时间、不算失败也不写通过；M3 门禁第 1 条改写为「平板形态可安装运行 + 手机/2in1 代码路径保留（本轮不判）」；2in1 任务 `gtask_e370e63689`、手机任务 `gtask_66add2313b` 均已关闭 |
| QA-BUG-001 处置 | **方案 A**：`originguard.check()` 收窄放行「Origin host == Host host 且 Origin 无端口」，不发 CORS 头。Go `originguard.go` + Node `electron/origin-guard.ts` + `testdata/cases.json` 三处同步补测；不采用方案 B（换客户端 WS）。 | 2026-12-26 10:48（总管定稿） | ⏳ 工程师补丁已写在工作区（Node 端 `same && from.port === ''`），**未提交、运行中 23001 仍是旧代码**；正式修复 = `gtask_34e0ce6734` |
| QA-BUG-001 临时放行 | 仅测试环境：测试服务带 `ALMA_ALLOWED_ORIGINS=http://127.0.0.1` 启动；Go `EnvAllowed` / Node `ALLOWED_ORIGINS_ENV` 两端均生效，`listed()` 把 `http://127.0.0.1` 解析为 `port=""`，正好对上鸿蒙强制 Origin。 | 2026-12-26 10:49–11:03 | ⏳ 等 @ops-engineer 带变量重启服务；**临时放行期间产出的结论一律标注「使用临时放行，不算正式通过」** |

### 验收结果（测试工程师交付）
| 项 | 结果 | 备注 |
|---|---|---|
| QA-M1-SMOKE-001 静态半段（被测 `d1d4611d6`） | ✅ P-1 通过（构建成功，unsigned HAP 1,022,062B，bundleName=`com.jiyu.alma`）；✅ P-8 通过；P-2 / P-3 静态合规；缺陷单 0 | 2026-12-26 10:28 @bot-0a4827 报 |
| QA-M1-SMOKE-001 运行半段 | ⛔ blocked（部分解除） | ② 可装 App 的设备已具备：2in1 模拟器 AlmaPC 可装 unsigned HAP（已装、EntryAbility 启动成功，@ops-engineer 2026-12-26 10:29 报）。仍待：① 平板真机用 `com.jiyu.alma` 签名 HAP；③ 测试用本机服务地址 + token + 配对链接（R-4）。**2026-12-26 11:03 追加**：运行半段卡在 Blocker **QA-BUG-001**（鸿蒙 WS 强制 `Origin: http://127.0.0.1` 无端口 → originguard 403），`/ws/threads` 升级失败，App 停在 Connecting |

### 设备台账（用于 P-3 / P-4 / P-9）
| 形态 | 设备 | 系统 / API | 状态 |
|---|---|---|---|
| 手机 | ⏳ 待接入：Owner 提供的鸿蒙手机真机（型号待报） | 待确认（需 ≥ API 20） | ⏳ Owner 2026-12-26 11:26 确认可上真机；接入后登记型号 / API 版本 / 序列号，装包需签名 HAP；~~DevEco 模拟器 Customize_01~~ 不作验收设备 |
| 平板 | HUAWEI MatePad Mini 悦读版 MLR-AL00（真机，arm64-v8a） | HarmonyOS 7.0.0.130 / API 26 | ✅ 已连（hdc 可见）；装包需签名 HAP |
| 2in1 | — | — | ⏸ Owner 2026-12-26 11:26「电脑端后续再说」→ **暂缓验证，不阻塞 v1 验收**；报告写「2in1 未验证（延后）」；~~DevEco 模拟器 AlmaPC~~ 不作验收设备 |

### 残留风险（不隐瞒，验收时如实标注）
- **R-1 最低版本实跑范围有限**（2026-12-26 11:25 更新）：Owner 决定不使用模拟器后，2in1 模拟器（API 20）的实跑结果不再计入验收，**目前所有可用于验收的真机都高于 API 20**（平板 MLR-AL00 为 API 26）。P-2「最低 6.0」当前只能算配置合规；M3 报告须按形态分别写，不得写成「最低版本已通过」。
- **R-2 2in1 无真机（已降级为暂缓项）**（2026-12-26 11:26 更新）：此前由 2in1 模拟器 AlmaPC 覆盖；Owner 11:25 决定不用模拟器后 2in1 无验收设备，11:26 又明确「电脑端后续再说」→ **2in1 形态验收延后，不阻塞 v1 验收**；报告写「2in1：暂缓验证（Owner 决定后续再做）」，不得计入三形态通过。**2026-12-26 14:53 Owner 定稿：2in1 先不做 → 不再记为「暂缓项」，改记「本轮不判（后续 backlog）」，`gtask_e370e63689` 已关闭。**
- **R-6 手机真机待接入（2026-12-26 11:26 更新）**：Owner 明确手机端由其提供真机 → 风险从「无设备」变为「等接入」：接入后登记型号 / API 版本（必须 ≥ API 20，否则 P-2 需重开讨论）、序列号与签名，再走 P-4 手机断点 + P-9 端到端。**在此之前验收第 1 条只能判为「平板真机通过，手机待真机、2in1 暂缓」**，不得写成三形态通过。**2026-12-26 14:53 Owner 定稿：手机先不测 → 该项风险关闭，手机相关判定项记「本轮不判」，`gtask_66add2313b` 已关闭。**
- **R-3 签名依赖账号（范围已缩小）**：2in1 模拟器不校验签名，已装 unsigned HAP 并启动成功，**模拟器装包验证不受阻**；受阻的只剩平板真机（必须签名 HAP）。当前卡点（@ops-engineer 2026-12-26 10:29）：`build-profile.json5` 的 `signingConfigs` 为空，需 Owner 在 DevEco 界面点一次自动签名。**2026-12-26 11:05 Owner：需要签名我可以帮你自动签名** → 签名材料就绪后由 @ops-engineer 出 `com.jiyu.alma` 签名 HAP，解锁平板真机走查（P-4 平板断点 + P-9 端到端）；注意：签名只解决「能装」，不解决 QA-BUG-001。注意：模拟器上的验收结论须注明「unsigned 包 / 2in1 模拟器」，不等于平板真机通过。
- **R-4 测试用服务地址/配对链接未交付**：M1 运行半段（P-7、P-9、C1–C3）还需要测试用本机 Alma 服务地址 + token + 配对链接（格式见 §A2：`u=&k=&e2e=1`），属运行时数据，不在仓库里；由 @ops-engineer 随签名包一并交付给 @bot-0a4827。
- **R-5 Ctrl+K 快捷键未接（M2a-1 引入，2026-12-26 10:36）**：B5 会话调色板目前只有侧栏按钮入口；安卓的 Ctrl+K 硬件组合键未实现（@software-engineer：鸿蒙 2in1 键盘事件需接管焦点链）。按 1:1 暂定口径（核心交互可用、不强求安卓特有交互），按钮入口即可判 B5 通过；Ctrl+K 记为 P1 补齐项，归入 M2b，不阻塞 M2a-1 的 review。验收结论须注明「按钮入口」。

### 平板断点逐项判定（P-4 平板部分，M2a 每个 P0 页面交付即走查）
- **B1/B5 线程列表**：宽度 ≥ 600vp 时显示「列表 + 聊天」双栏；横竖屏切换后选中会话与滚动位置不丢。
- **C1/C2/C3 消息流与发送**：流式输出时自动滚动正常；软键盘弹出后输入框不遮挡、不消失；发送失败后的重发/撤销操作切换断点后仍在。
- **A1/A2/A3/A6 与 G1**：配对、连接页在中栏宽度下不出现单行超宽或被挤压成竖条；断网/重连中提示可见且不白屏。

---

## 六、704 判定依据：A3 / A6 / G1（2026-12-26 14:28 产品经理补）

> 用途：工程师按本节实现，测试工程师按本节判定。
> 安卓基准：本仓库 `android-native/` @ `f5f83328a`（`git diff f5f83328a..HEAD -- android-native` 为空，行号稳定）。
> 鸿蒙行号取自 `228e12183`（704 HEAD，2026-12-26 16:17 PM 回写）；703→704 后行号已逐条重算（`git show 228e12183:<path>`）。
> 判定规则：每条按「通过判据」记 **通过 / 失败 / 未覆盖**；环境不具备时记「未覆盖」，**不得记通过**。A3 整体在 relay 端点不具备时记 **blocked（环境待 @ops-engineer 提供）**，不计入通过。
> **形态范围（Owner 2026-12-26 14:53 定稿，覆盖本文件此前全部形态口径）**：本轮**只判平板单形态**（MLR-AL00，674vp 双栏）。**手机形态先不测** → 手机相关判定项（P-4 手机 360vp 单栏、P-5 相机权限被拒降级）一律记 **「本轮不判」**（不是实现缺失、也不算未通过）；**2in1 / 电脑端先不做** → 2in1 判定项记「本轮不判（后续 backlog）」。`<600vp` 单栏断点代码保留，但不作为本轮判定项；P-1~P-3、P-6~P-9 与 §六 各条均按平板判定。

### A3 端到端加密中继隧道（e2e 链接 → RelayTunnel → 收发 → 重连）

**安卓基准（file:line）**

| 环节 | 安卓 | 说明 |
|---|---|---|
| 链接解析 | `pairing/PairingLink.kt:19`、`:39-41` | `PairingLink(target, e2e, code)`；`e2e=1` 且 `k=` 非空才算加密配对 |
| 密钥交换 | `relay/RelayCrypto.kt:6`（头注释 `ECDH P-256, uncompressed 65-byte points on the wire`）、`:88`/`:93`（`ECGenParameterSpec("secp256r1")`）、`:135`（`KeyAgreement "ECDH"`）；`shared/lib/relayE2E/crypto.ts:30`（`CURVE = 'P-256'`）、`:104` | **P-256 ECDH + 未压缩 65 字节点**（2026-12-26 15:59 工程师+QA 源码复核；全仓库无 X25519 变体，此前口径中的「X25519 密钥交换」为误记，已更正） |
| 路由 token | `pairing/PairingLink.kt:70-71` → `relay/RelayCrypto.kt:60` | `sha256(code)` 派生中继路由 |
| 选后端 | `app/AppModel.kt:621` | `e2e` → `RelayBackend(target, code)`，否则 `DirectBackend` |
| 中继后端 | `networking/Backend.kt:321-322` | `RelayBackend.tunnel = RelayTunnel(origin, code)` |
| 隧道 | `relay/RelayTunnel.kt:129`、`:476`（`connect()`）、`:511`（`dialTunnel`）、`:732`（`dialRelay`）、`:920`（`probeReplaced`） | 建隧道、拨号、配对被替换检测 |
| 加密帧 | `relay/RelayCrypto.kt:31`、`:208`（`seal`）、`:223`（`open`）、`:241`（`openInOrder`） | AES-GCM + 重放窗口、帧号严格递增 |
| 断线重拨 | `networking/ThreadSocket.kt:80-84`；`app/AppModel.kt:924` | backoff 内可立即重拨；点提示条即 retry |

**鸿蒙现状（`228e12183`，704）**：`state/AppState.ets:345-349`（`:348` 为文案）对 e2e 链接仍返回「relay tunnel is not available on HarmonyOS yet」→ **704 不含 A3，A3 未实现**（704 走查 A3-1~A3-5 记 blocked；A3 按 705 起小步提交，只有 RelayBackend 接入 AppState 那一版才判）；连接入口 `components/ConnectView.ets:256`（地址框）、`:99`（`connect()`）。

**走查前置（@ops-engineer 提供，缺一即记 blocked）**：一个平板可达的 relay 端点（公网 relay 或本地 `relay-server/` 实例）+ 与 23011 后端对应的桌面端 Remote Access e2e 配对二维码/链接（`u=<relay origin>&k=<code>&e2e=1`）。

| # | 级别 | Given | When | Then（通过判据） |
|---|---|---|---|---|
| A3-1 | Major | 桌面端给出 e2e 配对二维码/链接（含 `k=`、`e2e=1`） | 平板连接页扫码（或粘贴链接）→ Connect | 不再出现「not available」类提示；≤3s 显示 Connecting… 并进入在线；配对被保存，设置里 `Encryption` 显示 End-to-end |
| A3-2 | Major | 已通过中继在线 | 任一会话发送一条消息 | 乐观气泡出现，≤10s 收到流式回复；落库后只出现一条（与 C1 同判据） |
| A3-3 | Major | 已通过中继在线并打开某会话（消息已加载） | 断开中继通路（断网 / 停 relay / 断开等效开关） | 顶部出现可见重连提示（Reconnecting…/Offline），已加载消息仍在（不白屏、不闪退）；恢复后 ≤10s 自动回到在线、提示消失，再发一条消息能收到回复 |
| A3-4 | Minor | 桌面端重新生成连接码（旧 `k` 失效） | 平板用旧链接重连 | 给出可见提示（配对已失效/需重新配对），不无限转圈、不闪退 |
| A3-5 | 观察（不判） | 中继侧日志/抓包 | 按 A3-2 发一条内容唯一的消息 | 中继侧记录中不出现该明文（加密生效）；无抓包条件记「未覆盖」 |

### A6 连接状态提示（连接失败/地址非法有可见提示，可回到手动输入，不白屏）

**安卓基准（file:line）**

| 环节 | 安卓 | 说明 |
|---|---|---|
| 提示条挂载 | `app/RootView.kt:76-77` | `ReconnectingNote` / `LocalRouteNote` 浮在所有页面之上，不替换页面内容 |
| 重连提示条 | `app/RootView.kt:213`（函数）、`:219-222`（触发条件：`Offline`/`Connecting`/agents 断开）、`:268-291`（文案：`Connecting…` / `Connection lost · Reconnecting`，≥10s 显示 `Reconnecting · Ns · Tap to retry`） | 整条可点 → `retryConnection()`；底部内容保留 |
| 本地路线提示 | `app/RootView.kt:316`（`LocalRouteNote`） | 中继切到局域网时短暂提示，4s 自动消失 |
| 连接状态机 | `app/AppModel.kt:66-69`、`:118` | `Unpaired / Connecting / Online / Offline` |
| 无效配对链接 | `pairing/PairingView.kt:34`、`:103` | 文案「That isn't an Alma pairing link.」+ `Couldn't pair` 弹窗 |
| 手动重试 | `app/AppModel.kt:924` | `retryConnection()`：取消悬挂拨号、唤醒所有 socket |

**鸿蒙现状（`228e12183`，704）**：`components/ChatView.ets:855-868`（会话顶部 Offline/Reconnecting 条 + Reconnect `:862`）；`components/SettingsView.ets:107`（Live/Reconnecting/Offline）、`:137`（Reconnect）、`:149`（Disconnect）；`components/Sidebar.ets:498`；`components/ConnectView.ets:99-115`（`connect()`）、`:217-227`（`statusLine()`）、`:320-327`（错误/状态文案）；`state/AppState.ets:334-353`（输入校验与链接解析文案）、`:358` / `:381` / `:387`（地址非法 / 不可达 / 非 Alma 三种错误）、`:43` + `:51-52`（`CONNECT_PROBE_TIMEOUT_MS = 5000` 与 `probeHealthWithTimeout`，A6-4 上限）、`:374-378`（添加时探测带上限）、`:512-513`（连接探测带上限）；`service/ThreadSocket.ets:1-4`（自动重连 1s→8s backoff，实现 `:220-223`）。

| # | 级别 | Given | When | Then（通过判据） |
|---|---|---|---|---|
| A6-1 | Major | 连接页 | 输入 `abc` 或 `http://`（缺端口/非法）后点 Connect | ≤1s 出现可见错误文案（地址格式提示），不出现转圈卡死；输入框仍可编辑，改完可直接再点 Connect |
| A6-2 | Major | 连接页 | 输入不可达地址（如 `http://127.0.0.1:23999`）点 Connect | ≤5s 出现可见错误文案（Could not reach…），停留连接页、不白屏不闪退；输入框可改、Connect 可再点 |
| A6-3 | Major | 已在线并打开会话 | 停掉后端 / 断网 | 顶部出现可见的 Offline / Reconnecting 提示（含 Reconnect 入口），已加载消息仍在；恢复后自动或点 Reconnect ≤10s 回到在线、提示消失 |
| A6-4 | Major（必过） | 输入有效地址但后端无响应 | 点 Connect | 有 Connecting… 指示，不会永久停在 Connecting…：超时上限内给出错误文案并可再点 Connect 重试（超时上限为本轮新写，与 A6-1/A6-2/A6-3 同为必过项，不是可选项） |

### G1 连接设置页（地址/端口可读可改、保存即生效、冷启动读回）

**安卓基准（file:line）**

| 环节 | 安卓 | 说明 |
|---|---|---|
| 当前电脑连接区 | `settings/SettingsView.kt:269-276` | `Connection` 区：`Host`（:270）、`Encryption`（:271，End-to-end / Transport only）、`Paired`（:272）、`Forget This Device`（:275） |
| 电脑名 / 状态点 | `settings/SettingsView.kt:550-555`（`statusDot`：Online 绿 / Connecting 琥珀 / 其他灰） | 状态始终可见 |
| 版本号 | `settings/SettingsView.kt:596-621`（`VersionRow`） | 当前电脑 + 版本 |
| 连接日志 | `settings/SettingsView.kt:531-534`、`settings/ConnectionLogView.kt:56` | Connection log 入口与页面 |
| 连接路线 | `settings/SettingsView.kt:695-712`（`RoutePreferenceRow`） | Automatic / Skip Tailscale / Relay only / Tailscale only |
| 添加设备 | `settings/SettingsView.kt:262-263`（`Add a Device`） | 打开配对页 |

**鸿蒙现状（`228e12183`，704）**：`components/ConnectView.ets:256`（`Computer address` 标题 + `TextInput` + Connect）、`:65-79`（`prefillAddress()`：冷启动从 `activeServer().url` / 已保存首项预填，G1-1 已实现）；`:345-386`（SAVED COMPUTERS 列表：Connect / X 删除，`:378` `AppState.I.removeServer`）；`components/SettingsView.ets:92-160`（Computer 区：名称、url、Live/Reconnecting/Offline `:107`、`Encryption` `:118`、版本、Reconnect `:137` / Disconnect `:149`）；`state/AppState.ets:140-163`（`init` 冷启动读 `servers` / `activeServer` 并自动 `connect`，`:160-161`）、`:197-215`（`savePrefs`）、`:330-331`（`encryptionLabel()`：`connE2e ? 'End-to-end' : 'Transport only'`）、`:429`（`disconnect()`）、`:439-452`（`retryConnection()`）、`:482`（`connect(server)`）。

**已知缺口（供工程师实现参考，不另开卡）**：① ~~`ConnectView.ets:14` 冷启动不回填上次地址~~ → **704 已补 `prefillAddress()`（`ConnectView.ets:65-79`）**，G1-1 由 704 真机判定；② 已保存地址的「改」当前语义 = 在连接页输入新地址另存一条（旧地址保留在列表里可删）——可接受，但需在验收时按此判定。

> 14:32 口径更新（@alma 确认）：原缺口「设置页没有 Encryption 一列」已转进判定集（见 G1-5）；「`SettingsView` 对勾 16→15」属清单 §13.2 的 Minor，**不在 §六 判定集**，改了随 704 一并入库、不改也不算 704 失败项。
> 16:17 回写：704（`228e12183`）已落 `Encryption` 行 `SettingsView.ets:118`、对勾改 15 在 `SettingsView.ets:284`、`prefillAddress()` 在 `ConnectView.ets:65-79`；上述 4 段行号已按 704 树重算。

| # | 级别 | Given | When | Then（通过判据） |
|---|---|---|---|---|
| G1-1 | Major | 已保存过一台电脑（含端口） | 冷启动 App（含后端不可达落到连接页的情况） | 能读到上次地址：设置 Computer 区显示 `url`（含端口）；连接页输入框预填上次地址或已保存列表首项即上次地址，无需重输即可点 Connect |
| G1-2 | Major | 已保存电脑地址 A | 在连接页把地址改为 B（同主机改端口也算）并点 Connect | 立即用 B 连接；成功后已保存列表 / 设置显示 B；再次冷启动读回 B |
| G1-3 | Major | 已保存 A，并另存 B | 在已保存列表点 Connect 切到 B | 不重启即生效：状态 Connecting… → Live；A 仍保留在列表可回切 / 删除 |
| G1-4 | Major | 已在线 | 打开设置 → Computer 区 | 显示当前电脑名、地址（含端口）、版本号、连接状态（Live/Reconnecting/Offline）；Reconnect / Disconnect 可点且生效；Disconnect 后不再自动重连该电脑 |
| G1-5 | Major（14:32 由缺口转入判定集） | 已在线（直连或中继） | 查看设置 Computer 区 | 显示 Encryption：直连 = Transport only，A3 中继 = End-to-end（与安卓 `SettingsView.kt:271` 对齐）；**若 704 未实现此行，按 Minor 记录、不阻塞 704 通过** |
| G1-6 | Minor | 已保存多台电脑 | 删除（X）当前电脑 | 当前电脑被移除且不自动重连，其它电脑保留 |

**本轮不判（记 P1 待办，不进 704 判定集）**：连接日志页（`ConnectionLogView.kt:56`）、连接路线选择（`RoutePreferenceRow`，`SettingsView.kt:695`）。
