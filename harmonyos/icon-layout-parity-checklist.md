# 鸿蒙端 icon / 布局对齐清单（v1.1 · 对照 android-native 源码，不用安卓设备）

判定基准：**android-native 源码（10.43，commit f5f83328a）为唯一真值**。安卓侧一栏填「源码位置 + 值」，不再用安卓截图/AVD。

## 0. 真值来源（已核）

| 维度 | 安卓源码 | 说明 |
|---|---|---|
| 图标符号表 | `design/Sym.kt`、`design/SymIcons.kt` | 205+ 符号名，路径/线宽；同源已移植到 `harmony-icons/`（206 符号 / 221 图层） |
| 颜色 token | `design/Theme.kt` → `Theme.Palette` / `object P`（light/dark 成对） | 见 §1 表 |
| 字阶 | `design/Type.kt`（sp，含 lineHeight 规则、code 16sp/19.33） | §2 |
| 侧栏/双栏 | `design/SplitSidebar.kt`、`threads/SideSwitch.kt`、`threads/BotsSidebar.kt`、`threads/ChatSort.kt`、`threads/ListShape.kt` | B1/B5 + 平板双栏 |
| 聊天页 | `chat/ChatView.kt`、`chat/MessageRow.kt`、`chat/ComposerView.kt`、`chat/ComposerBarLayout.kt` | C1–C3 |
| 连接/配对页 | `pairing/PairingView.kt`、`pairing/PairingLink.kt`、`app/RootView.kt` | A1/A2/A6 |

## 1. 颜色 token（Theme.Palette，light / dark）

| token | light | dark | 用途 |
|---|---|---|---|
| background | #ffffff | #1a1a1e | 会话画布 |
| foreground | #1c1c21 | #ededf1 | 主文字 |
| card | #ffffff | #232327 | 分组页单元 |
| grouped | #f4f4f6 | #1a1a1e | 分组页/侧栏底色 |
| primary | #45474e | #c6c8ce | 强调色（石墨） |
| primaryForeground | #ffffff | #17181b | 强调色上的字 |
| secondary / muted | #f1f1f4 | #2d2d33 | 药丸底 |
| pillHover | #e9e9ee | #36363d | 药丸悬停 |
| mutedForeground | #85858d | #8b8b94 | 次要文字 |
| fg2 | #4b4b53 | #b9b9c1 | 次级正文 |
| ctlFg | #63636b | #a1a1aa | 控件前景 |
| border | #e3e3e8 | #333339 | 细线 |
| line2 | #ececf0 | #2c2c32 | 二级细线 |
| destructive | #d64545 | #f28b82 | 危险/失败 |
| selection | #ececef | #2f3035 | 选中底 |
| chatUser | #f1f1f4 | #2d2d33 | 用户气泡底 |
| chatUserForeground | #1c1c21 | #ededf1 | 用户气泡字 |
| surfaceCard | #f4f4f6 | #232327 | 列表分组卡 |
| surfaceCardPicked | #e9e9ee | #2d2d33 | 选中行 |
| codeBlock | #f9f9fb | #1f1f23 | 代码块底 |
| codeEdge | #ececf0 | #2c2c32 | 代码块边 |

## 2. 字阶（Type.kt）

- 正文字号用 sp（跟随系统字体缩放，等同 Dynamic Type）；lineHeight 由 Type.kt 的 leading(size) 规则给出
- 等宽代码：16sp，lineHeight 19.33sp
- 逐档字号/行高详见 Type.kt:102-119 —— 待按页面补全具体档位

## 3. v1.1 · 逐页逐项对照（对照 android-native 源码；鸿蒙侧行号取 M2a-5 提交）

行号基准：安卓 `f5f83328a`；鸿蒙 = M2a-5 提交（父提交 `998439edb`，含 icon 矢量替换 + 布局对齐）。行格式：`项 | 安卓 file:line + 期望值 | 鸿蒙现状 file:line + 现状值 | 差异`。「差异」列已按 M2a-5 代码核到最新：**已对齐** = 值/结构一致；**近似** = 有可解释的偏差；**未实现** = 鸿蒙侧还缺该块。判定列（四态）仍由 QA 真机走查后填。

### 3.0 全局颜色 token（三页共用，先对这条，再对页面）

| 项 | 安卓 Theme.kt（light / dark） | 鸿蒙 Theme.ets（light / dark） | 源码差异 |
|---|---|---|---|
| 画布底 | :63 `#ffffff / #1a1a1e` | :42 `#FFFFFF` / :75 `#1A1A1E` | 已对齐 |
| 主文字 | :64 `#1c1c21 / #ededf1` | :47 `#1C1C21` / :80 `#EDEDF1` | 已对齐 |
| 强调色（primary） | :70 `#45474e / #c6c8ce`（graphite 石墨） | :50 `#45474E` / :83 `#C6C8CE` | 已对齐（石墨；靛蓝 #4F46E5 / #8B90FF 已移除） |
| 卡面 card | :66 `#ffffff / #232327` | :44 `#FFFFFF` / :77 `#232327` | 已对齐 |
| 细线 border | :78 `#e3e3e8 / #333339` | :46 `#E3E3E8` / :79 `#333339` | 已对齐 |
| 用户气泡底 | :84 `#f1f1f4 / #2d2d33` | :53 `#F1F1F4` / :86 `#2D2D33` | 已对齐 |

其余 token（同两段调色板 Theme.ets:41-105）：surfaceAlt/muted `#F1F1F4/#2D2D33`、textSecondary `#85858D/#8B8B94`、textTertiary = mutedForeground@70%、danger/destructive `#D64545/#F28B82`、selected `#ECECEF/#2F3035`、star `#C9923A/#C99A4C`、surfaceCard `#F4F4F6/#232327`。

### 3.A 连接页（PairingView.kt / QRScannerView.kt ↔ ConnectView.ets）

