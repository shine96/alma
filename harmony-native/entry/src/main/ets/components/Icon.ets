// Icon: renders one symbol from the Android-parity Lucide set (theme/SymIcons.ets).
//
// Why a hand-rolled Path renderer instead of Image/SymbolGlyph:
//   - Android draws these with Compose ImageVector (24x24 viewport, 1.55 stroke,
//     round caps/joins). HarmonyOS has no built-in equivalent of that set, and
//     SymbolGlyph (HarmonyOS symbols) looks different.
//   - The 24-unit viewport is kept and mapped onto the glyph box in one step
//     with Shape.viewPort, so geometry and stroke widths scale together exactly
//     like Android's dp sizing does.
//   - Size semantics match Android's Sym(name, size): the glyph is drawn at
//     size * SYM_CANVAS (1.35, circle glyphs 1.15, chevron.up/down 2.15) inside a
//     box of size * SYM_BOX (1.25) — see design/Sym.kt:237-296. Passing the same
//     `size` value as the Android call site therefore gives the same pixels.
//
// Usage:
//   Icon({ name: 'Settings', iconSize: 20, tint: Palette.ink })
//   Icon({ name: 'StarFill', iconSize: 16, tint: '#f5a623' })
//
// NOTE: `iconSize` is deliberately not called `size` — a custom component property
// named `size` collides with CustomComponent.size (known ArkTS trap, see memory).

import { SYM_ICONS, SYM_VIEWPORT, SymLayer } from '../theme/SymIcons';

/** design/Sym.kt:237-260 — the box the symbol reserves. */
const SYM_BOX: number = 1.25;
/** design/Sym.kt:246-260 — glyph canvas: normal, circle glyphs, V chevrons. */
const SYM_CANVAS: number = 1.35;
const SYM_CANVAS_CIRCLE: number = 1.15;
const SYM_CANVAS_VCHEVRON: number = 2.15;

@Component
export struct Icon {
  @Prop name: string = '';
  /** Android `Sym(name, size)` size in vp: the glyph is drawn at size * SYM_CANVAS. */
  @Prop iconSize: number = 18;
  /** Stroke and fill colour. */
  @Prop tint: string = '#000000';
  /** 0 = use each layer's own stroke width (Android default). */
  @Prop strokeWidth: number = 0;

  /** design/Sym.kt:280 — circle glyphs get a tighter canvas. */
  private isCircleGlyph(): boolean {
    return this.name === 'Circle' || this.name === 'Target' || this.name.startsWith('Circle');
  }

  /** design/Sym.kt:290 — the canvas multiplier for this glyph. */
  private canvas(): number {
    if (this.isCircleGlyph()) {
      return SYM_CANVAS_CIRCLE;
    }
    if (this.name === 'ChevronDown' || this.name === 'ChevronUp') {
      return SYM_CANVAS_VCHEVRON;
    }
    return SYM_CANVAS;
  }

  /** Outer box edge: Android's Box(Modifier.size(size * SYM_BOX)). */
  private boxSize(): number {
    return this.iconSize * SYM_BOX;
  }

  /** Glyph edge: Android's requiredSize(size * canvas). */
  private glyphSize(): number {
    return this.iconSize * this.canvas();
  }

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

  /** Layout footprint: never smaller than the glyph, or the parent constraint shrinks it. */
  private layoutSize(): number {
    const box: number = this.boxSize();
    const glyph: number = this.glyphSize();
    return glyph > box ? glyph : box;
  }

  build() {
    Stack() {
      // Shape.viewPort maps the 24-unit glyph space onto the glyphSize square in one
      // step (geometry and stroke widths scale together). The earlier
      // 24vp-Stack + transform-scale approach was clamped by the parent constraint
      // whenever glyphSize < 24, which made send/stop/search/chevron/star stay small.
      Shape() {
        ForEach(this.layers(), (l: SymLayer, i: number) => {
          Path()
            .commands(l.d)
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
      .viewPort({ x: 0, y: 0, width: SYM_VIEWPORT, height: SYM_VIEWPORT })
      .width(this.glyphSize())
      .height(this.glyphSize())
    }
    .width(this.layoutSize())
    .height(this.layoutSize())
    .alignContent(Alignment.Center)
  }
}
