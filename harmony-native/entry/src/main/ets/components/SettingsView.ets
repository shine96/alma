// Settings: connection (computer info, switch / add / remove), appearance,
// default model, and about. The provider / agent / MCP settings of the
// Android app are not ported yet — those live on the computer's own
// Settings screen; this page covers what the phone itself owns.

import { ModelInfo } from '../model/Models';
import { AppState, Appearance, SavedServer } from '../state/AppState';
import { isDarkNow, paletteFor } from '../theme/Theme';
import { Icon } from './Icon';

@Component
export struct SettingsView {
  onBack: () => void = () => {};
  compact: boolean = false;
  @StorageLink('almaRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  @State newAddress: string = '';
  @State addMessage: string = '';

  // QA-BUG-002: ArkUI V1 only re-renders the element that actually read a
  // state variable during build. AppState is a plain singleton, so every
  // render-time read goes through `s()`, which reads `rev`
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

  private async addComputer(): Promise<void> {
    const raw = this.newAddress.trim();
    if (raw.length === 0) {
      return;
    }
    const err = await AppState.I.addServerFromInput(raw);
    this.addMessage = err;
    if (err.length === 0) {
      this.newAddress = '';
    }
  }

  @Builder
  SectionTitle(text: string) {
    Text(text.toUpperCase())
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(paletteFor(isDarkNow()).textTertiary)
      .width('100%')
      .padding({ left: 4, top: 18, bottom: 6 })
  }

  @Builder
  Card() {
  }

  @Builder
  AppearanceChip(label: string, value: Appearance) {
    Text(label)
      .fontSize(14)
      .fontColor(this.s().appearance === value ? paletteFor(isDarkNow()).accent : paletteFor(isDarkNow()).textSecondary)
      .backgroundColor(this.s().appearance === value ? paletteFor(isDarkNow()).accentSoft : paletteFor(isDarkNow()).surfaceAlt)
      .padding({ left: 18, right: 18, top: 9, bottom: 9 })
      .borderRadius(18)
      .onClick(() => AppState.I.setAppearance(value))
  }

  build() {
    Column() {
      // Header
      Row({ space: 8 }) {
        Icon({ name: 'ChevronLeft', iconSize: 25, tint: paletteFor(isDarkNow()).text })
          .padding({ left: 10, right: 6 })
          .onClick(() => this.onBack())
        Text('Settings')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(paletteFor(isDarkNow()).text)
        Blank()
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      Scroll() {
        Column() {
          Column() {
            // ---- Connection
            this.SectionTitle('Computer')
            Column({ space: 8 }) {
              Row() {
                Column({ space: 2 }) {
                  Text(this.s().health !== null && this.s().health!.name !== null ? this.s().health!.name as string : (this.s().activeServer() !== null ? (this.s().activeServer() as SavedServer).name : 'Computer'))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(paletteFor(isDarkNow()).text)
                  Text(this.s().activeServer() !== null ? (this.s().activeServer() as SavedServer).url : '')
                    .fontSize(12.5)
                    .fontColor(paletteFor(isDarkNow()).textTertiary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.s().socketConnected ? '● Live' : (this.s().connState === 'online' ? '○ Reconnecting' : '○ Offline'))
                  .fontSize(12)
                  .fontColor(this.s().socketConnected ? paletteFor(isDarkNow()).ok : paletteFor(isDarkNow()).textTertiary)
              }
              .width('100%')

              // G1-5 (parity spec §六): android SettingsView.kt:271 — the
              // Encryption value of the Connection card. Direct = Transport
              // only; it reads End-to-end once the relay tunnel (A3) lands.
              if (this.s().activeServer() !== null) {
                Row() {
                  Text('Encryption')
                    .fontSize(13)
                    .fontColor(paletteFor(isDarkNow()).textSecondary)
                  Blank()
                  Text(this.s().encryptionLabel())
                    .fontSize(13)
                    .fontColor(paletteFor(isDarkNow()).textTertiary)
                }
                .width('100%')
              }

              if (this.s().health !== null && this.s().health!.version !== null) {
                Text('Alma on the computer: ' + this.s().health!.version)
                  .fontSize(12.5)
                  .fontColor(paletteFor(isDarkNow()).textSecondary)
                  .width('100%')
              }

              Row({ space: 10 }) {
                Text('Reconnect')
                  .fontSize(13.5)
                  .fontColor(paletteFor(isDarkNow()).accent)
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                  .backgroundColor(paletteFor(isDarkNow()).accentSoft)
                  .borderRadius(10)
                  .onClick(() => {
                    const s = AppState.I.activeServer();
                    if (s !== null) {
                      AppState.I.connect(s);
                    }
                  })
                Text('Disconnect')
                  .fontSize(13.5)
                  .fontColor(paletteFor(isDarkNow()).danger)
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                  .backgroundColor(paletteFor(isDarkNow()).dangerSoft)
                  .borderRadius(10)
                  .onClick(() => AppState.I.disconnect())
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(paletteFor(isDarkNow()).surface)
            .border({ width: 1, color: paletteFor(isDarkNow()).border })
            .borderRadius(14)

            // ---- Saved computers
            if (this.s().servers.length > 0) {
              this.SectionTitle('Saved computers')
              Column({ space: 6 }) {
                ForEach(this.s().servers, (s: SavedServer) => {
                  Row({ space: 8 }) {
                    Column({ space: 2 }) {
                      Text((s.name.length > 0 ? s.name : s.url) + (s.id === this.s().activeServerId ? '  · current' : ''))
                        .fontSize(14.5)
                        .fontColor(paletteFor(isDarkNow()).text)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(s.url)
                        .fontSize(12)
                        .fontColor(paletteFor(isDarkNow()).textTertiary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    if (s.id !== this.s().activeServerId) {
                      Text('Switch')
                        .fontSize(13)
                        .fontColor(paletteFor(isDarkNow()).accent)
                        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                        .onClick(() => AppState.I.switchServer(s.id))
                    }
                    Text('Remove')
                      .fontSize(13)
                      .fontColor(paletteFor(isDarkNow()).textSecondary)
                      .padding({ left: 8, right: 4, top: 4, bottom: 4 })
                      .onClick(() => AppState.I.removeServer(s.id))
                  }
                  .width('100%')
                  .padding({ left: 12, right: 10, top: 10, bottom: 10 })
                  .backgroundColor(paletteFor(isDarkNow()).surface)
                  .border({ width: 1, color: paletteFor(isDarkNow()).border })
                  .borderRadius(12)
                }, (s: SavedServer) => s.id)
              }
              .width('100%')
            }

            this.SectionTitle('Add a computer')
            Column({ space: 8 }) {
              TextInput({ text: this.newAddress, placeholder: 'http://192.168.1.5:23001' })
                .fontSize(14.5)
                .height(42)
                .fontColor(paletteFor(isDarkNow()).text)
                .placeholderColor(paletteFor(isDarkNow()).textTertiary)
                .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
                .borderRadius(10)
                .onChange((v: string) => {
                  this.newAddress = v;
                })
              Button('Add and connect')
                .fontSize(14)
                .width('100%')
                .height(40)
                .backgroundColor(paletteFor(isDarkNow()).accent)
                .fontColor(paletteFor(isDarkNow()).onAccent)
                .borderRadius(10)
                .onClick(() => {
                  this.addComputer();
                })
              if (this.addMessage.length > 0) {
                Text(this.addMessage)
                  .fontSize(12.5)
                  .fontColor(paletteFor(isDarkNow()).danger)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(14)
            .backgroundColor(paletteFor(isDarkNow()).surface)
            .border({ width: 1, color: paletteFor(isDarkNow()).border })
            .borderRadius(14)

            // ---- Appearance
            this.SectionTitle('Appearance')
            Row({ space: 8 }) {
              this.AppearanceChip('System', 'system')
              this.AppearanceChip('Light', 'light')
              this.AppearanceChip('Dark', 'dark')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(paletteFor(isDarkNow()).surface)
            .border({ width: 1, color: paletteFor(isDarkNow()).border })
            .borderRadius(14)

            // ---- Default model
            this.SectionTitle('Default model for new chats')
            Column() {
              if (this.s().models.length === 0) {
                Text('No models are available. Add a provider on your computer first.')
                  .fontSize(13)
                  .fontColor(paletteFor(isDarkNow()).textSecondary)
                  .padding(12)
              }
              ForEach(this.s().models, (m: ModelInfo) => {
                Row({ space: 8 }) {
                  Column({ space: 1 }) {
                    Text(m.name)
                      .fontSize(14.5)
                      .fontColor(paletteFor(isDarkNow()).text)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(m.providerName)
                      .fontSize(11.5)
                      .fontColor(paletteFor(isDarkNow()).textTertiary)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  if (this.s().settings.defaultModel === m.id) {
                    // Android nominal size: SettingsView.kt:258 Sym("checkmark", 15.dp)
                    // (checklist §13.2 Minor) — Icon applies the 1.35 canvas itself.
                    Icon({ name: 'Check', iconSize: 15, tint: paletteFor(isDarkNow()).accent })
                  }
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                .onClick(() => AppState.I.setDefaultModel(m.id))
              }, (m: ModelInfo) => m.id)
            }
            .width('100%')
            .backgroundColor(paletteFor(isDarkNow()).surface)
            .border({ width: 1, color: paletteFor(isDarkNow()).border })
            .borderRadius(14)

            // ---- About
            this.SectionTitle('About')
            Column({ space: 4 }) {
              Text('Alma for HarmonyOS')
                .fontSize(14.5)
                .fontColor(paletteFor(isDarkNow()).text)
              Text('Version 10.43 (704) · HarmonyOS 6.0+ (API 20)')
                .fontSize(12.5)
                .fontColor(paletteFor(isDarkNow()).textSecondary)
              Text('Phone, tablet and 2-in-1 share one ArkTS / ArkUI codebase.')
                .fontSize(12.5)
                .fontColor(paletteFor(isDarkNow()).textSecondary)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .backgroundColor(paletteFor(isDarkNow()).surface)
            .border({ width: 1, color: paletteFor(isDarkNow()).border })
            .borderRadius(14)

            Blank().height(30)
          }
          .width('100%')
          .constraintSize({ maxWidth: 640 })
          .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(paletteFor(isDarkNow()).bg)
  }
}
