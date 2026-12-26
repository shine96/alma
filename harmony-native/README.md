# harmony-native — Alma 的 HarmonyOS 原生客户端

ArkTS / ArkUI（Stage 模型）实现的 Alma HarmonyOS 端，和 `android-native/`、`ios-native/` 并列。
一套代码同时支持 **phone / tablet / 2in1**，最低 **HarmonyOS 6.0（`compatibleSdkVersion: 6.0.0(20)`，API 20）**，
用 DevEco Studio 6.1.1（SDK API 24）构建。

```
harmony-native/
├── AppScope/                    bundleName=com.jiyu.alma, versionName=10.43 (698)（与安卓一致）
├── build-profile.json5          compatibleSdkVersion 6.0.0(20) / targetSdkVersion 6.1.1(24)
├── entry/
│   ├── build-profile.json5
│   └── src/main/
│       ├── module.json5         deviceTypes: phone, tablet, 2in1；alma:// 深链
│       ├── resources/
│       └── ets/
│           ├── entryability/EntryAbility.ets   窗口入口、深色模式跟随、alma://connect 深链
│           ├── pages/Index.ets                 根页面：配对门 → 响应式外壳（断点 600vp / 840vp）
│           ├── components/
│           │   ├── ConnectView.ets             连接电脑 / 保存的电脑 / 配对链接
│           │   ├── Sidebar.ets                 会话列表（项目分组、筛选、搜索、长按菜单）
│           │   ├── ChatView.ets                聊天页（消息、流式、输入框、模型/强度/菜单面板）
│           │   ├── MessageItem.ets             消息渲染（气泡、reasoning、工具卡、文件）
│           │   ├── MarkdownView.ets            Markdown 块与行内渲染、代码复制
│           │   ├── SettingsView.ets            设置（连接、外观、默认模型、关于）
│           │   └── TrashView.ets               最近删除（恢复 / 彻底删除）
│           ├── model/
│           │   ├── Models.ets                  线缆模型（ChatThread / ChatMessage / Part / ModelInfo …）
│           │   ├── ChatDelta.ets               DeltaAccumulator（流式增量）
│           │   └── ThreadLedger.ets            ThreadLedger（快照对账，对应 shared/lib/threadStateLedger.ts）
│           ├── service/
│           │   ├── Backend.ets                 DirectBackend（HTTP + WebSocket）
│           │   ├── AlmaApi.ets                 REST（threads / messages / models / settings / workspaces / trash）
│           │   └── ThreadSocket.ets            /ws/threads：事件、重连、generate_response / steer / stop
│           ├── state/
│           │   ├── AppState.ets                全局状态：电脑、连接、会话列表、事件路由
│           │   ├── ThreadModel.ets             单个会话：分页、流式、发送、重试/编辑/重新生成
│           │   └── ThreadGrouping.ets          侧边栏分组/筛选
│           ├── common/                         Json、Util、Markdown 解析
│           └── theme/Theme.ets                 亮 / 暗色 token
├── host-tests/                 宿主机单测（Node + esbuild，直接跑真实的 .ets 逻辑；@kit.* 用 stubs 替代）
└── hvigor/hvigor-config.json5
```

## 构建

```bash
export DEVECO_SDK_HOME="C:\\Program Files\\Huawei\\DevEco Studio\\sdk"
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:$PATH"
cd harmony-native
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" \
  assembleHap --mode module -p product=default -p module=entry@default --no-daemon
# 产物：entry/build/default/outputs/default/entry-default-unsigned.hap
```

DevEco 6.1.1 的 SDK 是 API 24，`compatibleSdkVersion` 仍是 `6.0.0(20)`：hvigor 接受这个组合，编译期做 API 20 兼容性检查。

### 宿主机单测（逻辑层）

