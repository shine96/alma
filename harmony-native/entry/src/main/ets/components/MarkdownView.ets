// Renders assistant Markdown: headings, paragraphs with inline code / bold /
// italic / links, fenced code blocks (horizontal scroll + Copy), lists,
// quotes and rules. Tables and Mermaid stay plain paragraphs for now.

import { pasteboard } from '@kit.BasicServicesKit';
import { BlockKind, InlineKind, InlineSpan, MdBlock, parseInline, parseMarkdown } from '../common/Markdown';
import { Palette, isDarkNow, paletteFor } from '../theme/Theme';

/** One line of text with inline Markdown spans. */
@Component
export struct InlineText {
  @Prop text: string = '';
  @Prop textSize: number = 15;
  @Prop color: string = '';
  @Prop weight: FontWeight = FontWeight.Normal;
  @StorageProp('almaThemeTick') themeTick: number = 0;

  build() {
    Text() {
      ForEach(parseInline(this.text), (s: InlineSpan, i: number) => {
        if (s.kind === InlineKind.Code) {
          Span(s.text)
            .fontFamily('monospace')
            .fontSize(this.textSize - 1)
            .fontColor(paletteFor(isDarkNow()).codeText)
            .textBackgroundStyle({ color: paletteFor(isDarkNow()).codeBg, radius: 4 })
        } else if (s.kind === InlineKind.Bold) {
          Span(s.text)
            .fontWeight(FontWeight.Bold)
            .fontSize(this.textSize)
            .fontColor(this.color.length > 0 ? this.color : paletteFor(isDarkNow()).text)
        } else if (s.kind === InlineKind.Italic) {
          Span(s.text)
            .fontStyle(FontStyle.Italic)
            .fontSize(this.textSize)
            .fontColor(this.color.length > 0 ? this.color : paletteFor(isDarkNow()).text)
        } else if (s.kind === InlineKind.Link) {
          Span(s.text)
            .fontSize(this.textSize)
            .fontColor(paletteFor(isDarkNow()).accent)
            .decoration({ type: TextDecorationType.Underline, color: paletteFor(isDarkNow()).accent })
        } else {
          Span(s.text)
            .fontSize(this.textSize)
            .fontColor(this.color.length > 0 ? this.color : paletteFor(isDarkNow()).text)
        }
      }, (s: InlineSpan, i: number) => s.kind.toString() + ':' + i.toString())
    }
    .fontSize(this.textSize)
    .fontWeight(this.weight)
    .fontColor(this.color.length > 0 ? this.color : paletteFor(isDarkNow()).text)
    .lineHeight(this.textSize * 1.55)
  }
}

@Component
export struct MarkdownView {
  @Prop text: string = '';
  @Prop textSize: number = 15;
  @Prop color: string = '';
  @StorageProp('almaThemeTick') themeTick: number = 0;

  private copyToClipboard(text: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).catch((_e: Object) => {});
    } catch (err) {
      // clipboard unavailable
    }
  }

  build() {
    Column({ space: 8 }) {
      ForEach(parseMarkdown(this.text), (b: MdBlock, idx: number) => {
        if (b.kind === BlockKind.Code) {
          Column() {
            Row() {
              Text(b.lang.length > 0 ? b.lang : 'code')
                .fontSize(11)
                .fontColor(paletteFor(isDarkNow()).textTertiary)
              Blank()
              Text('Copy')
                .fontSize(11)
                .fontColor(paletteFor(isDarkNow()).textSecondary)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(6)
                .backgroundColor(paletteFor(isDarkNow()).surfaceAlt)
                .onClick(() => this.copyToClipboard(b.text))
            }
            .width('100%')
            .padding({ left: 10, right: 6, top: 5, bottom: 5 })

            Scroll() {
              Text(b.text)
                .fontSize(13)
                .fontFamily('monospace')
                .fontColor(paletteFor(isDarkNow()).codeText)
                .textAlign(TextAlign.Start)
                .lineHeight(19)
                .padding({ left: 10, right: 10, bottom: 10 })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Auto)
            .width('100%')
            .align(Alignment.Start)
          }
          .width('100%')
          .backgroundColor(paletteFor(isDarkNow()).codeBg)
          .borderRadius(10)
          .border({ width: 1, color: paletteFor(isDarkNow()).codeBorder })
        } else if (b.kind === BlockKind.Heading) {
          InlineText({
            text: b.text,
            textSize: b.level <= 1 ? 21 : (b.level === 2 ? 18 : 16),
            color: this.color,
            weight: FontWeight.Bold
          })
        } else if (b.kind === BlockKind.ListItem) {
          Row({ space: 8 }) {
            Text(b.marker)
              .fontSize(this.textSize)
              .fontColor(paletteFor(isDarkNow()).textSecondary)
              .width(b.ordered ? 26 : 14)
              .textAlign(b.ordered ? TextAlign.End : TextAlign.Center)
            InlineText({ text: b.text, textSize: this.textSize, color: this.color })
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: b.indent * 16 })
          .alignItems(VerticalAlign.Top)
        } else if (b.kind === BlockKind.Quote) {
          Row() {
            Divider()
              .vertical(true)
              .strokeWidth(3)
              .color(paletteFor(isDarkNow()).accent)
              .height('100%')
            InlineText({
              text: b.text,
              textSize: this.textSize - 1,
              color: paletteFor(isDarkNow()).textSecondary
            }).layoutWeight(1).padding({ left: 10 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else if (b.kind === BlockKind.Rule) {
          Divider().color(paletteFor(isDarkNow()).border).margin({ top: 4, bottom: 4 })
        } else {
          InlineText({ text: b.text, textSize: this.textSize, color: this.color })
        }
      }, (b: MdBlock, idx: number) => idx.toString())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