| # | 项 | 安卓 file:line · 期望值 | 鸿蒙现状 file:line · 现状 | 源码差异 |
|---|---|---|---|---|
| A1 | 页底色 | PairingView.kt:47 `Theme.Surface.background` = #ffffff / #1a1a1e | ConnectView.ets:375 `palette.bg` | 已对齐（随 3.0） |
| A2 | 应用图标 | :51-53 `size(88.dp)` + `RoundedCornerShape(22.dp)` | ConnectView.ets:201-205 `Image($r('app.media.app_icon'))` 88×88 + `borderRadius(22)` | 已对齐 |
| A3 | 主标题 | :56 `sysFont(34, Bold)` | ConnectView.ets:206-208 fontSize 34 Bold | 一致 |
| A4 | 副标题 | :58-61 `IosFont.body` + secondaryLabel | ConnectView.ets:211-213 fontSize 17 textSecondary；文案 "Your computer's agent, in your pocket." | 已对齐 |
| A5 | 图标→标题间距 | :55 28dp | ConnectView.ets:205 `margin({ bottom: 28 })` | 一致 |
| A6 | 主按钮「Scan QR code」 | :66 `radius=14.dp, height=64.dp, fillMaxWidth`；列 padding horizontal 24dp（:63） | ConnectView.ets:253-269 height 64（:263）/ radius 14（:265）/ accent + `ScanQrCode` 图标（:255）；列 padding horizontal 24（:280） | 已对齐 |
| A7 | 次入口「Paste a pairing link」 | :69-72 `IosFont.subheadline.medium` + secondaryLabel，`padding(vertical=6.dp)`；弹窗 IosAlert 带字段（:88-96） | ConnectView.ets:270-277 `Text('Paste a pairing link')` 15 Medium textSecondary padding vertical 6 + `PasteDialog` :129-175（TextInput `alma://connect?…` + Cancel/Connect） | 已对齐 |
| A8 | 按钮组间距 | :63 `spacedBy(12.dp)` | ConnectView.ets:220 `Column({ space: 12 })` | 已对齐 |
| A9 | 底部说明 | :74-77 `IosFont.footnote` + tertiaryLabel，`padding(top=18,bottom=24)` 居中 | ConnectView.ets:357-363 fontSize 13 lineHeight 18 padding top 18 / bottom 24 居中 | 已对齐 |
| A10 | 右上关闭（onDone≠null） | :79-85 30dp 圆 + `padding(16.dp)`，`Sym("xmark", 13.dp)` | 无（ConnectView 只有门禁形态，没有 onDone 模式） | **未实现**（本端无 Add a Device 入口，不阻塞） |
| A11 | 扫码页相机占位 | QRScannerView.kt:62 CameraFill | ConnectView.ets:85-107 走系统 ScanKit，无自绘扫码页 | 不适用（未实现） |

### 3.B 会话列表（ThreadsView.kt / ChatSort.kt / design/Ios.kt ↔ Sidebar.ets / Index.ets）

| # | 项 | 安卓 file:line · 期望值 | 鸿蒙现状 file:line · 现状 | 源码差异 |
|---|---|---|---|---|
| B1 | 双栏断点 | design/Ios.kt:1519 `screenWidthDp >= 600 && smallestScreenWidthDp >= 600` | Index.ets:17 `MQ_MD '(min-width: 600vp)'`、:74 matchMediaSync、:235-240 onAreaChange `w >= 600`（:239） | 近似（鸿蒙只看宽，未看 smallestWidth） |
| B2 | 侧栏宽度 | ThreadsView.kt:2157 `maxWidth<820 → max(260, maxWidth*0.4)`，否则 340dp | Index.ets:117-123 `sidebarWidth()`：`w < 820 ? Math.max(260, w * 0.4) : 340`（:122） | 已对齐 |
| B3 | 卡片行内边距 | :1600 card 行 `padding(horizontal=gutter 16dp)`，row `vertical 12dp`；:1855 sidebar 行 `top/bottom 9dp` | Sidebar.ets:160-165 row `left/right 16`（选中 6）、`top/bottom 9`（:163-164） | 已对齐（sidebar 行 9dp = :1855；card 行未实现见 B8） |
| B4 | gutter | Theme.kt:160 16dp | Sidebar.ets:368 头部 `padding({ left: 16, ... })`；行 gutter 见 B3 | 已对齐 |
| B5 | 双栏选中行 | :1604、:1847 `padding(horizontal=10dp)` + `RoundedCornerShape(12.dp)` + `Sys.fill` | Sidebar.ets:166-168 `margin left/right 10` + `borderRadius(12)` + `selected` 底 | 已对齐 |
| B6 | 排序控件图标 | ChatSort.kt:16-19 `Pinned(star) / Recent(clock) / Manual(line.3.horizontal)`，走 `Sym` 矢量 | Sidebar.ets:346-351 `Icon` `Star` / `Clock`（:347） | 已对齐（Manual 不在本端二态切换内） |
| B7 | 星标行图标 | ThreadsView.kt:1989 `Sym("StarFill")` → caption2 11 → 字形 14.85dp | Sidebar.ets:150 `Icon({ name: 'StarFill', iconSize: 11, ... star })`（14.85vp） | 已对齐 |
| B8 | 卡片圆角 | :1444、:1597 `RoundedCornerShape(26.dp)`（in-card 分组卡） | Sidebar.ets:452-486 分组为「组头 + 平铺行」，无 in-card 卡片容器（未用 `surfaceCard`） | **未实现**（差异，Minor；26dp 已记入 Radius.card 备用） |

### 3.C 聊天页（MessageRow.kt / ComposerBarLayout.kt / ComposerView.kt ↔ MessageItem.ets / ChatView.ets）

