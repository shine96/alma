# 鸿蒙端 icon / 布局对齐清单（v0 · 对照 android-native 源码，不用安卓设备）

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

## 3. v1 · 逐页逐项对照（对照 android-native 源码；鸿蒙侧行号取 `998439edb`）

行格式：`项 | 安卓 file:line + 期望值 | 鸿蒙现状 file:line + 现状值 | 判定`。判定由 QA 在真机截图核对后填四态 + Major/Minor；本表「源码差异」列已按源码判定，不用上机就能看出。

### 3.0 全局颜色 token（三页共用，先对这条，再对页面）

| 项 | 安卓 Theme.kt（light / dark） | 鸿蒙 Theme.ets（light / dark） | 源码差异 |
|---|---|---|---|
| 画布底 | :63 `#ffffff / #1a1a1e` | :32 `#FFFFFF` / :58 `#101114` | 浅色同；**深色不同** |
| 主文字 | :64 `#1c1c21 / #ededf1` | :37 `#17181C` / :63 `#ECEDF0` | 近似 |
| 强调色（primary） | :70 `#45474e / #c6c8ce`（graphite 石墨） | :40 `#4F46E5` / :66 `#8B90FF`（靛蓝） | **不同（全站主按钮/选中/链接都受影响）** |
| 卡面 card | :66 `#ffffff / #232327` | :34 `#FFFFFF` / :60 `#191B20` | 深色不同 |
| 细线 border | :78 `#e3e3e8 / #333339` | :36 `#E4E6EB` / :62 `#2B2E37` | 近似 |
| 用户气泡底 | :84 `#f1f1f4 / #2d2d33` | :43 `#ECECFE` / 深色待核 | 浅色不同（带靛蓝调） |

### 3.A 连接页（PairingView.kt / QRScannerView.kt ↔ ConnectView.ets）

| # | 项 | 安卓 file:line · 期望值 | 鸿蒙现状 file:line · 现状 | 源码差异 |
|---|---|---|---|---|
| A1 | 页底色 | PairingView.kt:47 `Theme.Surface.background` = #ffffff / #1a1a1e | ConnectView.ets:277 `palette.bg` | 深色不同（同 3.0） |
| A2 | 应用图标 | :51-53 `size(88.dp)` + `RoundedCornerShape(22.dp)` | 无应用图标 | **缺整块（Major 候选）** |
| A3 | 主标题 | :56 `sysFont(34, Bold)` | :123-126 fontSize 34 Bold | 一致 |
| A4 | 副标题 | :58-61 `IosFont.body` + secondaryLabel | :127-129 fontSize 15 textSecondary | 近似 |
| A5 | 图标→标题间距 | :55 28dp | :133 padding top 28（但无图标） | 数值一致 |
| A6 | 主按钮「Scan QR code」 | :66 `radius=14.dp, height=64.dp, fillMaxWidth`；列 padding horizontal 24dp（:63） | :167-178 height 46 / radius 12 / fontSize 15 Medium；列 padding 16（:181） | **高度 64→46、圆角 14→12（Major 候选）** |
| A7 | 次入口「Paste a pairing link」 | :69-72 `IosFont.subheadline.medium` + secondaryLabel，`padding(vertical=6.dp)` | 无此按钮；等价能力是地址输入框 :141-151 + 提示 :152-154 | **未实现（A2）** |
| A8 | 按钮组间距 | :63 `spacedBy(12.dp)` | :136 `Column({ space: 10 })` | 差 2dp（Minor） |
| A9 | 底部说明 | :74-77 `IosFont.footnote` + tertiaryLabel，`padding(top=18,bottom=24)` 居中 | :259-265 fontSize 12 lineHeight 18 bottom 24 居中 | 字号档不同（Minor） |
| A10 | 右上关闭（onDone≠null） | :79-85 30dp 圆 + `padding(16.dp)`，`Sym("xmark", 13.dp)` | 无 | 未实现 |
| A11 | 扫码页相机占位 | QRScannerView.kt:62 CameraFill | :82-105 走系统 ScanKit，无自绘扫码页 | 不适用（未实现） |

