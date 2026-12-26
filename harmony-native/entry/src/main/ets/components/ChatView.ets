// The conversation screen: header (title, model chip, menu), the message
// list with live streaming, error / retry banners, the composer, and the
// sheets for model / reasoning effort / rename / project / delete.

import { pasteboard } from '@kit.BasicServicesKit';
import { displayTitle } from '../common/Util';
import {
  ChatMessage, ChatThread, ModelInfo, PartKind, Role, hasVisibleText
} from '../model/Models';
import { AppState } from '../state/AppState';
import { ThreadModel } from '../state/ThreadModel';
import { ProjectChoice, projectChoices } from '../state/ThreadGrouping';
import { isDarkNow, paletteFor } from '../theme/Theme';
import { Icon } from './Icon';
import { MessageItem } from './MessageItem';

@Component
export struct ChatView {
  onBack: () => void = () => {};
  compact: boolean = false;
  @StorageLink('almaRev') @Watch('onRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  @State inputText: string = '';
  @State sheet: string = '';
  @State renameText: string = '';
  @State editingId: string = '';
  @State followBottom: boolean = true;
  @State lastCount: number = -1;
  private scroller: Scroller = new Scroller();

  // QA-BUG-002: ArkUI V1 only re-renders the element that actually read a
  // state variable during build. AppState is a plain singleton, so every
  // render-time read goes through `s()` / these accessors, which read `rev`
  // (@StorageLink('almaRev'), bumped by AppState.bump()). Reading rev in the
  // same expression registers that element as a dependent of almaRev, so a
  // bump() re-runs it and the fresh AppState values are rendered.
  private touch(): number {
    return this.rev;
  }

  private s(): AppState {
    this.touch();
    return AppState.I;
  }

  private connState(): string {
    this.touch();
    return AppState.I.connState;
  }

  private model(): ThreadModel | null {
    this.touch();
    return AppState.I.current;
  }

  private msgs(): ChatMessage[] {
    const m = this.model();
    return m !== null ? m.messages : [];
  }

  private keys(): string[] {
    const m = this.model();
    return m !== null ? m.keys() : [];
  }

  private headItems(): number {
    const m = this.model();
    if (m === null) {
      return 0;
    }
    return (m.hasEarlier ? 1 : 0) + (m.loadingEarlier ? 1 : 0);
  }

  private listCount(): number {
    return this.headItems() + this.msgs().length + 1;
  }

  private thread(): ChatThread | null {
    const m = this.model();
    if (m === null) {
      return null;
    }
    if (m.thread !== null) {
      return m.thread;
    }
    return AppState.I.threadById(m.threadId);
  }

  private titleText(): string {
    const t = this.thread();
    return t !== null ? displayTitle(t.title) : 'New chat';
  }

  private selectedModelId(): string | null {
    const t = this.thread();
    const m = this.model();
    if (m !== null && m.isDraft && m.draftModel !== null && m.draftModel.length > 0) {
      return m.draftModel;
    }
    if (t !== null && t.model !== null && t.model.length > 0) {
      return t.model;
    }
    return AppState.I.defaultModel();
  }

  private selectedModel(): ModelInfo | null {
    this.touch();
    return AppState.I.modelById(this.selectedModelId());
  }

  private modelLabel(): string {
    const info = this.selectedModel();
    if (info !== null) {
      return info.name;
    }
    const id = this.selectedModelId();
    if (id !== null && id.length > 0) {
      const i = id.indexOf(':');
      return i >= 0 ? id.substring(i + 1) : id;
    }
    return 'Model';
  }

  private socketLive(): boolean {
    this.touch();
    const s = AppState.I;
    return s.connState === 'online' && s.socketConnected;
  }

  onRev(): void {
    const m = this.model();
    if (m === null) {
      return;
    }
    if (m.threadId !== this.lastThreadKey) {
      this.lastThreadKey = m.threadId;
      this.followBottom = true;
      this.lastCount = m.messages.length;
      setTimeout(() => this.scrollToBottom(), 30);
      return;
    }
    const count = m.messages.length;
    const grew = count !== this.lastCount;
    this.lastCount = count;
    if (this.followBottom && (grew || m.isGenerating)) {
      setTimeout(() => this.scrollToBottom(), 0);
    }
  }

  private lastThreadKey: string = '';

  private scrollToBottom(): void {
    const m = this.model();
    if (m === null || m.messages.length === 0) {
      return;
    }
    try {
      this.scroller.scrollToIndex(this.listCount() - 1, false, ScrollAlign.END);
    } catch (err) {
      // list not laid out yet
    }
  }

  // ------------------------------------------------------------------ actions

  private async doSend(): Promise<void> {
    const m = this.model();
    if (m === null) {
      return;
    }
    const text = this.inputText.trim();
    if (text.length === 0) {
      return;
    }
    const editing = this.editingId;
    this.inputText = '';
    this.editingId = '';
    this.followBottom = true;
    if (editing.length > 0) {
      await m.send(text, { replaceMessageId: editing });
    } else {
      await m.send(text);
    }
  }

  private async doStop(): Promise<void> {
    const m = this.model();
    if (m !== null) {
      await m.stop();
    }
  }

  private async doRegenerate(): Promise<void> {
    const m = this.model();
    if (m !== null && !m.isGenerating) {
      this.followBottom = true;
      await m.regenerate();
    }
  }

  private editLast(): void {
    const m = this.model();
    if (m === null) {
      return;
    }
    const list = m.messages;
    for (let i = list.length - 1; i >= 0; i--) {
      if (list[i].role === Role.User) {
        let text = '';
        for (let k = 0; k < list[i].parts.length; k++) {
          if (list[i].parts[k].kind === PartKind.Text) {
            text += list[i].parts[k].text;
          }
        }
        this.inputText = text;
        this.editingId = list[i].id;
        AppState.I.bump();
        return;
      }
    }
  }

  private copyLastReply(): void {
    const m = this.model();
    if (m === null) {
      return;
    }
    const list = m.messages;
    for (let i = list.length - 1; i >= 0; i--) {
      if (list[i].role === Role.Assistant) {
        let text = '';
        for (let k = 0; k < list[i].parts.length; k++) {
          if (list[i].parts[k].kind === PartKind.Text) {
            text += list[i].parts[k].text;
          }
        }
        try {
          const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
          pasteboard.getSystemPasteboard().setData(data).catch((_e: Object) => {});
        } catch (err) {
          // clipboard unavailable
        }
        AppState.I.showToast('Copied');
        return;
      }
    }
  }

  private closeSheet(): void {
    this.sheet = '';
  }

  // ------------------------------------------------------------------ model / effort

  private chooseModel(m: ModelInfo): void {
    const cur = this.model();
    if (cur === null) {
      return;
    }
    if (cur.isDraft) {
      cur.applyModel(m.id);
      const effort = m.reasoning && m.reasoningLevels.length > 0 ? m.reasoningLevels[0] : null;
      cur.applyEffort(effort);
      AppState.I.bump();
    } else {
      const effort = m.reasoning ? (cur.reasoningEffort !== null ? cur.reasoningEffort : (m.reasoningLevels.length > 0 ? m.reasoningLevels[0] : null)) : null;
      AppState.I.setThreadModel(cur.threadId, m.id, effort);
    }
    if (m.reasoning && m.reasoningLevels.length > 0) {
      this.sheet = 'effort';
    } else {
      this.sheet = '';
    }
  }

  private chooseEffort(level: string | null): void {
    const cur = this.model();
    if (cur === null) {
      return;
    }
    const id = this.selectedModelId();
    if (cur.isDraft) {
      cur.applyEffort(level);
      AppState.I.bump();
    } else if (id !== null) {
      AppState.I.setThreadModel(cur.threadId, id, level);
    }
    this.sheet = '';
  }

  // ------------------------------------------------------------------ builders

  @Builder
  SheetHeader(title: string) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(paletteFor(isDarkNow()).text)
        .layoutWeight(1)
      Text('Done')
        .fontSize(15)
        .fontColor(paletteFor(isDarkNow()).accent)
        .padding({ left: 12, top: 6, bottom: 6 })
        .onClick(() => this.closeSheet())
    }
    .width('100%')
    .padding({ left: 18, right: 14, top: 16, bottom: 10 })
  }

  @Builder
  ModelSheet() {
    Column() {
      this.SheetHeader('Model')
      List() {
        ForEach(this.s().models, (m: ModelInfo) => {
          ListItem() {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(m.name)
                  .fontSize(15)
                  .fontColor(paletteFor(isDarkNow()).text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(m.providerName)
                  .fontSize(11.5)
                  .fontColor(paletteFor(isDarkNow()).textTertiary)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              if (m.reasoning) {
                Text('reasoning')
                  .fontSize(10.5)
                  .fontColor(paletteFor(isDarkNow()).textSecondary)
                  .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
              }
              if (m.vision) {
                Text('vision')
                  .fontSize(10.5)
                  .fontColor(paletteFor(isDarkNow()).textSecondary)
                  .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
              }
              if (this.selectedModelId() === m.id) {
                Icon({ name: 'Check', iconSize: 15, tint: paletteFor(isDarkNow()).accent })
              }
            }
            .width('100%')
            .padding({ left: 18, right: 18, top: 10, bottom: 10 })
            .onClick(() => this.chooseModel(m))
          }
        }, (m: ModelInfo) => m.id)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)

      if (this.s().models.length === 0) {
        Text('No models yet. Add a provider on your computer first.')
          .fontSize(13)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
          .padding(20)
      }

      if (this.selectedModelId() !== null && this.s().settings.defaultModel !== this.selectedModelId()) {
        Divider().color(paletteFor(isDarkNow()).border)
        Text('Set ' + this.modelLabel() + ' as default for new chats')
          .fontSize(13.5)
          .fontColor(paletteFor(isDarkNow()).accent)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 13, bottom: 13 })
          .onClick(() => {
            const id = this.selectedModelId();
            if (id !== null) {
              AppState.I.setDefaultModel(id);
            }
          })
      }
    }
    .width('100%')
    .height('72%')
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .borderRadius({ topLeft: 18, topRight: 18 })
    .onClick(() => {
    })
  }

  @Builder
  EffortSheet() {
    Column() {
      this.SheetHeader('Reasoning effort')
      ForEach(this.effortOptions(), (opt: string) => {
        Row() {
          Text(opt === '' ? 'Default' : opt)
            .fontSize(15)
            .fontColor(paletteFor(isDarkNow()).text)
            .layoutWeight(1)
          if (this.currentEffort() === opt || (this.currentEffort() === null && opt === '')) {
            Icon({ name: 'Check', iconSize: 15, tint: paletteFor(isDarkNow()).accent })
          }
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 13, bottom: 13 })
        .onClick(() => this.chooseEffort(opt === '' ? null : opt))
      }, (opt: string) => opt)
    }
    .width('100%')
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .borderRadius({ topLeft: 18, topRight: 18 })
    .padding({ bottom: 14 })
    .onClick(() => {
    })
  }

  private effortOptions(): string[] {
    const info = this.selectedModel();
    const out: string[] = [''];
    if (info !== null) {
      for (let i = 0; i < info.reasoningLevels.length; i++) {
        out.push(info.reasoningLevels[i]);
      }
    }
    return out;
  }

  private currentEffort(): string | null {
    const m = this.model();
    return m !== null ? m.reasoningEffort : null;
  }

  private canManageThread(): boolean {
    const t = this.thread();
    return t !== null && !t.id.startsWith('draft-');
  }

  private threadArchived(): boolean {
    const t = this.thread();
    return t !== null && t.isArchived;
  }

  @Builder
  MenuSheet() {
    Column() {
      this.SheetHeader(this.titleText())
      this.SheetRow('Rename', false, () => {
        this.renameText = this.titleText();
        this.sheet = 'rename';
      })
      Divider().color(paletteFor(isDarkNow()).border).margin({ left: 18, right: 18 })
      this.SheetRow('Move to project', false, () => {
        this.sheet = 'project';
      })
      Divider().color(paletteFor(isDarkNow()).border).margin({ left: 18, right: 18 })
      if (this.canManageThread()) {
        this.SheetRow(this.threadArchived() ? 'Unarchive' : 'Archive', false, () => {
          const t = this.thread();
          this.closeSheet();
          if (t !== null) {
            AppState.I.setThreadStatus(t.id, t.isArchived ? 'inbox' : 'archived');
          }
        })
        Divider().color(paletteFor(isDarkNow()).border).margin({ left: 18, right: 18 })
        this.SheetRow('Delete', true, () => {
          const t = this.thread();
          this.closeSheet();
          if (t !== null) {
            AppState.I.deleteThread(t.id);
            if (this.compact) {
              this.onBack();
            }
          }
        })
        Divider().color(paletteFor(isDarkNow()).border).margin({ left: 18, right: 18 })
      }
      this.SheetRow('Cancel', false, () => this.closeSheet())
    }
    .width('100%')
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .borderRadius({ topLeft: 18, topRight: 18 })
    .padding({ bottom: 14 })
    .onClick(() => {
    })
  }

  @Builder
  SheetRow(label: string, danger: boolean, action: () => void) {
    Text(label)
      .fontSize(15.5)
      .fontColor(danger ? paletteFor(isDarkNow()).danger : paletteFor(isDarkNow()).text)
      .width('100%')
      .textAlign(TextAlign.Center)
      .padding({ top: 14, bottom: 14 })
      .onClick(action)
  }

  @Builder
  RenameSheet() {
    Column() {
      this.SheetHeader('Rename chat')
      TextInput({ text: this.renameText, placeholder: 'Chat title' })
        .fontSize(15)
        .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
        .fontColor(paletteFor(isDarkNow()).text)
        .margin({ left: 18, right: 18, bottom: 10 })
        .onChange((v: string) => {
          this.renameText = v;
        })
      Row() {
        Text('Cancel')
          .fontSize(15)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .padding(14)
          .onClick(() => this.closeSheet())
        Text('Save')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(paletteFor(isDarkNow()).accent)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .padding(14)
          .onClick(() => {
            const cur = this.model();
            if (cur !== null) {
              const id = cur.threadId;
              const name = this.renameText;
              cur.applyTitle(name);
              if (cur.isDraft) {
                AppState.I.bump();
              } else {
                AppState.I.renameThread(id, name);
              }
            }
            this.closeSheet();
          })
      }
    }
    .width('100%')
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .borderRadius({ topLeft: 18, topRight: 18 })
    .padding({ bottom: 12 })
    .onClick(() => {
    })
  }

  @Builder
  ProjectSheet() {
    Column() {
      this.SheetHeader('Move to project')
      List() {
        ForEach(projectChoices(this.s().workspaces), (c: ProjectChoice) => {
          ListItem() {
            Row() {
              Text(c.label)
                .fontSize(15)
                .fontColor(paletteFor(isDarkNow()).text)
                .layoutWeight(1)
              if (this.thread() !== null && (this.thread() as ChatThread).workspaceId === c.id) {
                Icon({ name: 'Check', iconSize: 15, tint: paletteFor(isDarkNow()).accent })
              }
            }
            .width('100%')
            .padding({ left: 18, right: 18, top: 13, bottom: 13 })
            .onClick(() => {
              const cur = this.model();
              if (cur !== null) {
                if (cur.isDraft) {
                  cur.applyProject(c.id);
                  AppState.I.bump();
                } else {
                  AppState.I.setThreadProject(cur.threadId, c.id);
                }
              }
              this.closeSheet();
            })
          }
        }, (c: ProjectChoice) => c.id ?? 'none')
      }
      .width('100%')
      .constraintSize({ maxHeight: 360 })
    }
    .width('100%')
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .borderRadius({ topLeft: 18, topRight: 18 })
    .padding({ bottom: 12 })
    .onClick(() => {
    })
  }

  @Builder
  SheetOverlay() {
    Column() {
      if (this.sheet === 'model') {
        this.ModelSheet()
      } else if (this.sheet === 'effort') {
        this.EffortSheet()
      } else if (this.sheet === 'menu') {
        this.MenuSheet()
      } else if (this.sheet === 'rename') {
        this.RenameSheet()
      } else if (this.sheet === 'project') {
        this.ProjectSheet()
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.End)
    .backgroundColor(paletteFor(isDarkNow()).overlay)
    .onClick(() => this.closeSheet())
  }

  @Builder
  Header() {
    Row({ space: 8 }) {
      if (this.compact) {
        Icon({ name: 'ChevronLeft', iconSize: 25, tint: paletteFor(isDarkNow()).text })
          .padding({ left: 10, right: 6 })
          .onClick(() => this.onBack())
      }
      Column({ space: 1 }) {
        Text(this.titleText())
          .fontSize(15)
          .fontWeight(600)
          .fontColor(paletteFor(isDarkNow()).text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitle())
          .fontSize(11.5)
          .fontColor(paletteFor(isDarkNow()).textTertiary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 4 }) {
        Text(this.modelLabel())
          .fontSize(12.5)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 150 })
        Icon({ name: 'ChevronDown', iconSize: 8, tint: paletteFor(isDarkNow()).textTertiary })
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
      .borderRadius(15)
      .onClick(() => {
        this.sheet = 'model';
      })

      Icon({ name: 'Ellipsis', iconSize: 18, tint: paletteFor(isDarkNow()).textSecondary })
        .padding({ left: 8, right: 10 })
        .onClick(() => {
          this.sheet = 'menu';
        })
    }
    .width('100%')
    .padding({ left: this.compact ? 0 : 8, right: 4, top: 8, bottom: 8 })
    .backgroundColor(paletteFor(isDarkNow()).bg)
  }

  private subtitle(): string {
    const m = this.model();
    const s = AppState.I;
    if (m !== null && m.isGenerating) {
      return 'Replying…';
    }
    if (!s.socketConnected) {
      return s.connState === 'online' ? 'Reconnecting…' : 'Offline';
    }
    const t = this.thread();
    if (t !== null) {
      for (let i = 0; i < s.workspaces.length; i++) {
        if (s.workspaces[i].id === t.workspaceId) {
          return 'Project · ' + s.workspaces[i].displayName;
        }
      }
    }
    return 'Live';
  }

  @Builder
  Composer() {
    Column({ space: 6 }) {
      if (this.editingId.length > 0) {
        Row({ space: 8 }) {
          Text('Editing message')
            .fontSize(12)
            .fontColor(paletteFor(isDarkNow()).accent)
          Blank()
          Text('Cancel')
            .fontSize(12)
            .fontColor(paletteFor(isDarkNow()).textSecondary)
            .onClick(() => {
              this.editingId = '';
              this.inputText = '';
              AppState.I.bump();
            })
        }
        .width('100%')
        .padding({ left: 6, right: 6 })
      }
      Row({ space: 8 }) {
        TextArea({ text: this.inputText, placeholder: 'Message Alma' })
          // ComposerView.kt:1574: the field and its placeholder set IosFont.message (body 17sp).
          .fontSize(17)
          .fontColor(paletteFor(isDarkNow()).text)
          .placeholderColor(paletteFor(isDarkNow()).textTertiary)
          .backgroundColor(paletteFor(isDarkNow()).inputBg)
          .borderRadius(22)
          .border({ width: 1, color: paletteFor(isDarkNow()).border })
          .constraintSize({ minHeight: 36, maxHeight: 146 })
          .maxLines(6)
          .layoutWeight(1)
          .onChange((v: string) => {
            this.inputText = v;
          })
          // ComposerView.kt:1608-1630 (onPreviewKeyEvent): a physical keyboard's
          // Return sends the message; Shift / Ctrl / Alt + Return breaks the line.
          // The soft keyboard's Return keeps its default (newline here): IMEs
          // send Enter as a key event too, so keySource must be Keyboard.
          .onKeyPreIme((e: KeyEvent): boolean => {
            if (e.type !== KeyType.Down) {
              return false;
            }
            if (e.keyCode !== 2054 && e.keyCode !== 2119) {
              return false;
            }
            if (e.keySource !== KeySource.Keyboard) {
              return false;
            }
            let mod = false;
            if (e.getModifierKeyState !== undefined) {
              mod = e.getModifierKeyState(['Shift']) || e.getModifierKeyState(['Ctrl']) || e.getModifierKeyState(['Alt']);
            }
            if (mod) {
              return false;
            }
            this.doSend();
            return true;
          })

        if (this.isGenerating()) {
          Stack({ alignContent: Alignment.Center }) {
            Icon({ name: 'SquareFill', iconSize: 15, tint: paletteFor(isDarkNow()).danger })
          }
          .width(42)
          .height(42)
          .backgroundColor(paletteFor(isDarkNow()).dangerSoft)
          .borderRadius(21)
            .onClick(() => {
              this.doStop();
            })
        }

        Stack({ alignContent: Alignment.Center }) {
          Icon({ name: 'ArrowUpBold', iconSize: 15, tint: paletteFor(isDarkNow()).onAccent })
        }
        .width(42)
        .height(42)
        .backgroundColor(this.inputText.trim().length > 0 ? paletteFor(isDarkNow()).accent : paletteFor(isDarkNow()).textTertiary)
        .borderRadius(21)
          .opacity(this.inputText.trim().length > 0 ? 1 : 0.5)
          .onClick(() => {
            this.doSend();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: this.compact ? 10 : 14 })
    .backgroundColor(paletteFor(isDarkNow()).bg)
  }

  private isGenerating(): boolean {
    const m = this.model();
    return m !== null && m.isGenerating;
  }

  private replyStatusText(): string {
    const m = this.model();
    if (m !== null && m.retryNote !== null && m.retryNote.length > 0) {
      return m.retryNote;
    }
    return 'Alma is replying…';
  }

  @Builder
  TailActions() {
    Column({ space: 6 }) {
      if (this.isGenerating()) {
        Row({ space: 8 }) {
          LoadingProgress().width(16).height(16).color(paletteFor(isDarkNow()).accent)
          Text(this.replyStatusText())
            .fontSize(12.5)
            .fontColor(paletteFor(isDarkNow()).textSecondary)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.msgs().length > 0) {
        Row({ space: 18 }) {
          if (this.lastIsAssistant()) {
            Text('Copy')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
              .onClick(() => this.copyLastReply())
            Text('Regenerate')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
              .onClick(() => {
                this.doRegenerate();
              })
          } else if (this.lastIsUser()) {
            Text('Edit')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
              .onClick(() => this.editLast())
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 2, bottom: 6 })
      }
    }
    .width('100%')
  }

  private lastIsAssistant(): boolean {
    const list = this.msgs();
    return list.length > 0 && list[list.length - 1].role === Role.Assistant && hasVisibleText(list[list.length - 1]);
  }

  private lastIsUser(): boolean {
    const list = this.msgs();
    return list.length > 0 && list[list.length - 1].role === Role.User && !this.isGenerating();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.Header()
        Divider().color(paletteFor(isDarkNow()).border)

        // A6: connection state is always visible over the chat — reconnecting or
        // offline keeps the messages already loaded on screen (never a blank page).
        // A6-3 (parity spec §六): the note carries a Reconnect entry (android
        // RootView.kt:268-291 — tapping it retries at once); it disappears by
        // itself once the socket is back (sync_connected bumps rev).
        if (!this.socketLive()) {
          Row({ space: 8 }) {
            LoadingProgress().width(14).height(14).color(paletteFor(isDarkNow()).warn)
            Text(this.connState() === 'online' ? 'Reconnecting to your computer…' : 'Offline — showing the messages already loaded')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).warn)
              .layoutWeight(1)
            Text('Reconnect')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).accent)
              .onClick(() => {
                AppState.I.retryConnection();
              })
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 6, bottom: 6 })
          .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
        }

        if (this.model() === null) {
          Column() {
            Text('Pick a chat on the left, or start a new one.')
              .fontSize(14)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          // Messages
          Column() {
            if (this.model() !== null && this.model()!.loading && this.msgs().length === 0) {
              Column({ space: 10 }) {
                LoadingProgress().width(28).height(28).color(paletteFor(isDarkNow()).accent)
                Text('Loading conversation…')
                  .fontSize(13)
                  .fontColor(paletteFor(isDarkNow()).textTertiary)
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
            } else if (this.model() !== null && this.model()!.loadError !== null && this.msgs().length === 0) {
              Column({ space: 10 }) {
                Text(this.model()!.loadError as string)
                  .fontSize(14)
                  .fontColor(paletteFor(isDarkNow()).textSecondary)
                  .textAlign(TextAlign.Center)
                Text('Retry')
                  .fontSize(14)
                  .fontColor(paletteFor(isDarkNow()).accent)
                  .onClick(() => {
                    this.model()?.load();
                  })
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
            } else if (this.msgs().length === 0) {
              Column({ space: 8 }) {
                Text('Alma')
                  .fontSize(26)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(paletteFor(isDarkNow()).text)
                Text('Ask anything. Your computer does the work.')
                  .fontSize(14)
                  .fontColor(paletteFor(isDarkNow()).textSecondary)
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
            } else {
              List({ space: 18, scroller: this.scroller }) {
                if (this.headItems() > 0) {
                  ListItem() {
                    Row({ space: 8 }) {
                      if (this.model() !== null && this.model()!.loadingEarlier) {
                        LoadingProgress().width(16).height(16).color(paletteFor(isDarkNow()).accent)
                      }
                      Text(this.model() !== null && this.model()!.loadingEarlier ? 'Loading earlier messages…' : 'Load earlier messages')
                        .fontSize(12.5)
                        .fontColor(paletteFor(isDarkNow()).textTertiary)
                    }
                    .width('100%')
                    .justifyContent(FlexAlign.Center)
                    .padding({ top: 4, bottom: 4 })
                    .onClick(() => {
                      this.model()?.loadEarlier();
                    })
                  }
                }
                ForEach(this.keys(), (key: string, index: number) => {
                  ListItem() {
                    Column({ space: 4 }) {
                      MessageItem({ message: this.msgs()[index] })
                      if (this.model() !== null && this.model()!.isFailed(this.msgs()[index].id)) {
                        Row({ space: 12 }) {
                          Text('Not sent')
                            .fontSize(12)
                            .fontColor(paletteFor(isDarkNow()).danger)
                          Text('Retry')
                            .fontSize(12.5)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(paletteFor(isDarkNow()).accent)
                            .onClick(() => {
                              const m = this.model();
                              if (m !== null) {
                                m.retrySend(this.msgs()[index].id);
                              }
                            })
                          Text('Undo')
                            .fontSize(12.5)
                            .fontColor(paletteFor(isDarkNow()).textSecondary)
                            .onClick(() => {
                              const m = this.model();
                              if (m !== null) {
                                m.undoFailed(this.msgs()[index].id);
                              }
                            })
                        }
                        .width('100%')
                        .justifyContent(FlexAlign.End)
                        .padding({ right: 4 })
                      }
                    }
                  }
                }, (key: string) => key)
                ListItem() {
                  this.TailActions()
                }
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: 16, right: 16, top: 10 })
              .scrollBar(BarState.Auto)
              .edgeEffect(EdgeEffect.Spring)
              .onScrollIndex((start: number, end: number) => {
                this.followBottom = end >= this.listCount() - 2;
              })
              .onReachStart(() => {
                if (this.msgs().length > 10 && this.model() !== null && this.model()!.hasEarlier && !this.model()!.loadingEarlier) {
                  this.model()?.loadEarlier();
                }
              })
            }
          }
          .width('100%')
          .layoutWeight(1)

          // Banners
          if (this.model() !== null && this.model()!.lastError !== null) {
            Row({ space: 8 }) {
              Text(this.model()!.lastError as string)
                .fontSize(12.5)
                .fontColor(paletteFor(isDarkNow()).danger)
                .layoutWeight(1)
              Text('Dismiss')
                .fontSize(12.5)
                .fontColor(paletteFor(isDarkNow()).textSecondary)
                .onClick(() => {
                  const m = this.model();
                  if (m !== null) {
                    m.lastError = null;
                    AppState.I.bump();
                  }
                })
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(paletteFor(isDarkNow()).dangerSoft)
          }

          if (this.model() !== null && this.model()!.retryNote !== null && !this.model()!.isGenerating) {
            Text(this.model()!.retryNote as string)
              .fontSize(12)
              .fontColor(paletteFor(isDarkNow()).warn)
              .padding({ top: 4, bottom: 4 })
          }

          this.Composer()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(paletteFor(isDarkNow()).bg)

      if (this.sheet.length > 0) {
        this.SheetOverlay()
      }
    }
    .width('100%')
    .height('100%')
    // Hardware keyboard Esc: closes the open sheet, or leaves message editing
    // (ComposerView.kt:1613-1621: Esc cancels the reply / closes the trigger).
    .onKeyEvent((e: KeyEvent) => {
      if (e.type !== KeyType.Down || e.keyCode !== 2070) {
        return;
      }
      if (this.sheet.length > 0) {
        this.closeSheet();
        e.stopPropagation();
      } else if (this.editingId.length > 0) {
        this.editingId = '';
        this.inputText = '';
        AppState.I.bump();
        e.stopPropagation();
      }
    })
  }
}