| # | 项 | 安卓 file:line · 期望值 | 鸿蒙现状 file:line · 现状 | 源码差异 |
|---|---|---|---|---|
| C1 | 用户气泡圆角 | MessageRow.kt:566 `RoundedCornerShape(20.dp)`（= Theme.kt:153 Radius.bubble） | MessageItem.ets:319 `borderRadius(20)` | 已对齐 |
| C2 | 用户气泡内边距 | :567 `horizontal 15.dp, vertical 10.dp` | MessageItem.ets:317 `left/right 15, top/bottom 10` | 已对齐 |
| C3 | 气泡右侧最小留白 | :512 `Spacer(Modifier.width(48.dp))` | MessageItem.ets:324 `.padding({ left: 48 })`（用户行右对齐） | 已对齐 |
| C4 | 消息左右 gutter | :502 `Theme.Spacing.gutter` 16dp | MessageItem.ets:371 `.padding({ left: 16, right: 16 })`；ChatView.ets:989 列表 `padding({ left: 16, right: 16, top: 10 })` | 已对齐 |
| C5 | 消息间距 | Theme.kt:161 `messageGap = 18.dp`（ChatView.kt:1113 spacedBy） | ChatView.ets:928 `List({ space: 18, ... })` | 已对齐 |
| C6 | 输入栏圆角 | ComposerBarLayout.kt:44 `cardRadius 22.dp`（pill :43 26dp） | ChatView.ets:715 TextArea `borderRadius(22)` | 已对齐 |
| C7 | 发送按钮图标 | ComposerView.kt:1849 `Sym("arrow.up.bold", sysFont(15, Bold))` → 字形 15×1.35=20.25dp | ChatView.ets:762 `Icon({ name: 'ArrowUpBold', iconSize: 15, ... onAccent })`（Icon 内套用 Sym 1.35 画布 → 20.25vp），42×42 圆（:764-767） | 已对齐 |
| C8 | 停止按钮图标 | :1849 `Sym("stop.fill")` → SquareFill，size 15 → 字形 20.25dp | ChatView.ets:750 `Icon({ name: 'SquareFill', iconSize: 15, ... danger })`（20.25vp） | 已对齐 |
| C9 | 输入框最小/最大高 | ComposerView.kt:1561 `heightIn(min = 36.dp)`（+ padding top/bottom 7）；:1623 `TextFieldLineLimits.MultiLine(minHeightInLines = 1, maxHeightInLines = 6)` | ChatView.ets:717 `.constraintSize({ minHeight: 36, maxHeight: 146 })`、:718 `.maxLines(6)` | 已对齐（maxHeight 146 按 6 行上限取值） |
| C10 | 输入框占位文案 | ComposerView.kt:1573 `"Message Alma"`（IosFont.message 17sp，:1574） | ChatView.ets:709 `placeholder: 'Message Alma'` + :711 `fontSize(17)` | 已对齐 |
| C11 | 顶栏标题字号 | TitleCapsule.kt:83 `IosFont.subheadline.semibold` = 15sp / SemiBold（Type.kt:132） | ChatView.ets:627-629 `fontSize(15)` + `fontWeight(600)` | 已对齐 |

### 3.D 差异状态（M2a-5 提交后）

1. **颜色 token（3.0）**：已换成安卓 graphite 调色板，明暗两套全部对齐 → ✅ 已处理。
2. **Unicode 字符当图标**：组件里已清零（`★ ↕ ⚙ ↑ ■ ✕ ✓ ＋ 💬 ▸ ▾ ⋯ ‹` 等全部换成 `Icon`，符号名逐个校验在 `SymIcons.ets` 206 个内），host-tests `visual.test.ts` 有源码守卫 → ✅ 已处理。
3. **连接页结构（3.A）**：应用图标 88dp/22、主按钮 64/14 + ScanQrCode、Paste a pairing link + 弹窗、底部说明 13sp → ✅ 已处理；仅 A10 右上关闭（onDone 模式）未实现。
4. **仍存差异**：B1（断点只看宽不看 smallestWidth，近似）、B8（会话列表无 in-card 26dp 卡片容器，未实现）、A10（未实现）。
5. **尺寸 token 收口**：新增 `Radius`（bubble 20 / composer 22 / code 12 / chip 14 / card 26 / row 12 / button 14 / appIcon 22，Theme.ets:108-118）与 `Space`（gutter 16 / messageGap 18，:120-123）；三页关键值已对齐，其余组件仍用字面量。

## 4. 口径

- 图标：同义用同一个符号；禁止系统默认图标/Unicode 字符占位；尺寸、线宽、颜色 token 照抄
- 布局：组件顺序、层级、间距、圆角、字号与安卓对应页一致；平板断点沿用安卓双栏行为
- 差异分级：影响识别或操作 = Major；观感偏差（几 dp、颜色近似）= Minor
- `*Fill` 偶奇填充图标（CircleStopFill、StarFill 等）在 ArkUI Path 无 fillRule，由工程师单独验证，渲染方式可换 SVG，图标数据不变（清单见 §5）

## 5. 偶奇填充（EvenOdd）图标清单 —— 已核源码

源码依据：`design/SymIcons.kt:52` —— `f(d)` 助手固定 `addPath(..., fill = Ink, pathFillType = PathFillType.EvenOdd)`；`sf(d)`（:42）是 nonzero 绕向的单路径描边+填充。`*Fill` 符号共 **21 个**，其中 **20 个走 `f()`（EvenOdd）**、1 个走 `sf()`（nonzero，无偶奇风险）。

| 走 f()（EvenOdd，需真机逐形核对） | 走 sf()（nonzero） |
|---|---|
| CameraFill · CircleAlertFill · CircleArrowDownFill · CircleArrowUpFill · CircleCheckFill · CirclePauseFill · CircleStopFill · CircleXFill · FolderFill · HandFill · LockFill · MessageSquareTextFill · MessagesSquareFill · MicFill · PlayFill · SendFill · SquareCheckFill · SquareFill · StarFill · TriangleAlertFill | MessageCircleFill |

验收口径：
- 渲染方式不限（ArkUI `Path` 绕向 / SVG 资源），**判定只看真机截图与源码路径形状是否一致**（外轮廓、内部镂空孔是否被填实、线宽、颜色 token 取当前主题 `Ink`）
- 任一处偶奇填错（如内孔被填成实心、形状反向）记 `QA-BUG-V0x`，按 Major 计（识别错误）
- 21 个符号中，P0 三页会实际出现的（按 2026-12-26 13:47 源码复核更正，见 §6）：CircleCheckFill、CircleXFill、CircleAlertFill、HandFill、CameraFill、StarFill、FolderFill、SquareFill、MessagesSquareFill、PlayFill，共 10 个