### 3.B 会话列表（ThreadsView.kt / ChatSort.kt / design/Ios.kt ↔ Sidebar.ets / Index.ets）

| # | 项 | 安卓 file:line · 期望值 | 鸿蒙现状 file:line · 现状 | 源码差异 |
|---|---|---|---|---|
| B1 | 双栏断点 | design/Ios.kt:1519 `screenWidthDp >= 600 && smallestScreenWidthDp >= 600` | Index.ets:17 `MQ_MD '(min-width: 600vp)'`，:222-227 onAreaChange ≥600 | 近似（鸿蒙只看宽，未看 smallestWidth） |
| B2 | 侧栏宽度 | ThreadsView.kt:2157 `maxWidth<820 → max(260, maxWidth*0.4)`，否则 340dp | Index.ets:198 medium 300 / expanded 340 | 674vp 时安卓 ≈270dp，鸿蒙 300（Minor，+30vp） |
| B3 | 卡片行内边距 | :1599-1600 `padding(horizontal=gutter 16dp)`，row `vertical 12dp` | Sidebar.ets:146 `padding 10/10/9/9` | **h16→10、v12→9（Minor）** |
| B4 | gutter | Theme.kt:160 16dp | Sidebar.ets:352 `padding({left:14,right:8,top:10,bottom:4})` | 14 vs 16（Minor） |
| B5 | 双栏选中行 | :1604、:1847 `padding(horizontal=10dp)` + `RoundedCornerShape(12.dp)` + `Sys.fill` | Sidebar.ets:146 `borderRadius(10)` | 圆角 12→10（Minor） |
| B6 | 排序控件图标 | ChatSort.kt:16-19 `Pinned(star) / Recent(clock) / Manual(line.3.horizontal)`，走 `Sym` 矢量 | Sidebar.ets:326 `Text(threadSort==='pinned' ? '★' : '↕')` | **Unicode 占位，非矢量（Major 候选）** |
| B7 | 星标行图标 | ThreadsView.kt:1989 `Sym("StarFill")` | Sidebar.ets:135 `Text('★')` | **Unicode 占位（Major 候选）** |
| B8 | 卡片圆角 | :1444/1597 `RoundedCornerShape(26.dp)` | Sidebar.ets:316 项目分组卡 `borderRadius({topLeft:18,topRight:18})` | **26→18（Minor）**；`Radius.card=26` 已入 Theme.ets，Sidebar 卡片待套用 |

### 3.C 聊天页（MessageRow.kt / ComposerBarLayout.kt / ComposerView.kt ↔ MessageItem.ets / ChatView.ets）

