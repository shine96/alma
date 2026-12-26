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
| P-4 | 三形态适配 | 手机竖屏 360vp、平板横屏（分栏）、2in1 可调窗口 + 键鼠，无裁切/重叠；关键页面无写死宽度 |
| P-5 | 权限降级 | 相机、麦克风、通知运行时申请；拒绝相机时仍能手动粘贴配对链接完成配对 |
| P-6 | 语言 | English / 简体中文跟随系统切换，可在设置手动覆盖；所有可见文案有中文翻译，缺译回退英文 |
| P-7 | 异常兜底 | 断网 / 后端不可达 / 配对失效 / WS 断开：有文案提示 + 自动重试；不白屏、不闪退 |
| P-8 | 质量门禁 | `ThreadLedger` 等价单测（快照合并、tombstone、RowKeys 发送身份、LiveOrder、FetchRace）+ `PairingLink` 解析 + `RouteChoice` 选路，测试可跑且全绿 |
| P-9 | 真机/模拟器 | DevEco Emulator（API 20）或真机完成一次：配对 → 线程列表 → 打开会话 → 发消息 → 收流式回复 → 断线重连 |

### 2.2 功能级（按域，Given-When-Then 摘录）

**A 配对与连接**
- A1：Given 配对列表为空；When 打开扫码对准桌面端二维码；Then ≤3s 完成配对并进入会话列表
- A2：When 粘贴 `alma://connect?u=...&k=...&e2e=1`；Then 解析成功走加密隧道；明文链接走直连
- A6：When Mac 侧断开；Then 顶部出现「重连中」，恢复后自动消失且会话内容不丢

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
- G1：When 打开设置；Then 显示当前电脑与版本号，可断开重连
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
| 新增角色 | @ops-engineer（安装/签名/镜像/环境）、@test-engineer（按本清单执行验证并出报告） | 2026-12-26 10:19 | @ops-engineer 已进群；@test-engineer 待 Owner 批准提案 `bprop_ae3953525e` |

### 验收结果（测试工程师交付）
| 项 | 结果 | 备注 |
|---|---|---|
| QA-M1-SMOKE-001 静态半段（被测 `d1d4611d6`） | ✅ P-1 通过（构建成功，unsigned HAP 1,022,062B，bundleName=`com.jiyu.alma`）；✅ P-8 通过；P-2 / P-3 静态合规；缺陷单 0 | 2026-12-26 10:28 @bot-0a4827 报 |
| QA-M1-SMOKE-001 运行半段 | ⛔ blocked（部分解除） | ② 可装 App 的设备已具备：2in1 模拟器 AlmaPC 可装 unsigned HAP（已装、EntryAbility 启动成功，@ops-engineer 2026-12-26 10:29 报）。仍待：① 平板真机用 `com.jiyu.alma` 签名 HAP；③ 测试用本机服务地址 + token + 配对链接（R-4） |

### 设备台账（用于 P-3 / P-4 / P-9）
| 形态 | 设备 | 系统 / API | 状态 |
|---|---|---|---|
| 手机 | DevEco 模拟器 Customize_01 | HarmonyOS 6.1.0 / API 23 | ✅ 已部署 |
| 平板 | HUAWEI MatePad Mini 悦读版 MLR-AL00（真机，arm64-v8a） | HarmonyOS 7.0.0.130 / API 26 | ✅ 已连（hdc 可见）；装包需签名 HAP |
| 2in1 | DevEco 模拟器 AlmaPC（HarmonyOS 6.0.0(20) 镜像） | HarmonyOS 6.0.0 / API 20 | ✅ 已启动（hdc 127.0.0.1:5555）；unsigned HAP 已装并启动成功（模拟器不校验签名） |

### 残留风险（不隐瞒，验收时如实标注）
- **R-1 最低版本实跑范围有限**（2026-12-26 10:29 更新）：2in1 模拟器 AlmaPC 为 **API 20**，可覆盖 2in1 形态的最低版本实测；但 **phone（API 23）/ tablet（API 26）两台设备仍高于 API 20**，这两个形态在最低版本上的兼容仍未实测。M3 验收报告须按形态分别写：2in1 = API 20 实跑，phone/tablet = 配置合规、高于最低版本实跑。
- **R-2 2in1 无设备 → 已关闭**：方案 A 落地，2in1 由模拟器 AlmaPC（API 20）覆盖；三形态设备齐（phone 模拟器 / tablet 真机 / 2in1 模拟器）。仍待装包验证，见 R-3。
- **R-3 签名依赖账号（范围已缩小）**：2in1 模拟器不校验签名，已装 unsigned HAP 并启动成功，**模拟器装包验证不受阻**；受阻的只剩平板真机（必须签名 HAP）。当前卡点（@ops-engineer 2026-12-26 10:29）：`build-profile.json5` 的 `signingConfigs` 为空，需 Owner 在 DevEco 界面点一次自动签名。注意：模拟器上的验收结论须注明「unsigned 包 / 2in1 模拟器」，不等于平板真机通过。
- **R-4 测试用服务地址/配对链接未交付**：M1 运行半段（P-7、P-9、C1–C3）还需要测试用本机 Alma 服务地址 + token + 配对链接（格式见 §A2：`u=&k=&e2e=1`），属运行时数据，不在仓库里；由 @ops-engineer 随签名包一并交付给 @bot-0a4827。

### 平板断点逐项判定（P-4 平板部分，M2a 每个 P0 页面交付即走查）
- **B1/B5 线程列表**：宽度 ≥ 600vp 时显示「列表 + 聊天」双栏；横竖屏切换后选中会话与滚动位置不丢。
- **C1/C2/C3 消息流与发送**：流式输出时自动滚动正常；软键盘弹出后输入框不遮挡、不消失；发送失败后的重发/撤销操作切换断点后仍在。
- **A1/A2/A3/A6 与 G1**：配对、连接页在中栏宽度下不出现单行超宽或被挤压成竖条；断网/重连中提示可见且不白屏。