`ThreadLedger` / `DeltaAccumulator` / `RowKeys` / `PairingLink` / 列表分组这些纯逻辑不依赖设备，
在 `host-tests/` 里用 Node（≥20）+ esbuild 直接运行**仓库里的 `.ets` 源码**（`@kit.*` 映射到 `host-tests/stubs/`）：

```bash
cd harmony-native/host-tests
npm install
npm test        # 等价于 node run.mjs：esbuild 打包 → node --test
```

当前 50 个用例全绿：ThreadLedger 快照合并 / tombstone / live-write 栅栏 / optimisticId / slotId / FetchRace / LiveOrder、
DeltaAccumulator（seq 乱序、streamEpoch、part_add/part_update/tool_*、reconcile 不回退）、RowKeys 发送身份、
PairingLink 明文/加密/非法链接、`normalizeServerUrl`、`listingWith` 列表增量、`threadFrom` / `modelFrom` / 分组筛选。

### 安装到真机

需要签名。自动签名材料（`~/.ohos/config/default_<项目>_<hash>.p7b/.cer/.p12`）是按 bundleName 签发的，
当前 `com.jiyu.alma` 还没有对应的 material，所以：

- 在 DevEco Studio 里打开 `harmony-native/`，File → Project Structure → Signing Configs 勾选
  **Automatically generate signature**（需登录华为账号），把生成的 `signingConfigs` 写进 `build-profile.json5`（或让 IDE 自动写），
  然后 `hvigorw assembleHap ...` 会直接产出已签名 HAP；
- 或者由 Owner 提供 `com.jiyu.alma` 的签名配置。

未签名 HAP 直接 `hdc install` 的报错（实测，设备 MLR-AL00 / HarmonyOS 7.0.0.130 / API 26）：

```
failed to install bundle. code:9568320 error: no signature file.
```

## 与安卓版的对齐情况（2026-12-26，M1 + P0 主流程）

口径：页面级对齐、功能可用，视觉细节不强求一致；三形态共享一套代码按断点适配。

### 已实现

