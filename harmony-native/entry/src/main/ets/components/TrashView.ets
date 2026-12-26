// Recently Deleted: the threads the computer moved to trash, with Restore
// and Delete forever (GET/POST/DELETE /api/trash/threads).

import { displayTitle, shortTime } from '../common/Util';
import { ChatThread } from '../model/Models';
import { AppState } from '../state/AppState';
import { isDarkNow, paletteFor } from '../theme/Theme';

@Component
export struct TrashView {
  onBack: () => void = () => {};
  @StorageLink('almaRev') rev: number = 0;
  @StorageProp('almaThemeTick') themeTick: number = 0;
  @State confirmId: string = '';

  aboutToAppear(): void {
    AppState.I.loadTrash();
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Text('‹')
          .fontSize(30)
          .fontColor(paletteFor(isDarkNow()).text)
          .padding({ left: 10, right: 6 })
          .onClick(() => this.onBack())
        Text('Recently deleted')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(paletteFor(isDarkNow()).text)
        Blank()
        Text('↻')
          .fontSize(18)
          .fontColor(paletteFor(isDarkNow()).textSecondary)
          .padding(8)
          .onClick(() => AppState.I.loadTrash())
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })

      if (AppState.I.trash.length === 0) {
        Column({ space: 8 }) {
          Text('Nothing in Recently Deleted')
            .fontSize(15)
            .fontColor(paletteFor(isDarkNow()).textSecondary)
          Text('Chats you delete land here first, and stay on your computer until you remove them for good.')
            .fontSize(12.5)
            .fontColor(paletteFor(isDarkNow()).textTertiary)
            .textAlign(TextAlign.Center)
            .padding({ left: 30, right: 30 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(AppState.I.trash, (t: ChatThread) => {
            ListItem() {
              Column({ space: 8 }) {
                Row({ space: 8 }) {
                  Text(displayTitle(t.title))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(paletteFor(isDarkNow()).text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(shortTime(t.updatedAt))
                    .fontSize(11.5)
                    .fontColor(paletteFor(isDarkNow()).textTertiary)
                }
                .width('100%')

                Row({ space: 10 }) {
                  Text('Restore')
                    .fontSize(13.5)
                    .fontColor(paletteFor(isDarkNow()).accent)
                    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                    .backgroundColor(paletteFor(isDarkNow()).accentSoft)
                    .borderRadius(9)
                    .onClick(() => AppState.I.restoreThread(t.id))
                  if (this.confirmId !== t.id) {
                    Text('Delete forever')
                      .fontSize(13.5)
                      .fontColor(paletteFor(isDarkNow()).danger)
                      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                      .backgroundColor(paletteFor(isDarkNow()).dangerSoft)
                      .borderRadius(9)
                      .onClick(() => {
                        this.confirmId = t.id;
                      })
                  } else {
                    Text('Tap again to delete for good')
                      .fontSize(12.5)
                      .fontColor(paletteFor(isDarkNow()).danger)
                      .padding({ left: 8, right: 8, top: 7, bottom: 7 })
                      .onClick(() => {
                        this.confirmId = '';
                        AppState.I.purgeThread(t.id);
                      })
                  }
                }
                .width('100%')
              }
              .width('100%')
              .padding(12)
              .backgroundColor(paletteFor(isDarkNow()).surface)
              .border({ width: 1, color: paletteFor(isDarkNow()).border })
              .borderRadius(14)
            }
          }, (t: ChatThread) => t.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 14, right: 14 })
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(paletteFor(isDarkNow()).bg)
  }
}
