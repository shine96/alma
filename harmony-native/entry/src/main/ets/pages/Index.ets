// Root of the app: the pairing gate until a computer is connected, then a
// responsive shell — one pane on phones (sidebar ↔ chat as a stack) and
// sidebar + chat side by side on tablets and 2-in-1s (>= 600vp).

import { common } from '@kit.AbilityKit';
import { mediaquery, promptAction } from '@kit.ArkUI';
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
    try {
      const lg = mediaquery.matchMediaSync(MQ_LG);
      const md = mediaquery.matchMediaSync(MQ_MD);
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
      // keep compact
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
            .width(this.widthClass === 'medium' ? 300 : 340)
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
  }
}
