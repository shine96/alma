// The chats sidebar: search, project filter chips, "New chat", and the
// sectioned thread list (loose chats, then one section per project), with a
// long-press sheet for rename / move / archive / delete.

import { displayTitle, shortTime } from '../common/Util';
import { ChatThread, Workspace } from '../model/Models';
import { AppState } from '../state/AppState';
import { PaletteItem, ProjectChoice, ThreadSection, ThreadSort, buildSections, paletteItems, paletteMove, projectChoices, sectionRenderKey, threadRenderKey } from '../state/ThreadGrouping';
import { isDarkNow, paletteFor } from '../theme/Theme';
import { Icon } from './Icon';

@Component
export struct Sidebar {
  onOpenThread: (id: string) => void = (_id: string) => {};
  onNewChat: () => void = () => {};
  onOpenSettings: () => void = () => {};
  onOpenTrash: () => void = () => {};
  @StorageProp('almaRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  // R-5: Ctrl+K / ⌘K on a hardware keyboard — Index bumps this tick.
  @StorageProp('almaPaletteTick') @Watch('onPaletteTick') paletteTick: number = 0;
  @State query: string = '';
  @State actionId: string = '';
  @State renameId: string = '';
  @State renameText: string = '';
  @State moveId: string = '';
  @State confirmDeleteId: string = '';
  @State collapsed: string[] = [];
  @State paletteOpen: boolean = false;
  @State paletteQuery: string = '';
  @State paletteSel: number = 0;

  // QA-BUG-002: ArkUI V1 only re-renders the element that actually read a
  // state variable during build. AppState is a plain singleton, so every
  // render-time read goes through `s()` / these accessors, which read `rev`
  // (@StorageLink('almaRev'), bumped by AppState.bump()). Reading rev in the
  // same expression registers that element as a dependent of almaRev, so a
  // bump() re-runs it and the fresh AppState values are rendered.
  private touch(): number {
    return this.rev;
  }

  private state(): AppState {
    this.touch();
    return AppState.I;
  }

  private sections(): ThreadSection[] {
    this.touch();
    const s = AppState.I;
    return buildSections(s.threads, s.workspaces, s.selectedProject, this.query, s.threadSort);
  }

  private isOpen(t: ChatThread): boolean {
    this.touch();
    const cur = AppState.I.current;
    return cur !== null && cur.threadId === t.id;
  }

  private isCollapsed(key: string): boolean {
    return this.collapsed.includes(key);
  }

  /** The active sort (Pinned / Recent) — read inside ForEach keys (QA-BUG-004). */
  private sort(): ThreadSort {
    this.touch();
    return AppState.I.threadSort;
  }

  private toggleCollapse(key: string): void {
    if (this.collapsed.includes(key)) {
      this.collapsed = this.collapsed.filter((k: string) => k !== key);
    } else {
      this.collapsed = this.collapsed.concat([key]);
    }
  }

  private paletteRows(): PaletteItem[] {
    this.touch();
    return paletteItems(AppState.I.threads, this.paletteQuery);
  }

  private openPalette(): void {
    this.paletteQuery = '';
    this.paletteSel = 0;
    this.paletteOpen = true;
  }

  private closePalette(): void {
    this.paletteOpen = false;
    this.paletteQuery = '';
    this.paletteSel = 0;
  }

  onPaletteTick(): void {
    if (!this.paletteOpen) {
      this.openPalette();
    }
  }

  private pickPalette(item: PaletteItem): void {
    this.closePalette();
    if (item.thread === null) {
      this.onNewChat();
    } else {
      this.onOpenThread(item.thread.id);
    }
  }

  private actionThread(): ChatThread | null {
    return AppState.I.threadById(this.actionId);
  }

  private setFilter(id: string | null): void {
    AppState.I.selectedProject = id;
    AppState.I.bump();
  }

  @Builder
  FilterChip(label: string, value: string | null) {
    Text(label)
      .fontSize(12.5)
      .fontColor(this.state().selectedProject === value ? paletteFor(isDarkNow()).accent : paletteFor(isDarkNow()).textSecondary)
      .backgroundColor(this.state().selectedProject === value ? paletteFor(isDarkNow()).accentSoft : paletteFor(isDarkNow()).surfaceAlt)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .margin({ right: 6 })
      .onClick(() => this.setFilter(value))
  }

  @Builder
  ThreadRow(t: ChatThread) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text(displayTitle(t.title))
          .fontSize(14.5)
          .fontWeight(this.state().current !== null && this.state().current?.threadId === t.id ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(paletteFor(isDarkNow()).text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(shortTime(t.updatedAt))
          .fontSize(11.5)
          .fontColor(paletteFor(isDarkNow()).textTertiary)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (t.isFavorited) {
        Icon({ name: 'StarFill', iconSize: 11, tint: paletteFor(isDarkNow()).star })
      }
      if (t.isGenerating) {
        Circle({ width: 6, height: 6 })
          .fill(paletteFor(isDarkNow()).accent)
      }
    }
    .width('100%')
    // ThreadsView.kt:1847-1854: the open row sits 10dp in from the edge on a
    // 12dp-rounded Sys.fill; every row's content keeps a 16dp gutter.
    .padding({
      left: this.isOpen(t) ? 6 : 16,
      right: this.isOpen(t) ? 6 : 16,
      top: 9,
      bottom: 9
    })
    .margin({ left: this.isOpen(t) ? 10 : 0, right: this.isOpen(t) ? 10 : 0 })
    .borderRadius(12)
    .backgroundColor(this.isOpen(t) ? paletteFor(isDarkNow()).selected : Color.Transparent)
    .onClick(() => this.onOpenThread(t.id))
    .gesture(LongPressGesture().onAction(() => {
      this.actionId = t.id;
    }))
  }

  @Builder
  ActionButton(label: string, danger: boolean, action: () => void) {
    Text(label)
      .fontSize(15.5)
      .fontColor(danger ? paletteFor(isDarkNow()).danger : paletteFor(isDarkNow()).text)
      .width('100%')
      .textAlign(TextAlign.Center)
      .padding({ top: 14, bottom: 14 })
      .onClick(action)
  }

  @Builder
  OverlayCard() {
    Column() {
      if (this.actionId.length > 0 && this.renameId.length === 0 && this.moveId.length === 0 && this.confirmDeleteId.length === 0) {
        Text(this.actionThread() !== null ? displayTitle((this.actionThread() as ChatThread).title) : '')
          .fontSize(13)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ top: 14, bottom: 6, left: 16, right: 16 })
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Rename', false, () => {
          const t = this.actionThread();
          if (t !== null) {
            this.renameId = t.id;
            this.renameText = displayTitle(t.title);
          }
        })
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Move to project', false, () => {
          this.moveId = this.actionId;
        })
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton(this.actionThread() !== null && (this.actionThread() as ChatThread).isArchived ? 'Unarchive' : 'Archive',
          false, () => {
            const t = this.actionThread();
            this.actionId = '';
            if (t !== null) {
              AppState.I.setThreadStatus(t.id, t.isArchived ? 'inbox' : 'archived');
            }
          })
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Delete', true, () => {
          this.confirmDeleteId = this.actionId;
        })
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Cancel', false, () => {
          this.actionId = '';
        })
      } else if (this.renameId.length > 0) {
        Text('Rename chat')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(paletteFor(isDarkNow()).text)
          .padding({ top: 16, bottom: 10 })
        TextInput({ text: this.renameText, placeholder: 'Chat title' })
          .fontSize(15)
          .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
          .fontColor(paletteFor(isDarkNow()).text)
          .margin({ left: 16, right: 16 })
          .onChange((v: string) => {
            this.renameText = v;
          })
        Row() {
          Text('Cancel')
            .fontSize(15)
            .fontColor(paletteFor(isDarkNow()).textSecondary)
            .padding(14)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.renameId = '';
              this.actionId = '';
            })
          Text('Save')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(paletteFor(isDarkNow()).accent)
            .padding(14)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              const id = this.renameId;
              const text = this.renameText;
              this.renameId = '';
              this.actionId = '';
              AppState.I.renameThread(id, text);
            })
        }
        .margin({ top: 6 })
      } else if (this.moveId.length > 0) {
        Text('Move to project')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(paletteFor(isDarkNow()).text)
          .padding({ top: 16, bottom: 8 })
        List() {
          ForEach(projectChoices(this.state().workspaces), (c: ProjectChoice) => {
            ListItem() {
              Text(c.label)
                .fontSize(15)
                .fontColor(paletteFor(isDarkNow()).text)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 13, bottom: 13 })
                .onClick(() => {
                  const id = this.moveId;
                  this.moveId = '';
                  this.actionId = '';
                  AppState.I.setThreadProject(id, c.id);
                })
            }
          }, (c: ProjectChoice) => c.id ?? 'none')
        }
        .height(300)
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Cancel', false, () => {
          this.moveId = '';
          this.actionId = '';
        })
      } else if (this.confirmDeleteId.length > 0) {
        Text('Delete chat?')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(paletteFor(isDarkNow()).text)
          .padding({ top: 18, bottom: 6 })
        Text('It goes to Recently Deleted on your computer.')
          .fontSize(13)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
          .padding({ left: 20, right: 20, bottom: 10 })
          .textAlign(TextAlign.Center)
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Delete', true, () => {
          const id = this.confirmDeleteId;
          this.confirmDeleteId = '';
          this.actionId = '';
          AppState.I.deleteThread(id);
        })
        Divider().color(paletteFor(isDarkNow()).border)
        this.ActionButton('Cancel', false, () => {
          this.confirmDeleteId = '';
          this.actionId = '';
        })
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 440 })
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .borderRadius({ topLeft: 18, topRight: 18 })
    .padding({ bottom: 12 })
    .onClick(() => {
      // consume taps on the card
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // Header
        Row({ space: 6 }) {
          Text('Alma')
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(paletteFor(isDarkNow()).text)
          Circle({ width: 8, height: 8 })
            .fill(this.state().socketConnected ? paletteFor(isDarkNow()).ok : Color.Transparent)
            .stroke(this.state().socketConnected ? paletteFor(isDarkNow()).ok : paletteFor(isDarkNow()).textTertiary)
            .strokeWidth(1.5)
            .margin({ left: 2 })
          Blank()
          Icon({
            name: this.state().threadSort === 'pinned' ? 'Star' : 'Clock',
            iconSize: 15,
            tint: this.state().threadSort === 'pinned' ? paletteFor(isDarkNow()).accent : paletteFor(isDarkNow()).textSecondary
          })
            .padding(6)
            .onClick(() => {
              AppState.I.setThreadSort(AppState.I.threadSort === 'pinned' ? 'recent' : 'pinned');
            })
          Icon({ name: 'Search', iconSize: 15, tint: paletteFor(isDarkNow()).textSecondary })
            .padding(6)
            .onClick(() => this.openPalette())
          Icon({ name: 'RotateCw', iconSize: 18, tint: paletteFor(isDarkNow()).textSecondary })
            .padding(8)
            .onClick(() => {
              AppState.I.refreshAll();
            })
          Icon({ name: 'Settings', iconSize: 18, tint: paletteFor(isDarkNow()).textSecondary })
            .padding(8)
            .onClick(() => this.onOpenSettings())
        }
        .width('100%')
        .padding({ left: 16, right: 8, top: 10, bottom: 4 })

        // Search
        TextInput({ text: this.query, placeholder: 'Search chats' })
          .fontSize(14)
          .height(38)
          .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
          .fontColor(paletteFor(isDarkNow()).text)
          .placeholderColor(paletteFor(isDarkNow()).textTertiary)
          .margin({ left: 12, right: 12, top: 4, bottom: 6 })
          .onChange((v: string) => {
            this.query = v;
          })

        // Project filter chips
        Scroll() {
          Row() {
            this.FilterChip('All', null)
            this.FilterChip('Chats', '')
            ForEach(this.state().workspaces, (w: Workspace) => {
              this.FilterChip(w.displayName, w.id)
            }, (w: Workspace) => w.id)
          }
          .padding({ left: 12, right: 12 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ bottom: 8 })

        // New chat
        Row({ space: 8 }) {
          Icon({ name: 'SquarePen', iconSize: 16, tint: paletteFor(isDarkNow()).onAccent })
          Text('New chat')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(paletteFor(isDarkNow()).onAccent)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 10, bottom: 10 })
        .backgroundColor(paletteFor(isDarkNow()).accent)
        .borderRadius(12)
        .margin({ left: 12, right: 12, bottom: 8 })
        .onClick(() => this.onNewChat())

        // List states
        if (this.state().threadsError.length > 0 && this.state().threads.length === 0) {
          Column({ space: 10 }) {
            Text(this.state().threadsError)
              .fontSize(13)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
              .textAlign(TextAlign.Center)
            Text('Retry')
              .fontSize(14)
              .fontColor(paletteFor(isDarkNow()).accent)
              .onClick(() => {
                AppState.I.refreshThreads();
              })
          }
          .width('100%')
          .padding(24)
        } else if (this.state().threadsLoading && this.state().threads.length === 0) {
          Column({ space: 10 }) {
            LoadingProgress().width(28).height(28).color(paletteFor(isDarkNow()).accent)
            Text('Loading chats…')
              .fontSize(13)
              .fontColor(paletteFor(isDarkNow()).textTertiary)
          }
          .width('100%')
          .padding(24)
        } else if (this.sections().length === 0) {
          Column({ space: 6 }) {
            Text(this.query.trim().length > 0 ? 'No chats match your search' : 'No chats yet')
              .fontSize(14)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
            Text('Start a new chat, or check that your computer is running Alma.')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).textTertiary)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding(24)
        } else {
          List() {
            ForEach(this.sections(), (sec: ThreadSection) => {
              ListItem() {
                Row({ space: 6 }) {
                  Icon({
                    name: this.isCollapsed(sec.key) ? 'ChevronRight' : 'ChevronDown',
                    iconSize: 10,
                    tint: paletteFor(isDarkNow()).textTertiary
                  })
                  Text(sec.title.toUpperCase())
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(paletteFor(isDarkNow()).textTertiary)
                    .layoutWeight(1)
                  Text(String(sec.threads.length))
                    .fontSize(11)
                    .fontColor(paletteFor(isDarkNow()).textTertiary)
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 10, bottom: 2 })
                .onClick(() => this.toggleCollapse(sec.key))
              }
              if (!this.isCollapsed(sec.key)) {
                ForEach(sec.threads, (t: ChatThread) => {
                  ListItem() {
                    this.ThreadRow(t)
                  }
                }, (t: ChatThread, index: number) => threadRenderKey(t, index))
              }
            }, (sec: ThreadSection) => sectionRenderKey(sec, this.isCollapsed(sec.key), this.sort()))
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 6, right: 6, bottom: 6 })
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
        }

        // Footer
        Divider().color(paletteFor(isDarkNow()).border)
        Row({ space: 8 }) {
          Icon({ name: 'Trash', iconSize: 14, tint: paletteFor(isDarkNow()).textSecondary })
          Text('Recently deleted')
            .fontSize(13)
            .fontColor(paletteFor(isDarkNow()).textSecondary)
            .layoutWeight(1)
          Text(this.state().socketConnected ? 'Live' : (this.state().connState === 'online' ? 'Reconnecting…' : 'Offline'))
            .fontSize(11.5)
            .fontColor(this.state().socketConnected ? paletteFor(isDarkNow()).ok : paletteFor(isDarkNow()).textTertiary)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 12 })
        .onClick(() => this.onOpenTrash())
      }
      .width('100%')
      .height('100%')
      .backgroundColor(paletteFor(isDarkNow()).sidebarBg)

      if (this.actionId.length > 0 || this.renameId.length > 0 || this.moveId.length > 0 || this.confirmDeleteId.length > 0) {
        Column() {
          this.OverlayCard()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.End)
        .backgroundColor(paletteFor(isDarkNow()).overlay)
        .onClick(() => {
          this.actionId = '';
          this.renameId = '';
          this.moveId = '';
          this.confirmDeleteId = '';
        })
      }
      if (this.paletteOpen) {
        Column() {
          Column() {
            TextInput({ text: this.paletteQuery, placeholder: 'Go to a chat' })
              .fontSize(15)
              .height(42)
              .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
              .fontColor(paletteFor(isDarkNow()).text)
              .placeholderColor(paletteFor(isDarkNow()).textTertiary)
              .onChange((v: string) => {
                this.paletteQuery = v;
                this.paletteSel = 0;
              })
              .onSubmit(() => {
                const rows = this.paletteRows();
                if (rows.length > 0) {
                  const i = this.paletteSel < rows.length ? this.paletteSel : 0;
                  this.pickPalette(rows[i]);
                }
              })
              .onKeyEvent((e: KeyEvent) => {
                if (e.type !== KeyType.Down) {
                  return;
                }
                const n = this.paletteRows().length;
                if (e.keyCode === 2013) {
                  this.paletteSel = paletteMove(this.paletteSel, 1, n);
                } else if (e.keyCode === 2012) {
                  this.paletteSel = paletteMove(this.paletteSel, -1, n);
                } else if (e.keyCode === 2070) {
                  this.closePalette();
                }
              })
            List() {
              ForEach(this.paletteRows(), (item: PaletteItem, idx: number) => {
                ListItem() {
                  Row({ space: 10 }) {
                    Icon({
                      name: item.thread === null ? 'Plus' : 'MessageCircle',
                      iconSize: 15,
                      tint: paletteFor(isDarkNow()).accent
                    })
                    Text(item.thread === null ? 'New Chat' : displayTitle((item.thread as ChatThread).title))
                      .fontSize(14.5)
                      .fontColor(paletteFor(isDarkNow()).text)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (item.shortcut > 0) {
                      Text('Ctrl+' + String(item.shortcut))
                        .fontSize(11.5)
                        .fontColor(paletteFor(isDarkNow()).textTertiary)
                    }
                  }
                  .width('100%')
                  .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                  .borderRadius(10)
                  .backgroundColor(idx === this.paletteSel ? paletteFor(isDarkNow()).selected : Color.Transparent)
                  .onClick(() => this.pickPalette(item))
                }
              }, (item: PaletteItem, idx: number) => item.id + ':' + String(item.shortcut) + ':' + String(idx === this.paletteSel))
            }
            .width('100%')
            .height(300)
            .margin({ top: 6 })
          }
          .width('92%')
          .constraintSize({ maxWidth: 520 })
          .padding(10)
          .backgroundColor(paletteFor(isDarkNow()).surface)
          .borderRadius(18)
          .margin({ top: 40 })
          .onClick(() => {
            // consume taps on the card
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Start)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(paletteFor(isDarkNow()).overlay)
        .onClick(() => this.closePalette())
      }
    }
    .width('100%')
    .height('100%')
  }
}
