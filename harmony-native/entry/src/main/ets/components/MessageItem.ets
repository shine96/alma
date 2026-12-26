// One message row: user bubbles, assistant parts (text / reasoning / tool
// cards / files), and system notices. Mirrors the rendering rules of
// android-native chat/MessageRow.kt for the core part kinds.

import { pasteboard } from '@kit.BasicServicesKit';
import { jsonSummary, shorten } from '../common/Json';
import { toolSummary } from '../common/Markdown';
import { toolStatusOf, ToolStatus } from '../common/ToolStatus';
import {
  ChatMessage, Part, PartKind, Role, partCompletionResult, partIsCompletion, plainText
} from '../model/Models';
import { AppState } from '../state/AppState';
import { isDarkNow, paletteFor } from '../theme/Theme';
import { Icon } from './Icon';
import { MarkdownView } from './MarkdownView';

@Component
export struct ReasoningView {
  @Prop part: Part;
  @State open: boolean = false;
  @StorageProp('almaThemeTick') themeTick: number = 0;

  private streaming(): boolean {
    return this.part.state !== 'done';
  }

  private label(): string {
    if (this.streaming()) {
      return 'Thinking…';
    }
    if (this.part.reasoningDurationMs !== null && this.part.reasoningDurationMs > 0) {
      const s = this.part.reasoningDurationMs / 1000;
      const text = s >= 10 ? Math.round(s).toString() : s.toFixed(1);
      return 'Thought for ' + text + 's';
    }
    return 'Thinking';
  }

  build() {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Icon({ name: 'Sparkle', iconSize: 12, tint: paletteFor(isDarkNow()).accent })
        Text(this.label())
          .fontSize(12.5)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
        Icon({
          name: this.open || this.streaming() ? 'ChevronDown' : 'ChevronRight',
          iconSize: 11,
          tint: paletteFor(isDarkNow()).textTertiary
        })
      }
      .padding({ top: 4, bottom: 4 })
      .onClick(() => {
        this.open = !this.open;
      })