## 6. §5 逐符号判定表（P0 三页，源码复核 2026-12-26 13:47）

复核方法：parse `design/SymIcons.kt` 每个符号 `f("…")` 的 path 字符串，按 M/Z 拆子路径，统计子路径数、绕向（有符号面积）、内嵌孔，并对 EvenOdd / nonzero 两种填充逐像素比对（0.2 单位步长）。结论：这 10 个符号的子路径绕向均为正负交替，EvenOdd 与 nonzero 的填充面积 **完全一致**（不依赖 fillRule）；真正的判定点是「有没有孔、几个孔」。

> 更正：§5 原先列的「P0 优先 7 个」（StarFill、SendFill、PlayFill、CircleStopFill、CircleCheckFill、LockFill、CameraFill）是按符号名推测的，已作废。源码实际：`SendFill(paperplane.fill)`、`CircleStopFill(stop.circle.fill)`、`LockFill(lock.fill)` 不在 P0 三页（P0 聊天页停止按钮用的是 `stop.fill`→SquareFill，发送按钮是 `arrow.up.bold`）；`play.fill` 在 P0 会话列表里走的是 ThreadGlyphs.playFill（lucide 路径），不是 SymIcons.PlayFill。

### 6.1 逐符号表（期望填充 / 孔数 / 页面·控件·触发）

| # | 符号 | helper | 子路径 | 期望填充（孔数） | 偶奇可判 | P0 页面 · 控件 · 触发（android-native 源码位置） |
|---|---|---|---|---|---|---|
| 1 | CircleCheckFill | f() | 2 | 实心圆 + **1 个镂空 ✓ 孔**（孔面积 21.3） | ✅ 可判（1 孔） | 会话列表 → 长按会话进多选态 → 行首选中圈（ThreadsView.kt:1862）；聊天页 → 工具输出完成状态行「Done」（MessageRow.kt:2848、2596） |
| 2 | CircleXFill | f() | 2 | 实心圆 + **1 个镂空 ✕ 孔**（30.3） | ✅ 可判（1 孔） | 聊天页 → 工具输出失败状态行「Failed」（MessageRow.kt:2836、2595，state=output-error） |
| 3 | CircleAlertFill | f() | 3 | 实心圆 + **2 个镂空孔**：! 竖条（9.0）+ ! 圆点（2.2） | ✅ 可判（2 孔） | 会话列表 → 会话行等待态（ThreadsView.kt:2001，waiting ≠ Approval）；聊天页 → 工具状态行「Timed out / Exit N」（MessageRow.kt:2845、2597） |
| 4 | HandFill | f() | 4 | 实心手掌 + **3 个镂空指缝**（7.2 / 7.7 / 6.0） | ✅ 可判（3 孔） | 会话列表 → Needs You 分组标题（ThreadsView.kt:1702）；会话行等待审批（ThreadsView.kt:2001 Approval）；聊天页 → 工具状态行「Waiting for approval」（MessageRow.kt:2853、2597，approval-requested） |
| 5 | CameraFill | f() | 3 | 实心相机 + **1 个环形孔（镜头，46.3）** + 中心 **1 个实心圆点**（14.4） | ✅ 可判（1 环孔 + 中心实心点） | 连接页 → 点「扫码配对」（A1）→ 扫码页相机未出帧时的占位（QRScannerView.kt:62） |
| 6 | StarFill | f() | 1 | 实心五角星，**0 孔** | ❌ 不可判（偶奇无差异）→ 只看形状/尺寸/颜色 token | 会话列表 → Pinned / Favorites 分组标题左侧（ThreadsView.kt:1020、ThreadGrouping.kt:280）；已星标会话行右侧（ThreadsView.kt:1989）｜fixture 有 2 条星标，进列表即可见 |
| 7 | FolderFill | f() | 1 | 实心文件夹，**0 孔** | ❌ 不可判 | 会话列表 → 项目分组行（展开态，ThreadsView.kt:1686；折叠态换 `folder` 描边，:1032）；聊天页顶栏项目名 token（ChatView.kt:1496） |
| 8 | SquareFill | f() | 1 | 实心圆角方块，**0 孔** | ❌ 不可判 | 聊天页 → 输入框右侧停止按钮（ComposerView.kt:1849，symbol `stop.fill`→SquareFill）｜触发：回复正在流式输出 |
| 9 | MessagesSquareFill | f() | 1 | 实心对话气泡，**0 孔** | ❌ 不可判 | 会话列表 → New Replies 分组标题（ThreadsView.kt:1726）｜触发：存在关闭期间收到回复的会话 |
| 10 | PlayFill | f() | 1 | 实心三角，**0 孔** | ❌ 不可判 | **不在 P0 三页**（P1 agents 页面才用；会话列表视频附件走 ThreadGlyphs.playFill） |

汇总：P0 三页的 `f()` 图标 **10 个**，其中 **5 个有孔可判**（CircleCheckFill / CircleXFill / CircleAlertFill / HandFill / CameraFill），**5 个无孔只看形状/线宽/颜色**（StarFill / FolderFill / SquareFill / MessagesSquareFill / PlayFill）。
其余 10 个 `f()` 符号（CircleArrowDownFill、CircleArrowUpFill、CirclePauseFill、CircleStopFill、LockFill、MessageSquareTextFill、MicFill、SendFill、SquareCheckFill、TriangleAlertFill）只出现在 P1/P2 页面 → 本轮视觉走查记「未覆盖」，随页面交付补核。

### 6.2 取证口径（回应测试工程师三点）