| # | 项 | 安卓 file:line · 期望值 | 鸿蒙现状 file:line · 现状 | 源码差异 |
|---|---|---|---|---|
| C1 | 用户气泡圆角 | MessageRow.kt:566 `RoundedCornerShape(20.dp)`（= Theme.kt:153 Radius.bubble） | MessageItem.ets:294 `borderRadius(18)` | 20→18（Minor） |
| C2 | 用户气泡内边距 | :567 `horizontal 15.dp, vertical 10.dp` | MessageItem.ets:292 `left/right 14, top/bottom 10` | 15→14（Minor） |
| C3 | 气泡右侧最小留白 | :512 `Spacer(Modifier.width(48.dp))` | MessageItem.ets:300 `Row.padding({ left: 48 })`（原 `constraintSize maxWidth 86%`） | 已按 48 改齐（本地暂存） |
| C4 | 消息左右 gutter | :502 `Theme.Spacing.gutter` 16dp | MessageItem.ets:292 padding 14 | 16→14（Minor） |
| C5 | 消息间距 | Theme.kt:161 `messageGap = 18.dp` | ChatView.ets:903 `List({ space: 18 })`（原 14） | 已改齐（本地暂存） |
| C6 | 输入栏圆角 | ComposerBarLayout.kt:44 `cardRadius 22.dp`（pill :43 26dp） | ChatView.ets:726 TextArea `borderRadius(20)`，:743/757 按钮 21 | 22→20（Minor） |
| C7 | 发送按钮图标 | ComposerView.kt:1849 `Sym("arrow.up.bold", sysFont(15, Bold))` | ChatView.ets:749 `Text('↑')` fontSize 20 Bold，42×42 圆（:753-757） | **Unicode 占位（Major 候选）** |
| C8 | 停止按钮图标 | :1849 `Sym("stop.fill")` → SquareFill | ChatView.ets:736 `Text('■')` | **Unicode 占位（Major 候选）** |
| C9 | 输入框最小/最大高 | ComposerView.kt:1623 `maxHeightInLines = 6`；:1534 整栏 `heightIn(min=52.dp)` | ChatView.ets:716 `minHeight 42, maxHeight 160`，maxLines 7 | maxLines 7→6 待改（Minor）；minHeight 42 与安卓整栏 52 口径不同，待核 |
| C10 | 输入框占位文案 + 字号 | ComposerView.kt:1573 `"Message Alma"`（无省略号），17sp | ChatView.ets:709 `'Message Alma…'`，15sp（998439edb :721） | 差一个 `…` + 15sp→17sp（Minor，QA 源码核对） |
| C11 | 顶栏标题字号 | ChatView.kt:1477 TitleCapsule → TitleCapsule.kt:78 subheadline.semibold = 15sp SemiBold | ChatView.ets:634-636 16 Bold（:296 是 SheetHeader 17 Bold，非顶栏；已按 QA 更正） | 16 Bold → 15 SemiBold（Minor，源码已可判） |

### 3.D 源码已可判定的三类差异（不用上机）

1. **颜色 token 未对齐**（3.0）：强调色靛蓝 vs 石墨，深色底/卡面/气泡底都不同 → 影响三页全部主按钮、选中态、链接。
2. **Unicode 字符当图标**：B6 `★ / ↕`、B7 `★`、C7 `↑`、C8 `■`（连接页还有 `✕` :241、`📎` MessageItem.ets:240）→ 按 §4 口径属禁止项。
3. **连接页结构未按安卓**（3.A）：缺 88dp 应用图标、主按钮高度/圆角不同、缺「Paste a pairing link」入口与关闭按钮。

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

## 7. 工程师本地暂存（M2a-5，未提交；仓库 HEAD 仍 `998439edb`）

补丁在 `outputs/bots/software-engineer/harmony-icons/m2a5-visual.patch`，暂存副本 `harmony-icons/stage/`。本节行号是暂存副本的行号，提交后按新 SHA 再刷新一次。

- 颜色：`Theme.ets` 换 Android Palette/Status 明暗两套（§1），新增 `star/fg2/ctlFg/line2/pillHover/surfaceCard/surfaceCardPicked`；`Radius` 增 `card 26 / row 12 / button 14 / appIcon 22`，`Space` 保留 `gutter 16 / messageGap 18`
- 图标：`theme/SymIcons.ets`（206 符号）+ `components/Icon.ets`，21 处 Unicode 占位全部替换（§3.B B6/B7、§3.C C7/C8 已消）
- 布局已套用：B2 侧栏宽 `w<820 ? max(260, w*0.4) : 340`（Index.ets `sidebarWidth()`）；B3 行 16/9（Sidebar `ThreadRow`）；B4 头部左 16；B5 选中行 12 圆角 + 外 10 内 6 边距；C1 气泡 20；C2 气泡 15/10；C3 左留 48；C4 消息 gutter 16；C5 间距 18；C6 输入栏 22；A2 88dp 应用图标（22 圆角）；A6 扫码按钮 64/14 + 列左右 24；A8 间距 12
- 仍缺：A7「Paste a pairing link」入口、A10 关闭按钮（A2/A6 功能本身未实现，本轮不判）；B8 卡片 26 圆角待 Sidebar 项目卡套用；C9 maxLines 7→6 与 minHeight 口径、C10 省略号+17sp、C11 顶栏 15sp SemiBold（C10/C11 已由 QA 源码补齐，见 §8）
- 验证：host-tests 79/79（`visual.test.ts` 新增布局守卫 1 条）；暂存副本 `assembleHap` BUILD SUCCESSFUL