| 能力 | Android 对应 | 说明 |
| --- | --- | --- |
| 直连后端（HTTP + WS `/ws/threads`） | `networking/Backend.kt` `DirectBackend` | 纯 HTTP/WS；支持地址或 `alma://connect?u=…` 深链（直连） |
| 多台电脑保存 / 切换 / 重连 / 移除 | `pairing/PairingStore`、`PairingView` | `preferences` 持久化；`/api/health` 探活、取电脑名与版本 |
| 会话列表 | `threads/ThreadsView`、`AlmaApi.threads` | ETag 304、`fields=list&delta=1` 增量（`ThreadListing.with` 同规则）、按 `updatedAt` 排序 |
| 项目分组 / 筛选 / 搜索 | `threads/ThreadGrouping` | 散会话 + 每个 workspace 一组；标题搜索 |
| 新建 / 重命名 / 移动项目 / 归档 / 删除 | `AppModel.renameThread / setThreadProject / setThreadStatus / deleteThread` | `skipUpdatedAt: true`；归档写 `metadata.gtdStatus` + `archivedFrom` |
| 最近删除（恢复 / 彻底删除） | `threads/RecentlyDeleted`、`/api/trash/threads` | 独立页面 |
| 打开会话分页 | `ThreadModel.load` / `loadEarlier` | 先 `tail=40`，向上翻 `before=<首条>&limit=100` |
| 快照对账（不丢消息） | `chat/ThreadLedger.kt`、`shared/lib/threadStateLedger.ts` | `markLiveWrite` / `addTombstone` / `requestedAt` 栅栏、optimistic/slot/depth 合并、`activePath` 排序 |
| 流式增量 | `chat/DeltaAccumulator.kt` | `text_append / text_done / part_add / part_update / tool_input_append / tool_output_set / tool_output_streaming / metadata_update`，seq 乱序缓冲、`streamEpoch` 隔离、reconcile 不回退 |
| 发送 / 停止 / 重新生成 / 编辑重发 / 中途 steer | `ThreadModel.send / stop / regenerate`、`ThreadSocket.generate` | 帧格式与安卓一致：`generate_response` / `steer_generation` / `stop_generation`，含 `tools:["__auto__"]`、`userMessageMetadata.sentAtTimeZone/optimisticId` |
| 乐观消息 + 服务端回声合并 | `ChatMessage.optimistic`、`ThreadLedger.merge` | optimisticId 作为行身份（postmortem/364 的 sendKey） |
| 事件处理 | `ThreadModel.apply`、`AppModel.handle` | `sync_connected/disconnected`、`generating_snapshot`、`thread_generating`、`generation_retry/completed/error/stopped`、`message_added/delta/updated/sync/streaming/deleted/rollback`、`thread_created/updated/deleted/workspace_set/messages_reloaded`、`title_generated`、`context_compaction_started/compacted`、`settings_changed`、`providers_changed`、`workspace_*` |
| 模型选择 / 推理强度 / Fast 字段 | `chat/ModelPickerView`、`ModelInfo` | 从 `/api/models` 解析 name / reasoning / vision / reasoningLevels / serviceTiers；`PUT /api/threads/:id` 落库；可设默认模型 `PUT /api/settings` |
| 渲染 | `chat/MessageRow.kt`、`markdown/*` | 用户气泡、assistant 多 part、reasoning 折叠（耗时/流式展开）、工具卡（状态/输入/输出/流式 stdout，剥离 `[alma compacted …]` 标记）、文件/图片、Markdown（标题/段落/列表/引用/分隔线/围栏代码+Copy/行内 code/bold/italic/link） |
| 设置 | `settings/SettingsView` | 电脑信息/重连/断开、保存的电脑、添加电脑、外观（系统/浅/深）、默认模型、关于 |
| 响应式三形态 | `design/BreakpointSystem`、`SplitSidebar` | <600vp 单栏（列表↔聊天栈式切换）；600–840vp 双栏窄侧栏；≥840vp 双栏宽侧栏；2in1 窗口缩放实时切 |
| 深色模式 | `design/Theme` | 跟随系统 `colorMode`，可手动覆盖；token 见 `theme/Theme.ets` |
| 图标与视觉对齐（M2a-5） | `design/SymIcons.kt`、`design/Theme.kt` | 206 符号矢量图标（`theme/SymIcons.ets` + `components/Icon.ets`，24 视口 / 1.55 线宽 / 整体 transform 缩放）；石墨调色板明暗两套与 Radius/Space token 对齐安卓；逐项对照见 `harmonyos/icon-layout-parity-checklist.md` |
| 工具状态行 | `chat/MessageRow.kt` ToolStatusLine / ToolLine | `common/ToolStatus.ets`：CircleXFill Failed / CircleCheckFill Done / CircleAlertFill Timed out·Exit N·Killed by S / HandFill Waiting for approval / Clock Running / spinner；时长 345 ms / 1.2 s |
| 键鼠（2in1 / 硬件键盘） | `chat/ComposerView.kt` onPreviewKeyEvent、会话跳转面板 | 硬件键盘 Enter 发送（Shift/Ctrl/Alt+Enter 换行，软键盘 Enter 仍换行）；Esc 关闭弹层 / 取消编辑；Ctrl+K（⌘K）打开会话跳转面板 |

### 尚未移植（按里程碑归入后续 / backlog）