- 截图裁图标区域放大 + uitest 取控件 bounds，逐个确认「外轮廓完整 / 内孔透空还是填实 / 线宽无断线」；证据按 `V0x-<iconName>.png` 命名
- 有孔符号二选一判定：孔数对上且透空 → 通过；孔被填实或外轮廓反向 → `QA-BUG-V0x` Major
- 无孔符号不判偶奇，只判形状（与源码路径形状一致）、尺寸、线宽、颜色 token（当前主题 Ink）
- 每行判定都写清触发路径；操作没跑到（如没有 output-error 会话）就记「未覆盖」，不写通过

## 7. M2a-5 提交内容（已提交；父 `998439edb`）

提交文件：`entry/src/main/ets/theme/SymIcons.ets`（206 符号）、`components/Icon.ets`、`theme/Theme.ets`（石墨 Palette + Radius/Space token）、`components/{ChatView,ConnectView,MessageItem,Sidebar,SettingsView,TrashView}.ets`、`pages/Index.ets`、`host-tests/visual.test.ts`，以及本清单 `harmonyos/icon-layout-parity-checklist.md`。

- **颜色**：Theme.ets 换 Android 石墨调色板（§1），明暗两套对齐；新增 star/fg2/ctlFg/line2/pillHover/surfaceCard/surfaceCardPicked；`Radius` 增 card 26 / row 12 / button 14 / appIcon 22（Theme.ets:108-118），`Space` 保留 gutter 16 / messageGap 18（:120-123）。
- **图标**：`SymIcons` 206 符号 + `Icon` 组件；组件内 Unicode 占位清零（含侧栏跳转面板的 `＋`/`💬`），所用符号名全部命中 206 个表。
- **布局对齐**：§3.A A1–A9 已对齐（A10 右上关闭未实现）；§3.B B2–B7 已对齐（B1 近似、B8 未实现）；§3.C C1–C11 全部对齐。
  - A7：`Paste a pairing link` → `PasteDialog`（TextInput `alma://connect?…` + Cancel/Connect，对应 PairingView.kt:88-96 IosAlert 字段）
  - B6：排序控件图标改为 Android ChatSort 的 `Star` / `Clock`（Sidebar.ets:347）
  - C9：`minHeight 36 / maxHeight 146 / maxLines 6`（ChatView.ets:717-718）；C10：`placeholder: 'Message Alma'` + 17sp（:709、:711）；C11：顶栏标题 15sp / 600（:627-629）
- **验证**：host-tests 80/80（`visual.test.ts` 7 条源码守卫）；`assembleHap` BUILD SUCCESSFUL（含 SignHap）。
- **仍存差异**：A10 未实现；B1 只看宽不看 smallestWidth（近似）；B8 无 in-card 26dp 卡片容器（未实现）。

## 8. 6 行「待核」的源码补齐（QA 提供；**已回写到 M2a-5 提交**）

QA 用源码（android 55a0c2b39 / 鸿蒙 998439edb）补齐了 6 行两侧 file:line。下表鸿蒙一栏已更新为 M2a-5 提交的行号与现状，判定按提交后的代码记。

| # | 安卓 file:line · 期望值 | 鸿蒙 M2a-5 提交 file:line · 现状 | 判定 |
|---|---|---|---|
| B8 | ThreadsView.kt:1444/1597 卡片容器 26dp | Sidebar.ets:452-486 分组为「组头 + 平铺行」，仍无 26dp 卡片容器（未实现） | 不一致 Minor（未实现，保留） |
| C3 | MessageRow.kt:512 右侧留 48dp | MessageItem.ets:324 `.padding({ left: 48 })`（用户行右对齐） | 已对齐 |
| C5 | Theme.kt:161 messageGap 18dp（ChatView.kt:1113） | ChatView.ets:928 `List({ space: 18, ... })` | 已对齐 |
| C9 | ComposerView.kt:1561 min 36dp、:1623 最多 6 行 | ChatView.ets:717-718 `.constraintSize({ minHeight: 36, maxHeight: 146 })`、`.maxLines(6)` | 已对齐 |
| C10 | ComposerView.kt:1573 "Message Alma"（无省略号），17sp | ChatView.ets:709 `placeholder: 'Message Alma'`、:711 `fontSize(17)` | 已对齐（文案 + 字号） |
| C11 | ChatView.kt:1477 TitleCapsule → TitleCapsule.kt:78 subheadline.semibold = 15sp SemiBold | ChatView.ets:627-629 `fontSize(15)` + `fontWeight(600)` | 已对齐 |

说明：原 998439edb 版本这 6 行的鸿蒙行号（Sidebar.ets:147、MessageItem.ets:275/295、ChatView.ets:634-636、:721、:728-729、:918）已被本提交的改动取代，走查一律按上表的新行号。

## 9. P0 10 个图标的出现位置裁定（PM，2026-12-26 14:00；**14:05 按黑板裁定对齐**）

现状（998439edb）：10 个 P0 图标里只有 **StarFill / FolderFill / SquareFill** 3 个有真实出现位置；QA 实测 23011 fixture 的 10 条会话全是 text / step-start 两种 part，没有任何 tool part；侧栏无多选态、无 Needs You / New Replies / Favorites 分组（ThreadGrouping.ets:5 GTD 未移植）；扫码走系统 ScanKit，无自绘扫码页。

**裁定（与黑板 14:05 一致）：M2a-5 不扩功能范围。**

### 9.A M2a-5 走查只判 3 个有渲染点的图标

| 符号 | 触发 | 期望 |
|---|---|---|
| StarFill | 2 条星标行 / Favorites 标题 | 实心星，无孔 |
| FolderFill | 5 个工作区分组行 | 实心文件夹，无孔 |
| SquareFill | 流式输出期间的停止按钮 | 实心方块，无孔 |

### 9.B 其余 6 个（M2a-5 记「未覆盖 / N/A」，不记通过，不阻塞提交与收尾）