## 8. 6 行「待核」的源码补齐（QA 提供，已回写；基线 android 55a0c2b39 / 鸿蒙 998439edb）

QA 用源码补齐了两侧 file:line，6 行现在**源码已可判**，走查时按「不一致」判定而非「未覆盖」。行号以 998439edb 为准（§7 暂存副本行号会不同，提交后按新 SHA 刷新）。

| # | 安卓 file:line · 期望值 | 鸿蒙 998439edb file:line · 现状 | 判定 |
|---|---|---|---|
| B8 | ThreadsView.kt:1444/1597 卡片容器 26dp | Sidebar.ets:147 ThreadRow 10，无 26 卡片容器 | 不一致 Minor |
| C3 | MessageRow.kt:512 右侧留 48dp | MessageItem.ets:275 Blank + :295 maxWidth 86% | 不一致 Minor |
| C5 | Theme.kt:161 messageGap 18dp（ChatView.kt:1113） | ChatView.ets:918 List space 14 | 不一致 Minor |
| C9 | ComposerView.kt:1561 min 36dp、:1623 最多 6 行 | ChatView.ets:728 42/160、:729 maxLines 7 | 不一致 Minor |
| C10 | ComposerView.kt:1573 "Message Alma"（无省略号），17sp | ChatView.ets:721 'Message Alma…'，15sp | 不一致 Minor |
| C11 | ChatView.kt:1477 TitleCapsule → TitleCapsule.kt:78 subheadline.semibold = 15sp SemiBold | ChatView.ets:634-636 16 Bold | 不一致 Minor |

已更正一处：原 C11 鸿蒙栏写的 ChatView.ets:296 是 SheetHeader（17 Bold），真正的顶栏标题在 :634。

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

**不进 M2a-5 提交**：工具状态行换图标（CircleCheckFill / CircleXFill / CircleAlertFill / HandFill）单列 gtask_5f1a15a63c，本地改、M2a-5 提交之后再推；23011 灌 tool part fixture 单列 gtask_bd73d74fee。

5 个有孔图标的偶奇填充风险：由 @software-engineer 在 gtask_5f1a15a63c 里本地验证（报方法与证据），不在 M2a-5 走查判定内。

### 9.C 走查报告写法

- StarFill / FolderFill / SquareFill：正常判定（通过 / 失败 + Major/Minor），截不到记「未覆盖」
- 9.B 的 5 个：本轮「未覆盖」；CameraFill：N/A
- 9.A 之外的 §3 布局行照常判定（§3.A 的 Major 候选：连接页缺 88dp 应用图标、主按钮 64→46 高 / 14→12 圆角）

## 10. 工程师落地记录（M2a-5 提交，基线 `998439edb` → 本提交）

本节行号 = 本提交（M2a-5 视觉对齐提交）的 harmony-native 工作树行号，供 QA 走查（gtask_ec1b198001）对照；§3/§7/§8 的「998439edb 行号」是改动前基线，保留作历史。图标部分（§5/§6/§9）按 §9 裁定：只判 StarFill / FolderFill / SquareFill，工具状态行 4 个图标另列 gtask_5f1a15a63c，不进本次提交。

### 10.A 已落地（源码已对齐，走查按截图核对）

