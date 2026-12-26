// Icon: renders one symbol from the Android-parity Lucide set (theme/SymIcons.ets).
//
// Why a hand-rolled Path renderer instead of Image/SymbolGlyph:
//   - Android draws these with Compose ImageVector (24x24 viewport, 1.55 stroke,
//     round caps/joins). HarmonyOS has no built-in equivalent of that set, and
//     SymbolGlyph (HarmonyOS symbols) looks different.
//   - The 24-unit viewport is kept and the whole glyph is scaled by transform, so
//     stroke widths scale with the icon exactly like Android's dp sizing does.
//
// Usage:
//   Icon({ name: 'Settings', iconSize: 20, tint: Palette.ink })
//   Icon({ name: 'StarFill', iconSize: 16, tint: '#f5a623' })
//
// NOTE: `iconSize` is deliberately not called `size` — a custom component property
// named `size` collides with CustomComponent.size (known ArkTS trap, see memory).

import { SYM_ICONS, SYM_VIEWPORT, SymLayer } from '../theme/SymIcons';

@Component
export struct Icon {
  @Prop name: string = '';
  /** Rendered edge length in vp (Android: 24dp glyphs are usually drawn at 16-22dp). */
  @Prop iconSize: number = 18;
  /** Stroke and fill colour. */
  @Prop tint: string = '#000000';
  /** 0 = use each layer's own stroke width (Android default). */
  @Prop strokeWidth: number = 0;

  private layers(): SymLayer[] {
    const found: SymLayer[] | undefined = SYM_ICONS.get(this.name);
    return found === undefined ? [] : found;
  }

  private layerKey(l: SymLayer, i: number): string {
    return `${i}:${l.kind}:${l.width}:${l.d.length}`;
  }

  private strokeOf(l: SymLayer): string {
    return l.kind === 2 ? '#00000000' : this.tint;
  }

  private strokeOpacityOf(l: SymLayer): number {
    return l.kind === 2 || l.kind === 3 ? 0 : 1;
  }

  private strokeWidthOf(l: SymLayer): number {
    return this.strokeWidth > 0 ? this.strokeWidth : l.width;
  }

  private fillOf(l: SymLayer): string {
    return l.kind === 0 ? '#00000000' : this.tint;
  }

  private fillOpacityOf(l: SymLayer): number {
    if (l.kind === 0) {
      return 0;
    }
    return l.kind === 3 ? l.alpha : 1;
  }

  build() {
    Stack() {
      Stack() {
        ForEach(this.layers(), (l: SymLayer, i: number) => {
          Path()
            .commands(l.d)
            .width(SYM_VIEWPORT)
            .height(SYM_VIEWPORT)
            .stroke(this.strokeOf(l))
            .strokeOpacity(this.strokeOpacityOf(l))
            .strokeWidth(this.strokeWidthOf(l))
            .strokeLineCap(LineCapStyle.Round)
            .strokeLineJoin(LineJoinStyle.Round)
            .fill(this.fillOf(l))
            .fillOpacity(this.fillOpacityOf(l))
            .antiAlias(true)
        }, (l: SymLayer, i: number) => this.layerKey(l, i))
      }
      .width(SYM_VIEWPORT)
      .height(SYM_VIEWPORT)
      .scale({
        x: this.iconSize / SYM_VIEWPORT,
        y: this.iconSize / SYM_VIEWPORT,
        centerX: '50%',
        centerY: '50%'
      })
    }
    .width(this.iconSize)
    .height(this.iconSize)
    .alignContent(Alignment.Center)
  }
}