- **Relay E2E 隧道**（`relay/RelayCrypto` AES-256-GCM + P-256 ECDH + HKDF、`RelayTunnel` 多路复用、`LanDirect`、`RtcLink`）：目前 `alma://connect?...&e2e=1` 会明确提示不支持并指引填直连地址。这是与安卓远程配对的最大缺口。
- **附件与语音**：相册/拍照选图上传（`POST /api/attachments/image` 的接口已留 `AlmaApi.uploadImage`，UI 选择器未接）、`data:` 内嵌图片解码、语音消息录制/播放/转写、ASR / dictation polish。
- **聊天长尾**：提问卡/审批卡（handoff user-questions / tool-approvals）、子代理视图与实时子代理、消息版本切换、reaction、@ 引用选择（refs/search）、slash 命令与插件命令、Prompt 优化、定时发送、队列、压缩 UI、上下文用量环、语音胶囊、复制/分享/置顶、视频导出、圣诞/彩蛋、Lead 嵌套与折叠、标签（thread-labels）、GTD 全量视图、归档页、按项目手工排序/置顶。
- **Agents / Artifacts / 终端 / 屏幕镜像 / 浏览器 / 设备控制 / Simulator / Personal / Bots / Boards / Legion / Herdr / Swarm / 游戏 / Widget / Live Updates** 等 Android 端 P1/P2 页面全部未移植。
- **设置里的电脑端配置**：Providers / Coding Agents / Voice input / Features / App icon / Desktop update / Notifications / MCP / Skills 管理页。
- **系统集成**：推送（Push）、分享接收（ShareTarget）、快捷方式、通知、后台保活、前景服务、应用内更新。
- **渲染长尾**：表格、Mermaid、LaTeX、外链点击、代码高亮配色。
- **测试**：逻辑层已有 91 个宿主机等价用例（`host-tests/`，含视觉/布局源码守卫与工具状态派生）；Hypium 设备端测试未做，页面走查由 QA 真机完成。

## 验证记录

- 2026-12-26：`hvigorw assembleHap` 通过（BUILD SUCCESSFUL，HAP 约 1.0 MB，仅剩 "Function may throw exceptions" 类告警）。
- 2026-12-26：`host-tests` 50/50 通过。单测在编写过程中抓到并修掉 2 个真实 bug：`ThreadListing.with` 把 `rows` 的 `[index, thread]` 元组当对象解析导致列表增量永不生效；`buildSections` 在「仅 Chats」筛选下仍混入项目会话。
- 2026-12-26：真机 `hdc list targets` → MLR-AL00（HarmonyOS 7.0.0.130，API 26）。未签名 HAP 安装报 `code:9568320 error: no signature file`，停在签名一步；`com.jiyu.alma` 需要 DevEco 自动签名材料（或在真机上走一次 IDE 自动签名）。
- 2026-12-26（M1 + P0 首轮真机，平板 MLR-AL00 / API 26）：signed HAP 实机走查通过连接/会话列表/流式聊天/设置；修掉 QA-BUG-001…007（WS Origin、ArkUI rev 依赖、顶层数组解析、排序 key、乐观气泡 id、媒体查询、键盘避让）。
- 2026-12-26（M2a-5 视觉对齐，1e76165cf）：`host-tests` 80/80；`assembleHap` BUILD SUCCESSFUL（含 SignHap，versionCode 700）。
- 2026-12-26（工具状态行图标，e3e7470be）：`host-tests` 91/91；`assembleHap` BUILD SUCCESSFUL（versionCode 701）。偶奇填充本地栅格验证见 software-engineer 工作目录 `harmony-icons/fill-verification.md`（30 个 kind=2 填充符号 29 个 even-odd == non-zero，仅未使用的 SparklesRectangleStack 不同）。
- 2026-12-26（M3 键鼠 / 断点）：硬件键盘 Enter 发送、Esc 关闭弹层、Ctrl+K 跳转面板；断点 <600vp 单栏 / 600–840vp 双栏 / ≥840vp 宽侧栏，2in1 窗口缩放由根 Stack onAreaChange 实时切换，侧栏宽 = `w<820 ? max(260, w*0.4) : 340`。
- 形态覆盖现状（2026-12-26）：**平板真机 = 唯一验收设备**（Owner 口径）；手机真机待 Owner 接入；2in1「后续再说」暂缓验证。未在模拟器上取验收结论。