| 行 | 安卓期望 | 本提交鸿蒙位置 | 状态 |
|---|---|---|---|
| 3.0 全局颜色 | Theme.kt Palette / P（light+dark，石墨强调色） | theme/Theme.ets:42-99（light 从 :42，dark 从 :75；accent #45474E / #C6C8CE 在 :50 / :83） | 已换整表 |
| §3.A A1 页底色 | PairingView.kt:47 background | ConnectView.ets 根 Column `palette.bg`（Theme.ets:42/75） | 已对齐 |
| §3.A A2 应用图标 | :51-53 88dp、圆角 22 | ConnectView.ets:201-205 `Image app_icon 88×88 borderRadius(22) margin bottom 28` | 已补齐（原 Major 候选） |
| §3.A A3 主标题 | :56 sysFont(34,Bold) | ConnectView.ets:206-210 fontSize 34 Bold | 一致 |
| §3.A A4 副标题 | :58-61 IosFont.body + secondaryLabel | ConnectView.ets:211-213 17sp（body）textSecondary，文案改为安卓原文 "Your computer's agent, in your pocket." | 已对齐 |
| §3.A A5 图标→标题 28dp | :55 | ConnectView.ets:205 margin bottom 28 | 一致 |
| §3.A A6 主按钮 Scan QR code | :66 radius 14 / height 64 / body.semibold + qrcode.viewfinder；列 padding 24 | ConnectView.ets:253-268（64 高 / 14 圆角 / accent 底 / ScanQrCode 图标 20 / 17sp Medium），列 :280 left/right 24 | 已改齐（原 Major 候选） |
| §3.A A7 Paste a pairing link | :69-72 subheadline.medium（15）+ secondaryLabel，vertical 6 | ConnectView.ets:270-277 文字入口 → `showPaste=true`；对话框 `PasteDialog` :129-186（标题 + `alma://connect?…` 输入框 + Cancel/Connect，对应 :88-96 IosAlert 带 field）→ `applyPasted()` :115-126 → `AppState.addServerFromInput` | 已实现（明文 u= 直连；e2e=1 仍提示中继未实现，A3 另单） |
| §3.A A8 按钮组间距 | :63 spacedBy(12) | ConnectView.ets:220 `Column({ space: 12 })` | 已对齐 |
| §3.A A9 底部说明 | :74-77 footnote（13） tertiary，top 18 / bottom 24，居中 | ConnectView.ets:355-363 13sp textTertiary padding top 18 bottom 24，文案改为安卓原文 | 已对齐 |
| §3.A A10 关闭按钮 | :79-85 仅 onDone≠null 时显示 | 不适用：鸿蒙 ConnectView 是根页面门（无 onDone/模态呈现）；配对成功后直接进主界面 | N/A |
| §3.A A11 扫码页相机占位 | QRScannerView.kt:62 CameraFill | 不适用：鸿蒙走系统 ScanKit，无自绘取景页（同 §9.B） | N/A |
| §3.B B2 侧栏宽度 | ThreadsView.kt:2157 `maxWidth<820 → max(260, maxWidth*0.4)` 否则 340 | pages/Index.ets:117-124 `sidebarWidth()`（:122 公式），窗口宽由根 Stack onAreaChange 写入 windowW | 已对齐 |
| §3.B B3 卡片行内边距 | :1599-1600 卡片行 16 / 12（inCard=true 分支） | 不适用：鸿蒙侧栏为平铺行（安卓侧栏也走 inCard=false，:1847-1854 contentPadding start/end gutter、top/bottom 9）；Sidebar.ets:150-158 padding 16/9 | 结构一致（非卡片分支） |
| §3.B B4 gutter | Theme.kt:160 16dp | Sidebar.ets:360 头部左 16 | 已对齐 |
| §3.B B5 选中行 | :1847 `padding(horizontal=10)` + 圆角 12 + Sys.fill | Sidebar.ets:150-160 外侧 10 margin、16-10=6 内边距、borderRadius 12、selected 底 | 已对齐 |
| §3.B B6 排序控件图标 | ChatSort.kt:16-19 Sym 矢量 | Sidebar.ets:338-342 `Icon StarFill / ArrowUpDown` | 已消 Unicode |
| §3.B B7 星标行图标 | ThreadsView.kt:1989 Sym("StarFill") | Sidebar.ets:142 `Icon StarFill`（tint = Theme.star） | 已消 Unicode |
| §3.B B8 卡片圆角 26 | :1444/1597（inCard=true 项目分组卡） | 不适用：鸿蒙侧栏无项目分组卡容器（Sidebar.ets:316 是长按菜单/确认弹层，不是列表卡）；Theme.ets:113 `Radius.card=26` 已备 | N/A（结构差） |
| §3.C C1 用户气泡圆角 | MessageRow.kt:566 20dp | MessageItem.ets:295 borderRadius 20 | 已对齐 |
| §3.C C2 气泡内边距 | :567 15 / 10 | MessageItem.ets:293 left/right 15 top/bottom 10 | 已对齐 |
| §3.C C3 气泡左留白 | :512 Spacer 48dp | MessageItem.ets:300 `padding({ left: 48 })`（去掉原 maxWidth 86%） | 已对齐 |
| §3.C C4 消息 gutter | :502 gutter 16 | MessageItem.ets:347 根 padding left/right 16；ChatView.ets:964 消息 List left/right 16（原 compact 14 / 宽屏 24） | 已对齐 |
| §3.C C5 消息间距 | Theme.kt:161 messageGap 18 | ChatView.ets:903 `List({ space: 18 })`（原 14） | 已对齐 |
| §3.C C6 输入栏圆角 | ComposerBarLayout.kt:44 cardRadius 22 | ChatView.ets:714 TextArea borderRadius 22（原 20） | 已对齐 |
| §3.C C7 发送按钮图标 | ComposerView.kt:1849 arrow.up.bold | ChatView.ets:736-742 `Icon ArrowUpBold` 18 onAccent | 已消 Unicode（lucide ArrowUpBold 线宽 2.8，见 SymIcons 生成器） |
| §3.C C8 停止按钮图标 | :1849 stop.fill → SquareFill | ChatView.ets:724-730 `Icon SquareFill` 14 danger | 已消 Unicode |
| §3.C C9 输入框高度 | ComposerView.kt:1561 min 36dp、:1623 MultiLine(1,6) | ChatView.ets:716-717 `constraintSize minHeight 36 maxHeight 146 maxLines 6`（146 = 6×22 行高 + 14 上下 7dp；原 42/160/7） | 已对齐 |
| §3.C C10 占位文案 | :1573 "Message Alma"（无省略号） | ChatView.ets:709 placeholder `'Message Alma'`；字号仍 15sp（安卓 IosFont.message = body 17sp） | 文案已齐；字号差 Minor（全站正文字阶未整体迁移） |
| §3.C C11 顶栏标题 | TitleCapsule.kt:78 subheadline.semibold = 15sp SemiBold | ChatView.ets:627-630 fontSize 15 fontWeight 600（原 16 Bold） | 已对齐（胶囊容器/副标题 meta 行结构差另记，未改结构） |

### 10.B 仍存在的已知差异（不阻塞 M2a-5 提交）

1. C10/正文字号：鸿蒙全站正文 15sp，安卓 Type.kt body 17sp / message = body —— 需一次独立的字阶迁移（会动到全部页面），不在本次提交。
2. C11 容器：安卓顶栏是 TitleCapsule（胶囊 + 项目/模型 token 行），鸿蒙是「标题 + 副标题 + 模型 chip」平铺行 —— 结构差，留作后续单。
3. §3.B B1：鸿蒙断点只看宽度 ≥600vp（安卓还要 smallestScreenWidthDp ≥600），平板 674vp 走查不受影响。
4. A3 E2E 中继（`e2e=1` + `k=`）：`addServerFromInput` 仅提示未实现（AppState.ets `addServerFromInput`），RelayCrypto/RelayTunnel（安卓 ~4500 行）另单。
5. 工具状态行 4 个有孔图标（CircleCheckFill / CircleXFill / CircleAlertFill / HandFill）按 §9.B 另列 gtask_5f1a15a63c。
6. 主题里 `star`（#C9923A / #C99A4C，Status.star）仅 B7 星标用；其余 Status 色档（waiting / done / failed / merged）已入 Theme 但页面尚未全部改读。

