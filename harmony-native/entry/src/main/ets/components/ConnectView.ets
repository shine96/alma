// The pairing gate shown until a computer is connected: address field,
// saved computers, and the alma://connect pairing-link path.

import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { AppState, SavedServer } from '../state/AppState';
import { isDarkNow, paletteFor } from '../theme/Theme';

@Component
export struct ConnectView {
  @StorageLink('almaRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  @State address: string = '';
  @State message: string = '';
  @State busy: boolean = false;
  private autoTried: boolean = false;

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

  private connError(): string {
    this.touch();
    return AppState.I.connError;
  }

  private servers(): SavedServer[] {
    this.touch();
    return AppState.I.servers;
  }

  aboutToAppear(): void {
    this.takePendingLink();
  }

  private takePendingLink(): void {
    if (this.autoTried) {
      return;
    }
    try {
      const pending = AppStorage.get<string>('almaPendingLink');
      if (pending !== undefined && pending.length > 0) {
        AppStorage.setOrCreate('almaPendingLink', '');
        this.autoTried = true;
        this.address = pending;
        this.connect();
      }
    } catch (err) {
      // no pending link
    }
  }

  private async connect(): Promise<void> {
    if (this.busy) {
      return;
    }
    const raw = this.address.trim();
    if (raw.length === 0) {
      this.message = 'Enter your computer\'s address, for example http://192.168.1.5:23001';
      return;
    }
    this.busy = true;
    this.message = '';
    const err = await AppState.I.addServerFromInput(raw);
    this.busy = false;
    if (err.length > 0) {
      this.message = err;
    }
  }

  /** A1: scan the computer's pairing QR code with the system scanner, then connect from its link. */
  private async scanQr(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.message = '';
    try {
      const options: scanBarcode.ScanOptions = {
        scanTypes: [scanCore.ScanType.QR_CODE],
        enableMultiMode: false,
        enableAlbum: true
      };
      const ctx = getContext(this) as common.UIAbilityContext;
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(ctx, options);
      const value = result.originalValue;
      if (value !== undefined && value.length > 0) {
        this.address = value;
        await this.connect();
      }
    } catch (err) {
      // Cancelled, or the scanner is unavailable (e.g. the 2in1 emulator has no camera):
      // keep the paste field as the fallback.
      this.message = 'Scan cancelled or no camera here — paste the pairing link instead.';
    }
  }

  private statusLine(): string {
    const state = this.connState();
    if (state === 'connecting') {
      return 'Connecting…';
    }
    if (state === 'error') {
      return this.connError();
    }
    return '';
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: 18 }) {
          Column({ space: 6 }) {
            Text('Alma')
              .fontSize(34)
              .fontWeight(FontWeight.Bold)
              .fontColor(paletteFor(isDarkNow()).text)
            Text('Connect to your computer')
              .fontSize(15)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ top: 28, bottom: 6 })

          // Address entry
          Column({ space: 10 }) {
            Text('Computer address')
              .fontSize(12.5)
              .fontColor(paletteFor(isDarkNow()).textTertiary)
              .width('100%')
            TextInput({ text: this.address, placeholder: 'http://192.168.1.5:23001' })
              .fontSize(15)
              .height(46)
              .fontColor(paletteFor(isDarkNow()).text)
              .placeholderColor(paletteFor(isDarkNow()).textTertiary)
              .backgroundColor(paletteFor(isDarkNow()).inputBg)
              .border({ width: 1, color: paletteFor(isDarkNow()).border })
              .borderRadius(12)
              .onChange((v: string) => {
                this.address = v;
              })
            Text('You can paste an alma://connect?u=… pairing link here too (direct links only for now).')
              .fontSize(12)
              .fontColor(paletteFor(isDarkNow()).textTertiary)
            Button(this.busy ? 'Connecting…' : 'Connect')
              .fontSize(15.5)
              .fontWeight(FontWeight.Medium)
              .width('100%')
              .height(46)
              .backgroundColor(paletteFor(isDarkNow()).accent)
              .fontColor(paletteFor(isDarkNow()).onAccent)
              .borderRadius(12)
              .enabled(!this.busy)
              .onClick(() => {
                this.connect();
              })
            Button('Scan QR code')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .width('100%')
              .height(46)
              .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
              .fontColor(paletteFor(isDarkNow()).text)
              .borderRadius(12)
              .enabled(!this.busy)
              .onClick(() => {
                this.scanQr();
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(paletteFor(isDarkNow()).surface)
          .border({ width: 1, color: paletteFor(isDarkNow()).border })
          .borderRadius(16)

          if (this.statusLine().length > 0 || this.connError().length > 0) {
            Text(this.statusLine().length > 0 ? this.statusLine() : this.connError())
              .fontSize(13)
              .fontColor(this.connState() === 'error' ? paletteFor(isDarkNow()).danger : paletteFor(isDarkNow()).textSecondary)
              .textAlign(TextAlign.Center)
              .width('100%')
          }
          if (this.message.length > 0) {
            Text(this.message)
              .fontSize(13)
              .fontColor(paletteFor(isDarkNow()).danger)
              .textAlign(TextAlign.Center)
              .width('100%')
              .lineHeight(19)
          }
          if (this.busy || this.connState() === 'connecting') {
            LoadingProgress()
              .width(30)
              .height(30)
              .color(paletteFor(isDarkNow()).accent)
          }

          // Saved computers
          if (this.servers().length > 0) {
            Column({ space: 8 }) {
              Text('SAVED COMPUTERS')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(paletteFor(isDarkNow()).textTertiary)
                .width('100%')
              ForEach(this.servers(), (s: SavedServer) => {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Text(s.name.length > 0 ? s.name : s.url)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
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

                  Text('Connect')
                    .fontSize(13.5)
                    .fontColor(paletteFor(isDarkNow()).accent)
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .onClick(() => {
                      AppState.I.connect(s);
                    })
                  Text('✕')
                    .fontSize(14)
                    .fontColor(paletteFor(isDarkNow()).textTertiary)
                    .padding({ left: 8, right: 4, top: 6, bottom: 6 })
                    .onClick(() => {
                      AppState.I.removeServer(s.id);
                    })
                }
                .width('100%')
                .padding({ left: 14, right: 10, top: 10, bottom: 10 })
                .backgroundColor(paletteFor(isDarkNow()).surface)
                .border({ width: 1, color: paletteFor(isDarkNow()).border })
                .borderRadius(14)
              }, (s: SavedServer) => s.id)
            }
            .width('100%')
          }

          Text('Tip: on your computer, open Alma → Settings → Remote Access to see its address and pairing link. Both devices need to be on the same network (or reachable by IP).')
            .fontSize(12)
            .fontColor(paletteFor(isDarkNow()).textTertiary)
            .lineHeight(18)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ bottom: 24 })
        }
        .width('100%')
        .constraintSize({ maxWidth: 520 })
        .padding({ left: 20, right: 20 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(paletteFor(isDarkNow()).bg)
    .justifyContent(FlexAlign.Center)
  }
}
