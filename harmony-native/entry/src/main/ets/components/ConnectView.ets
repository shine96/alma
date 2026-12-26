// The pairing gate shown until a computer is connected: address field,
// saved computers, and the alma://connect pairing-link path.

import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { AppState, SavedServer } from '../state/AppState';
import { isDarkNow, paletteFor } from '../theme/Theme';
import { Icon } from './Icon';

@Component
export struct ConnectView {
  @StorageLink('almaRev') @Watch('onRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  @State address: string = '';
  @State message: string = '';
  @State busy: boolean = false;
  @State showPaste: boolean = false;
  @State pastedLink: string = '';
  private autoTried: boolean = false;
  /** G1-1: whether the address box already took the last computer's url. */
  private prefilled: boolean = false;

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
    this.prefillAddress();
    this.takePendingLink();
  }

  onRev(): void {
    // G1-1: AppState.init() reads the saved servers asynchronously, so the
    // first paint usually happens before they are in memory. Once a bump
    // lands, fill the address box with the last connected computer's url.
    this.prefillAddress();
  }

  /**
   * G1-1 (parity spec §六): the address box must not start empty when a
   * computer was paired before — prefilled with the active server's url, or
   * the first saved one, so Connect works without retyping. Never overrides
   * what the user typed or a scanned/pasted pairing link.
   */
  private prefillAddress(): void {
    if (this.prefilled || this.address.length > 0 || this.autoTried) {
      return;
    }
    const active = AppState.I.activeServer();
    if (active !== null) {
      this.address = active.url;
      this.prefilled = true;
      return;
    }
    const list = AppState.I.servers;
    if (list.length > 0) {
      this.address = list[0].url;
      this.prefilled = true;
    }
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
    // AppState already shows its own failures through connError/statusLine();
    // repeating the identical string here would print the same red line twice.
    if (err.length > 0 && err !== this.connError()) {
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

  /**
   * A2: "Paste a pairing link" (PairingView.kt:69-72 + IosAlert with a field): the dialog's field
   * takes the alma://connect?u=…&k=…&e2e=1 link; Connect hands it to the same link parser as the
   * address box (plain u= links connect directly, e2e links are reported as not available yet).
   */
  private async applyPasted(): Promise<void> {
    const link = this.pastedLink.trim();
    if (link.length === 0) {
      this.message = 'That isn\'t an Alma pairing link.';
      this.showPaste = false;
      return;
    }
    this.showPaste = false;
    this.pastedLink = '';
    this.address = link;
    await this.connect();
  }

  @Builder
  PasteDialog() {
    Column({ space: 12 }) {
      Text('Paste pairing link')
        .fontSize(17)
        .fontWeight(600)
        .fontColor(paletteFor(isDarkNow()).text)
        .width('100%')
      TextInput({ text: this.pastedLink, placeholder: 'alma://connect?…' })
        .fontSize(15)
        .height(46)
        .fontColor(paletteFor(isDarkNow()).text)
        .placeholderColor(paletteFor(isDarkNow()).textTertiary)
        .backgroundColor(paletteFor(isDarkNow()).inputBg)
        .border({ width: 1, color: paletteFor(isDarkNow()).border })
        .borderRadius(12)
        .onChange((v: string) => {
          this.pastedLink = v;
        })
      Row({ space: 12 }) {
        Button('Cancel')
          .fontSize(15.5)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)
          .height(44)
          .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
          .fontColor(paletteFor(isDarkNow()).text)
          .borderRadius(12)
          .onClick(() => {
            this.showPaste = false;
            this.pastedLink = '';
          })
        Button('Connect')
          .fontSize(15.5)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)
          .height(44)
          .backgroundColor(paletteFor(isDarkNow()).accent)
          .fontColor(paletteFor(isDarkNow()).onAccent)
          .borderRadius(12)
          .onClick(() => {
            this.applyPasted();
          })
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 360 })
    .padding(18)
    .backgroundColor(paletteFor(isDarkNow()).surface)
    .border({ width: 1, color: paletteFor(isDarkNow()).border })
    .borderRadius(16)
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
    Stack() {
    Column() {
      Scroll() {
        Column({ space: 18 }) {
          Column() {
            // PairingView.kt:51-53: 88dp app icon, 22dp rounded corners,
            // then 28dp down to the title and 6dp to the subtitle.
            Image($r('app.media.app_icon'))
              .width(88)
              .height(88)
              .borderRadius(22)
              .margin({ bottom: 28 })
            Text('Alma')
              .fontSize(34)
              .fontWeight(FontWeight.Bold)
              .fontColor(paletteFor(isDarkNow()).text)
              .margin({ bottom: 6 })
            Text("Your computer's agent, in your pocket.")
              .fontSize(17)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ top: 28, bottom: 6 })

          // Address entry
          Column({ space: 12 }) {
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
            // PairingView.kt:66-72: prominent button 64dp tall on 14dp corners
            // with the qrcode.viewfinder symbol, then the text entry below it.
            Button() {
              Row({ space: 8 }) {
                Icon({ name: 'ScanQrCode', iconSize: 17, tint: paletteFor(isDarkNow()).onAccent })
                Text('Scan QR code')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(paletteFor(isDarkNow()).onAccent)
              }
            }
            .width('100%')
            .height(64)
            .backgroundColor(paletteFor(isDarkNow()).accent)
            .borderRadius(14)
            .enabled(!this.busy)
            .onClick(() => {
              this.scanQr();
            })
            Text('Paste a pairing link')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
              .padding({ top: 6, bottom: 6 })
              .onClick(() => {
                this.showPaste = true;
              })
          }
          .width('100%')
          .padding({ left: 24, right: 24, top: 16, bottom: 16 })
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
                  Icon({ name: 'X', iconSize: 13, tint: paletteFor(isDarkNow()).textTertiary })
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

          // PairingView.kt:74-77: footnote, tertiary label, 18dp above, 24dp below.
          Text('On your computer, open Alma → Settings → Remote Access.')
            .fontSize(13)
            .fontColor(paletteFor(isDarkNow()).textTertiary)
            .lineHeight(18)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 18, bottom: 24 })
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
    if (this.showPaste) {
      Column() {
        Column() {
          this.PasteDialog()
        }
        .onClick(() => {
          // keep the dialog open when its own field or buttons are tapped
        })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(paletteFor(isDarkNow()).overlay)
      .onClick(() => {
        this.showPaste = false;
        this.pastedLink = '';
      })
    }
    }
    .width('100%')
    .height('100%')
  }
}