| 符号 | 本轮记法 | 后续归属 |
|---|---|---|
| CircleCheckFill | 本轮走查「未覆盖」 | gtask_5f1a15a63c（工具状态行 icon 对齐，独立提交）+ gtask_bd73d74fee（fixture 补 tool part）+ gtask_f3f8d26779（走查） |
| CircleXFill | 本轮走查「未覆盖」 | 同上 |
| CircleAlertFill | 本轮走查「未覆盖」 | 同上 |
| HandFill | 本轮走查「未覆盖」 | M2b GTD 分组 / approval 状态（gtask_5f1a15a63c 含 HandFill） |
| MessagesSquareFill | 本轮走查「未覆盖」 | M2b New Replies 分组 |
| CameraFill | **N/A（不适用）** | 鸿蒙扫码走系统 ScanKit，无自绘取景页 → 移出 P0 判定集 |

> M2a-5 提交（含 §3 的 icon 替换与布局对齐）不改 §9 的图标出现位置与判定集：本轮走查仍只判 StarFill / FolderFill / SquareFill，5 个记「未覆盖」、CameraFill 记 N/A。

**不进 M2a-5 提交**：工具状态行换图标（CircleCheckFill / CircleXFill / CircleAlertFill / HandFill）单列 gtask_5f1a15a63c，本地改、M2a-5 提交之后再推；23011 灌 tool part fixture 单列 gtask_bd73d74fee。

5 个有孔图标的偶奇填充风险：由 @software-engineer 在 gtask_5f1a15a63c 里本地验证（报方法与证据），不在 M2a-5 走查判定内。

### 9.C 走查报告写法

- StarFill / FolderFill / SquareFill：正常判定（通过 / 失败 + Major/Minor），截不到记「未覆盖」
- 9.B 的 5 个：本轮「未覆盖」；CameraFill：N/A
- 9.A 之外的 §3 布局行照常判定（§3.A 的 Major 候选：连接页缺 88dp 应用图标、主按钮 64→46 高 / 14→12 圆角）

## 10. 工程师落地记录（M2a-5 提交，基线 `998439edb` → 本提交）

§3 已按本提交的树刷新为 v1.1（含 6 行「待核」补齐），逐项行号与状态以 §3 / §8 为准；本节不重复逐行行号表，只留已知差异与背景。

### 10.A 已落地

见 §3「源码差异」列：3.0 颜色 token 换整表；§3.A A1–A9、§3.B B2–B7、§3.C C1–C11 已对齐。图标口径按 §5/§6/§9 不变（走查只判 StarFill / FolderFill / SquareFill，另 5 个记「未覆盖」、CameraFill 记 N/A）。补充：

- §3.B B6 排序控件图标按安卓 ChatSort 用 `Star` / `Clock`（Sidebar.ets:339），不是 StarFill / ArrowUpDown
- §3.C C10 输入框文案 + 字号：`placeholder: 'Message Alma'` + `fontSize(17)`（ChatView.ets:709、:711，对应 ComposerView.kt:1573-1574）
- §3.C C9 输入框 `minHeight 36 / maxHeight 146 / maxLines 6`（ChatView.ets:717-718）；146 = 6 行 × 22 行高 + 上下 7dp
- 侧栏跳转面板（Ctrl+K）的 `＋` / `💬` 也换成 `Icon`（Plus / MessageCircle，Sidebar.ets:562-566）

### 10.B 仍存在的已知差异（不阻塞 M2a-5 提交）

1. 正文字号：鸿蒙全站正文 15sp，安卓 Type.kt body 17sp（message = body）—— 全站字阶迁移需独立一单，不在本次提交；输入框字号已单独对齐为 17sp（C10）。
2. C11 容器：安卓顶栏是 TitleCapsule（胶囊 + 项目/模型 token 行），鸿蒙是「标题 + 副标题 + 模型 chip」平铺行 → 结构差；标题字号已对齐 15sp / 600（ChatView.ets:627-629）。
3. B1：鸿蒙断点只看宽度 ≥600vp（安卓还要 smallestScreenWidthDp ≥600），平板 674vp 走查不受影响。
4. B8：鸿蒙侧栏无 in-card 26dp 项目分组卡（侧栏为平铺行；安卓侧栏也走 inCard=false 分支）→ 结构差，未实现；`Radius.card = 26` 已备（Theme.ets:113）。
5. A10 右上关闭（onDone 模式）：鸿蒙 ConnectView 是根页面门，无 onDone / 模态形态 → N/A。
6. A11 扫码页相机占位：鸿蒙走系统 ScanKit，无自绘取景页 → N/A。
7. A3 E2E 中继（`e2e=1` + `k=`）：`addServerFromInput` 仅提示未实现，RelayCrypto / RelayTunnel 另单。
8. 工具状态行 4 个有孔图标（CircleCheckFill / CircleXFill / CircleAlertFill / HandFill）按 §9.B 另列 gtask_5f1a15a63c，不进本次提交。
9. 主题 `star`（#C9923A / #C99A4C）仅 B7 星标用；其余 Status 色档（waiting / done / failed / merged）已入 Theme 但页面尚未全部改读。

### 10.C 验证

- host-tests：80/80（`visual.test.ts` 7 条源码守卫：无 Unicode 占位、石墨调色板、Radius/Space token、206 符号表、Icon Path 渲染、§3 布局值、§3 回补项）
- `assembleHap` BUILD SUCCESSFUL（含 SignHap）；versionCode 700（699 是上一轮 QA 包，700 可覆盖安装）

## 11. 工具状态行 icon 对齐（gtask_5f1a15a63c，M2a-5 之后的独立提交）

- 新增 `entry/src/main/ets/common/ToolStatus.ets`：`toolStatusOf(part)` 按 android-native `chat/MessageRow.kt:2830-2865`（ToolStatusLine）与 `:2588-2625`（ToolLine 行尾状态符号）派生 `{icon, label, tone, headerTone, spinner, duration}`：
  - output-error → `CircleXFill` + "Failed"（danger）
  - output-available 非 shell → `CircleCheckFill` + "Done"（accent；折叠行符号 headerTone=muted）
  - output-available shell（output 带 stdout/stderr）：running → `Clock` + "Running"；timedOut → `CircleAlertFill` + "Timed out"；exitCode≠0 → `CircleAlertFill` + "Exit N"；signal → `CircleAlertFill` + "Killed by S"；否则 `CircleCheckFill` + "Done"；时长 345 ms / 1.2 s（durationMs，或 finishedAt−startedAt）
  - approval-requested → `HandFill` + "Waiting for approval"（warn）
  - 其他（streaming 等）→ LoadingProgress + "Running"
