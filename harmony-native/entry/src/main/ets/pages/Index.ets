// Root of the app: the pairing gate until a computer is connected, then a
// responsive shell — one pane on phones (sidebar ↔ chat as a stack) and
// sidebar + chat side by side on tablets and 2-in-1s (>= 600vp).

import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode, mediaquery, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ChatView } from '../components/ChatView';
import { ConnectView } from '../components/ConnectView';
import { SettingsView } from '../components/SettingsView';
import { Sidebar } from '../components/Sidebar';
import { TrashView } from '../components/TrashView';
import { AppState } from '../state/AppState';
import { isDarkNow, paletteFor } from '../theme/Theme';

const MQ_LG = '(min-width: 840vp)';
const MQ_MD = '(min-width: 600vp)';

@Entry
@Component
struct Index {
  @StorageLink('almaRev') @Watch('onRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  @StorageProp('almaSystemDark') systemDark: boolean = false;
  @State widthClass: string = 'compact';
  @State windowW: number = 0;
  private lgListener: mediaquery.MediaQueryListener | null = null;
  private mdListener: mediaquery.MediaQueryListener | null = null;
  private started: boolean = false;

  // QA-BUG-002: ArkUI V1 registers a re-render dependency only when a state
  // variable is read inside the build closure of the element being rendered.
  // AppState is a plain singleton, so every render-time read of it goes through
  // these helpers; they touch `rev` (@StorageLink, bumped by AppState.bump())
  // so the calling element subscribes to the next change.
  private touch(): number {
    return this.rev;
  }

  private connState(): string {
    this.touch();
    return AppState.I.connState;
  }

  private viewMode(): string {
    this.touch();
    return AppState.I.view;
  }

  private hasCurrent(): boolean {
    this.touch();
    return AppState.I.current !== null;
  }

  aboutToAppear(): void {
    if (!this.started) {
      this.started = true;
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        AppState.I.init(ctx);
      } catch (err) {
        // context not available (previewer)
      }
    }
    // QA-BUG-006: the global mediaquery.matchMediaSync() used to sit inside a
    // silent try/catch; on the tablet (674vp >= 600vp) it never matched and the
    // page stayed single-pane (compact) with no trace. Use the page's own
    // UIContext media query and log a failure instead of swallowing it. The
    // root Stack's onAreaChange feeds the same updateClass() from the measured
    // width, so a missed media-query event can no longer pin us to compact.
    try {
      const mq = this.getUIContext().getMediaQuery();
      const lg = mq.matchMediaSync(MQ_LG);
      const md = mq.matchMediaSync(MQ_MD);
      this.lgListener = lg;
      this.mdListener = md;
      this.updateClass(md.matches, lg.matches);
      md.on('change', (r: mediaquery.MediaQueryResult) => {
        this.updateClass(r.matches, lg.matches);
      });
      lg.on('change', (r: mediaquery.MediaQueryResult) => {
        this.updateClass(md.matches, r.matches);
      });
    } catch (err) {
      hilog.warn(0x0000, 'Alma', 'media query (UIContext) failed; width class follows onAreaChange');
    }

    // QA-BUG-007: the default keyboard avoid mode (OFFSET) lifts the whole
    // page up, which pushes the chat header and message list off screen while
    // the soft keyboard is open. RESIZE shrinks the page instead, so the top
    // bar and messages stay visible and the composer sits right above the IME.
    try {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (err) {
      hilog.warn(0x0000, 'Alma', 'setKeyboardAvoidMode(RESIZE) failed');
    }
  }

  aboutToDisappear(): void {
    if (this.lgListener !== null) {
      this.lgListener.off('change');
    }
    if (this.mdListener !== null) {
      this.mdListener.off('change');
    }
  }

  private updateClass(md: boolean, lg: boolean): void {
    const next = lg ? 'expanded' : (md ? 'medium' : 'compact');
    if (next !== this.widthClass) {
      this.widthClass = next;
    }
  }

  // ThreadsView.kt:2157: below 820dp the sidebar takes max(260, width*0.4);
  // from 820dp up it is a fixed 340dp.
  private sidebarWidth(): number {
    const w = this.windowW;
    if (w <= 0) {
      return this.widthClass === 'expanded' ? 340 : 270;
    }
    return w < 820 ? Math.max(260, w * 0.4) : 340;
  }

  onRev(): void {
    const toast = AppState.I.toast;
    if (toast.length > 0) {
      AppState.I.toast = '';
      try {
        promptAction.showToast({ message: toast, duration: 1800 });
      } catch (err) {
        // toast unavailable
      }
    }
  }

  private openSettings(): void {
    AppState.I.view = 'settings';
    AppState.I.bump();
  }

  private openTrash(): void {
    AppState.I.view = 'trash';
    AppState.I.bump();
  }

  private backToChats(): void {
    AppState.I.view = 'chats';
    AppState.I.bump();
  }

  private newChat(): void {
    const s = AppState.I;
    const proj = s.selectedProject !== null && s.selectedProject !== '' ? s.selectedProject : null;
    s.newChat(proj);
  }

  @Builder
  SidebarPane() {
    Sidebar({
      onOpenThread: (id: string) => {
        AppState.I.openThread(id);
      },
      onNewChat: () => this.newChat(),
      onOpenSettings: () => this.openSettings(),
      onOpenTrash: () => this.openTrash()
    })
  }

  @Builder
  MainPane() {
    if (this.viewMode() === 'settings') {
      SettingsView({ compact: this.widthClass === 'compact', onBack: () => this.backToChats() })
    } else if (this.viewMode() === 'trash') {
      TrashView({ onBack: () => this.backToChats() })
    } else {
      ChatView({ compact: this.widthClass === 'compact' })
    }
  }

  @Builder
  CompactPane() {
    if (this.viewMode() === 'settings') {
      SettingsView({ compact: true, onBack: () => this.backToChats() })
    } else if (this.viewMode() === 'trash') {
      TrashView({ onBack: () => this.backToChats() })
    } else if (this.hasCurrent()) {
      ChatView({
        compact: true,
        onBack: () => {
          AppState.I.closeCurrent();
        }
      })
    } else {
      this.SidebarPane()
    }
  }

  build() {
    Stack() {
      if (this.connState() === 'online') {
        if (this.widthClass === 'compact') {
          this.CompactPane()
        } else {
          Row() {
            Column() {
              this.SidebarPane()
            }
            .width(this.sidebarWidth())
            .height('100%')

            Divider()
              .vertical(true)
              .color(paletteFor(isDarkNow()).border)
              .height('100%')

            Column() {
              this.MainPane()
            }
            .layoutWeight(1)
            .height('100%')
          }
          .width('100%')
          .height('100%')
        }
      } else {
        ConnectView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(paletteFor(isDarkNow()).bg)
    // QA-BUG-006: measured width in vp (Area values are vp) as the second
    // source for the width class — 600vp = medium (two panes), 840vp = expanded.
    .onAreaChange((_old: Area, now: Area) => {
      const w = now.width as number;
      if (w > 0) {
        this.windowW = w;
        this.updateClass(w >= 600, w >= 840);
      }
    })
    // B5 (R-5): Ctrl+K / ⌘K on a hardware keyboard opens the chat palette in
    // the sidebar, as on Android/desktop. The sidebar watches almaPaletteTick.
    .onKeyEvent((e: KeyEvent) => {
      if (e.type !== KeyType.Down || e.keyCode !== 2027) {
        return;
      }
      let mod = false;
      if (e.getModifierKeyState !== undefined) {
        mod = e.getModifierKeyState(['Ctrl']) || e.getModifierKeyState(['Meta']);
      }
      if (!mod) {
        return;
      }
      const cur = AppStorage.get<number>('almaPaletteTick');
      AppStorage.setOrCreate('almaPaletteTick', (cur !== undefined ? cur : 0) + 1);
      e.stopPropagation();
    })
  }
}