      if (this.open || this.streaming()) {
        Row() {
          Divider()
            .vertical(true)
            .strokeWidth(2)
            .color(paletteFor(isDarkNow()).border)
            .height('100%')
          MarkdownView({
            text: this.part.text,
            textSize: 13,
            color: paletteFor(isDarkNow()).textSecondary
          }).layoutWeight(1).padding({ left: 10 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .constraintSize({ maxHeight: this.streaming() ? 220 : 2000 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct ToolView {
  @Prop part: Part;
  @State open: boolean = false;
  @StorageProp('almaThemeTick') themeTick: number = 0;

  // MessageRow.kt:2830-2865 (ToolStatusLine) + :2588-2625 (ToolLine status symbol).
  private status(): ToolStatus {
    return toolStatusOf(this.part);
  }

  private toneColor(tone: string): string {
    const p = paletteFor(isDarkNow());
    if (tone === 'danger') {
      return p.danger;
    }
    if (tone === 'warn') {
      return p.warn;
    }
    if (tone === 'accent') {
      return p.accent;
    }
    if (tone === 'ok') {
      return p.ok;
    }
    return p.textSecondary;
  }

  private summary(): string {
    const fromInput = toolSummary(this.part.toolName, this.part.input);
    if (fromInput.length > 0) {
      return shorten(fromInput.replace(/\s+/g, ' '), 120);
    }
    return '';
  }

  private outputText(): string {
    if (this.part.stdout.length > 0 || this.part.stderr.length > 0) {
      const parts: string[] = [];
      if (this.part.stdout.length > 0) {
        parts.push(this.part.stdout);
      }
      if (this.part.stderr.length > 0) {
        parts.push(this.part.stderr);
      }
      return shorten(parts.join('\n'), 4000);
    }
    return jsonSummary(this.part.output, 4000);
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Icon({ name: 'Wrench', iconSize: 13, tint: paletteFor(isDarkNow()).textSecondary })
        Text(this.part.toolName !== null ? this.part.toolName as string : 'tool')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(paletteFor(isDarkNow()).text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.status().spinner) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(paletteFor(isDarkNow()).textSecondary)
        } else {
          Icon({ name: this.status().icon, iconSize: 16, tint: this.toneColor(this.status().headerTone) })
        }
        Icon({
          name: this.open ? 'ChevronDown' : 'ChevronRight',
          iconSize: 11,
          tint: paletteFor(isDarkNow()).textTertiary
        })
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .onClick(() => {
        this.open = !this.open;
      })

      if (!this.open && this.summary().length > 0) {
        Text(this.summary())
          .fontSize(12)
          .fontColor(paletteFor(isDarkNow()).textTertiary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 10, right: 10, bottom: 8 })
      }

      if (this.open) {
        Column({ space: 6 }) {
          // MessageRow.kt:2843-2861: the status row leads the tool detail —
          // symbol + Done / Failed / Timed out / Exit N / Waiting for approval, then the run time.
          Row({ space: 6 }) {
            if (this.status().spinner) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(paletteFor(isDarkNow()).textSecondary)
            } else {
              Icon({ name: this.status().icon, iconSize: 15, tint: this.toneColor(this.status().tone) })
            }
            Text(this.status().label)
              .fontSize(15)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
            if (this.status().duration.length > 0) {
              Text('· ' + this.status().duration)
                .fontSize(15)
                .fontColor(paletteFor(isDarkNow()).textSecondary)
            }
          }
          .width('100%')
          .justifyContent(FlexAlign.Start)
          if (this.part.input !== null) {
            Text('Input')
              .fontSize(11)
              .fontColor(paletteFor(isDarkNow()).textTertiary)
            Text(jsonSummary(this.part.input, 3000))
              .fontSize(12)
              .fontFamily('monospace')
              .fontColor(paletteFor(isDarkNow()).codeText)
              .width('100%')
          }
          Text(this.outputText().length > 0 ? 'Output' : (this.part.errorText !== null ? 'Error' : 'No output yet'))
            .fontSize(11)
            .fontColor(paletteFor(isDarkNow()).textTertiary)
          if (this.part.errorText !== null && this.part.errorText.length > 0) {
            Text(shorten(this.part.errorText, 3000))
              .fontSize(12)
              .fontColor(paletteFor(isDarkNow()).danger)
              .width('100%')
          } else if (this.outputText().length > 0) {
            Text(this.outputText())
              .fontSize(12)
              .fontFamily('monospace')
              .fontColor(paletteFor(isDarkNow()).codeText)
              .width('100%')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10, right: 10, bottom: 10 })
      }
    }
    .width('100%')
    .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
    .borderRadius(12)
    .border({ width: 1, color: paletteFor(isDarkNow()).border })
  }
}

@Component
export struct FilePartView {
  @Prop part: Part;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  // QA-BUG-002: imageUrl() reads AppState.I (the server base url), so this
  // element must also depend on almaRev to re-render when the server changes.
  @StorageProp('almaRev') rev: number = 0;

  private touch(): number {
    return this.rev;
  }

  private imageUrl(): string {
    this.touch();
    const url = this.part.url;
    if (url === null || url.length === 0) {
      return '';
    }
    const api = AppState.I.api();
    return api !== null ? api.imageUrl(url) : url;
  }

  build() {
    Column() {
      if (this.part.mediaType !== null && this.part.mediaType.startsWith('image/') && this.imageUrl().length > 0) {
        Image(this.imageUrl())
          .width(220)
          .constraintSize({ maxHeight: 280 })
          .objectFit(ImageFit.Contain)
          .borderRadius(12)
      } else {
        Row({ space: 6 }) {
          Icon({ name: 'Paperclip', iconSize: 13, tint: paletteFor(isDarkNow()).textSecondary })
          Text(this.part.filename !== null ? this.part.filename as string : (this.part.mediaType ?? 'file'))
            .fontSize(13)
            .fontColor(paletteFor(isDarkNow()).textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
        .borderRadius(10)
      }
    }
  }
}

@Component
export struct MessageItem {
  @Prop message: ChatMessage;
  @StorageProp('almaThemeTick') themeTick: number = 0;

  private copyText(): void {
    try {
      const text = plainText(this.message);
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).catch((_e: Object) => {});
      AppState.I.showToast('Copied');
    } catch (err) {
      // clipboard unavailable
    }
  }

  build() {
    Column({ space: 8 }) {
      // (outer gutter comes from the modifier below)
      if (this.message.role === Role.User) {
        Row() {
          Column({ space: 6 }) {
            ForEach(this.message.parts, (part: Part, idx: number) => {
              if (part.kind === PartKind.Text) {
                if (part.text.length > 0) {
                  Text(part.text)
                    .fontSize(15)
                    .lineHeight(23)
                    .fontColor(paletteFor(isDarkNow()).bubbleUserText)
                    .copyOption(CopyOptions.LocalDevice)
                }
              } else if (part.kind === PartKind.File) {
                FilePartView({ part: part })
              }
            }, (part: Part, idx: number) => 'u' + idx.toString())
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 15, right: 15, top: 10, bottom: 10 })
          .backgroundColor(paletteFor(isDarkNow()).bubbleUser)
          .borderRadius(20)
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
        // MessageRow.kt:512: the bubble may take all but 48dp of the row.
        .padding({ left: 48 })
        .onClick(() => {
          // tap does nothing on a user bubble; long press copies
        })
        .gesture(LongPressGesture().onAction(() => {
          this.copyText();
        }))
      } else if (this.message.role === Role.System) {
        Row() {
          Text(plainText(this.message))
            .fontSize(12)
            .fontColor(paletteFor(isDarkNow()).textTertiary)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Column({ space: 10 }) {
          ForEach(this.message.parts, (part: Part, idx: number) => {
            if (part.kind === PartKind.Text) {
              if (part.text.length > 0) {
                MarkdownView({
                  text: part.kind === PartKind.Text && partIsCompletion(part) && partCompletionResult(part) !== null
                    ? partCompletionResult(part) as string : part.text,
                  textSize: 15
                })
              }
            } else if (part.kind === PartKind.Reasoning) {
              if (part.text.length > 0) {
                ReasoningView({ part: part })
              }
            } else if (part.kind === PartKind.Tool) {
              ToolView({ part: part })
            } else if (part.kind === PartKind.File) {
              FilePartView({ part: part })
            }
          }, (part: Part, idx: number) => 'a' + idx.toString())
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .gesture(LongPressGesture().onAction(() => {
          this.copyText();
        }))
      }
    }
    .width('100%')
    // MessageRow.kt:502: the row sits on the 16dp gutter on both sides.
    .padding({ left: 16, right: 16 })
  }
}