- `components/MessageItem.ets` ToolView：折叠行行尾由文字状态改为状态符号（LoadingProgress 或 Icon 16vp，:145-149）；展开详情顶部新增状态行（图标 15vp + 15sp 文案 + 「· 时长」，:173-193）
- 验证：host-tests 91/91（新增 `host-tests/toolstatus.test.ts` 11 条）；`assembleHap` BUILD SUCCESSFUL（含 SignHap）
- 偶奇填充本地验证（不进仓库）：`harmony-icons/fill-verification.md` + `harmony-icons/icon-fill-preview.svg`（software-engineer 工作目录）—— 480×480 栅格 even-odd vs non-zero 逐像素比较：30 个 kind=2 填充符号中 29 个完全一致；只有 `SparklesRectangleStack`（未在组件中使用）不一致。P0 10 个 f() 图标全部一致；孔数 CircleCheckFill 1 / CircleXFill 1 / CircleAlertFill 2 / HandFill 3 / CameraFill 1（环孔 + 中心点）/ StarFill、FolderFill、SquareFill、MessagesSquareFill、PlayFill 0
- versionCode 700→701（可覆盖 700 安装）
- 行号漂移：MessageItem.ets 因本提交整体 +24（C1 :295→:319、C2 :293→:317、C3 :300→:324、C4 :347→:371，已回写 §3/§8）

## 12. M3 键鼠 / 三形态（本提交）

- 硬件键盘 Enter 发送（Shift / Ctrl / Alt + Enter 换行；软键盘 Enter 仍换行）：`components/ChatView.ets` TextArea `.onKeyPreIme`（ComposerView.kt:1608-1630）
- Esc 关闭弹层 / 取消编辑：ChatView 根 Stack `.onKeyEvent`（keyCode 2070）
- Ctrl+K / ⌘K 打开会话跳转面板（R-5）：`pages/Index.ets` 根 Stack `.onKeyEvent` → AppStorage `almaPaletteTick` → `components/Sidebar.ets` `@Watch('onPaletteTick')` → `openPalette()`
- 断点：<600vp 单栏（compact）、600–840vp 双栏（medium）、≥840vp 宽侧栏（expanded）；UIContext 媒体查询 + 根 Stack `onAreaChange` 双源（Index.ets:17、:74、:235-241）；侧栏宽 `w < 820 ? max(260, w*0.4) : 340`（:117-123）；2in1 窗口缩放实时切
- versionCode 701→702
- 验证：host-tests 91/91；`assembleHap` BUILD SUCCESSFUL（含 SignHap）
- 行号漂移（本提交）：ChatView.ets 自 :722 起 +24（C4 :989、C5 :928、C7 :762、C8 :750）；Sidebar.ets 自 :20 起 +8（B3 :160-165、B4 :368、B5 :166-168、B6 :347、B7 :150、B8 :452-486），已回写 §3/§8

## §13 图标尺寸语义（2026-12-26 14:2x 修复「按钮图标太小」）

- **根因**：安卓 `design/Sym.kt:285-296` 的 `Sym(name, size)` 把字形画在 `size * SYM_CANVAS`（1.35；圆形类 1.15；`chevron.up/down` 2.15），外框 `size * SYM_BOX`（1.25）。鸿蒙 `Icon.ets` 之前直接按 `iconSize` 原样绘制，所以每处按钮图标都比安卓小约 26%–35%。
- **修复**：`components/Icon.ets` 套用同一套度量（`SYM_BOX 1.25` / `SYM_CANVAS 1.35` / `SYM_CANVAS_CIRCLE 1.15` / `SYM_CANVAS_VCHEVRON 2.15`）；`iconSize` 的含义改为安卓 `Sym(name, size)` 的 `size`，各调用点传安卓原值。
- **对齐的调用点**：发送 `ArrowUpBold` 18→15、停止 `SquareFill` 14→15、顶栏 `Ellipsis` 20→18、返回 `ChevronLeft` 26→25、模型胶囊 `ChevronDown` 10→**8**（`TitleCapsule.kt:79` 8.dp × 2.15 = 17.2）、对勾 `Check` 16→15；侧栏 `Settings` 18→21（`toolbarSymbolSize("gearshape")` 20.9）、`SquarePen` 16→19（toolbar 默认 19）、`RotateCw` 18→**19**（toolbar 默认 19 → 25.65，侧栏与回收站一致）、排序 `Star/Clock` 15→16（菜单图标 16dp）、分组折叠 `ChevronRight/Down` 10→12（caption.semibold 12sp）、`Trash` 14→17（`Sym("trash")` 默认 17）；连接页 `ScanQrCode` 20→17（body 17sp）、`X` 14→13（PairingView.kt:84 13dp）。
- **I1–I9 复核（画布 = 名义 × 系数，容差 ±1vp）**：I1 发送 15×1.35=20.25 ✅ / I2 停止 15×1.35=20.25 ✅ / I3 ⚙ 21×1.35=28.35（目标 28.2）✅ / I4 New chat 19×1.35=25.65 ✅ / I5 刷新 19×1.35=25.65 ✅ / I6 搜索 15×1.35=20.25 ✅ / I7 返回 25×1.35=33.75 ✅ / I8 模型下拉 8×2.15=17.2 ✅ / I9 星标 11×1.35=14.85 ✅。`host-tests/visual.test.ts` 已加这 9 行的计算守卫。
- **守卫**：`host-tests/visual.test.ts` 新增 1 条（Sym 四个常数 + 调用点取值），host-tests 92/92。

### 13.1 I1–I9 基准行号（锚定 `228e12183`，versionCode 704；PM 16:17 回写）

> 源码口径：`git show 228e12183:<path>`（不读工作区）。行号以 `228e12183` 为准；703（`24f45df61`）→704 逐行重算，I1–I9 九行行号恰好未漂、取值未变。

| # | 鸿蒙 `228e12183` | iconSize（名义） | 画布 = 名义 × 系数 | 目标 ±1vp | 判定 |
|---|---|---|---|---|---|
| I1 发送 | `components/ChatView.ets:762` `ArrowUpBold` | 15 | 20.25 | 20.25 | ✅ |
| I2 停止 | `components/ChatView.ets:750` `SquareFill` | 15 | 20.25 | 20.25 | ✅ |
| I3 ⚙ | `components/Sidebar.ets:363` `Settings` | 21 | 28.35 | 28.2 | ✅ |
| I4 New chat | `components/Sidebar.ets:400` `SquarePen` | 19 | 25.65 | 25.65 | ✅ |
| I5 刷新 | `components/Sidebar.ets:358` `RotateCw`（`TrashView.ets:47` 同为 19） | 19 | 25.65 | 25.65 | ✅ |
| I6 搜索 | `components/Sidebar.ets:355` `Search` | 15 | 20.25 | 20.25 | ✅ |
| I7 返回 | `components/ChatView.ets:622` `ChevronLeft`（`TrashView.ets:39` / `SettingsView.ets:76` 同为 25） | 25 | 33.75 | 33.75 | ✅ |
| I8 模型下拉 | `components/ChatView.ets:647` `ChevronDown` | 8 | 17.2 | 17.2 | ✅ |
| I9 星标 | `components/Sidebar.ets:150` `StarFill` | 11 | 14.85 | 14.85 | ✅ |

- 两处更正来源：I5 按 `toolbarSymbolSize` 默认 19（`Sym.kt:277`，原 18）；I8 按 `TitleCapsule.kt:79` 的 8.dp（原 11）。
- `Icon.ets` 四常数 1.25 / 1.35 / 1.15 / 2.15 与 `Sym.kt:237-296` 一致；703 时字形按 `glyphSize/24` 的 transform 缩放，704 起改为 `Shape.viewPort` 一步映射（几何与线宽同缩，见 §13.4）。
- 本表为 **704 走查**的 I1–I9 基准行号（`228e12183`）；上文 §13 主节的 I1–I9 复核行是同一结论的摘要，逐行 file:line 以本表为准。行号漂移时以 `git show <走查基准 SHA>:<path>` 重新取。

### 13.2 图标触控区（44dp）—— 不进本轮 703 判定集

- 安卓基准：`Controls.kt:341` `NavGroupIcon` 触控区 44dp；`Sym.kt` 外框 `SYM_BOX = 1.25`（图标占位框，不等于触控区）。
- 鸿蒙现状（源码估算，非真机测量）：侧栏 `Search` 触控区 ≈ 15×1.25 + 12 ≈ **30.75vp**；`Settings` ≈ 21×1.25 + 16 ≈ **42.25vp** —— 均小于 44dp，记 Minor。
- 口径：704 走查判定集仍只有 §13.1 的 I1–I9（**以着墨为准**，画布+着墨双记）；触控区两处（Search ≈30.75vp、Settings ≈42.25vp）704 未改（`Sidebar.ets:355`/`:363` 调用点未动），仍记 Minor，列下一批布局修复，不阻塞 704。
- 另记一处 Minor（不在 I1–I9）：默认模型对勾原 `SettingsView.ets:266` `iconSize: 16` → **704 已改为 15**（安卓 `SettingsView.kt:258` 15.dp），新行号 `SettingsView.ets:284`。

### 13.3 清单回写状态

- 仓库版 `harmonyos/icon-layout-parity-checklist.md`（`24f45df61`，294 行）的 §13 已含根因 / 修复 / I1–I9 复核，但尚无 §13.1 的逐行鸿蒙 file:line 与 §13.2 触控区一节；PM 工作区版（348 行）先补了这三节。
- **704 已入库**：`228e12183` 已把 §13.1–§13.4 合入仓库版 `harmonyos/icon-layout-parity-checklist.md`。
- **本工作区回写（16:17，PM 未提交）**：把 §13.1 的行号锚点从 `24f45df61` 改到 `228e12183`（I1–I9 行号未漂、数值未变）、§13.2 对勾改 `:284` 并注明触控区 704 仍未改、§13.3 改为现状；**随 A3 小步的下一个 SHA 入库**，不单独出 SHA。

### 13.4 704：字形绘制从「内层 24vp Stack + transform.scale」改为 `Shape.viewPort`（本轮）

- **根因（703 遗留）**：703 的 `Icon.ets` 把字形画在内层 24vp Stack 里再 `transform.scale({ x: glyphSize/24, y: glyphSize/24 })`。ArkUI 中 transform 不改变布局占位，且父级约束（如按钮/胶囊的固定高度）会先把 24vp 内层压小，缩放后再缩一次 —— glyphSize < 24 的图标（发送、停止、搜索、模型下拉、星标）实际渲染偏小。
- **修复**：`components/Icon.ets` 改为 `Shape().viewPort({ x: 0, y: 0, width: 24, height: 24 }).width(glyphSize).height(glyphSize)`，24 单位字形空间一步映射到 glyphSize 方块（几何与线宽同缩，等价安卓 ImageVector 的 24 viewport）；外层 Stack 占位改为 `layoutSize() = max(boxSize, glyphSize)`，父约束不再把图标二次压小。无 transform 依赖，§13 画布系数语义不变。
- **判定影响**：§13.1 的 I1–I9 目标值（名义 × 系数）不变；走查量的是字形 bounds，不受占位框变化影响。
- **守卫**：`host-tests/visual.test.ts` 的 Icon 两条断言改为 viewPort 口径（不得再出现 `.scale(`；Shape 尺寸 = glyphSize；容器 = layoutSize）。
