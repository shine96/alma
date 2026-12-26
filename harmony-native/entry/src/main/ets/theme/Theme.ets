// Colour + metric tokens, ported 1:1 from android-native
// (design/Theme.kt → Theme.Palette / P / Status / Radius / Spacing).
// The system dark flag lives in AppStorage ('almaSystemDark'), set by
// EntryAbility from the ability's colour mode and kept current in
// onConfigurationUpdate.

export interface Palette {
  bg: string;              // Palette.background
  sidebarBg: string;       // P.grouped
  surface: string;         // Palette.card
  surfaceAlt: string;      // Palette.secondary / muted (pill)
  border: string;          // Palette.border (--line)
  text: string;            // Palette.foreground
  textSecondary: string;   // Palette.mutedForeground
  textTertiary: string;    // Text.tertiary = mutedForeground @ 70%
  accent: string;          // Palette.primary (graphite)
  accentSoft: string;      // Palette.secondary (pill)
  onAccent: string;        // Palette.primaryForeground
  bubbleUser: string;      // Palette.chatUser
  bubbleUserText: string;  // Palette.chatUserForeground
  codeBg: string;          // P.codeBlock
  codeText: string;        // Palette.foreground
  codeBorder: string;      // P.codeEdge
  danger: string;          // Palette.destructive
  dangerSoft: string;      // destructive @ 10%
  ok: string;              // Status.done
  warn: string;            // Status.waiting
  overlay: string;
  inputBg: string;         // Surface.composer = muted
  selected: string;        // P.selection
  // --- tokens added for Android parity ---
  star: string;            // Status.star
  fg2: string;             // P.fg2
  ctlFg: string;           // P.ctlFg
  line2: string;           // P.line2
  pillHover: string;       // P.pillHover
  surfaceCard: string;     // P.surfaceCard
  surfaceCardPicked: string; // P.surfaceCardPicked
}

const LIGHT: Palette = {
  bg: '#FFFFFF',
  sidebarBg: '#F4F4F6',
  surface: '#FFFFFF',
  surfaceAlt: '#F1F1F4',
  border: '#E3E3E8',
  text: '#1C1C21',
  textSecondary: '#85858D',
  textTertiary: '#B385858D',
  accent: '#45474E',
  accentSoft: '#F1F1F4',
  onAccent: '#FFFFFF',
  bubbleUser: '#F1F1F4',
  bubbleUserText: '#1C1C21',
  codeBg: '#F9F9FB',
  codeText: '#1C1C21',
  codeBorder: '#ECECF0',
  danger: '#D64545',
  dangerSoft: '#1AD64545',
  ok: '#5B8A74',
  warn: '#AE7D53',
  overlay: '#66000000',
  inputBg: '#F1F1F4',
  selected: '#ECECEF',
  star: '#C9923A',
  fg2: '#4B4B53',
  ctlFg: '#63636B',
  line2: '#ECECF0',
  pillHover: '#E9E9EE',
  surfaceCard: '#F4F4F6',
  surfaceCardPicked: '#E9E9EE',
};

const DARK: Palette = {
  bg: '#1A1A1E',
  sidebarBg: '#1A1A1E',
  surface: '#232327',
  surfaceAlt: '#2D2D33',
  border: '#333339',
  text: '#EDEDF1',
  textSecondary: '#8B8B94',
  textTertiary: '#B38B8B94',
  accent: '#C6C8CE',
  accentSoft: '#2D2D33',
  onAccent: '#17181B',
  bubbleUser: '#2D2D33',
  bubbleUserText: '#EDEDF1',
  codeBg: '#1F1F23',
  codeText: '#EDEDF1',
  codeBorder: '#2C2C32',
  danger: '#F28B82',
  dangerSoft: '#1AF28B82',
  ok: '#7BA791',
  warn: '#CBA887',
  overlay: '#99000000',
  inputBg: '#2D2D33',
  selected: '#2F3035',
  star: '#C99A4C',
  fg2: '#B9B9C1',
  ctlFg: '#A1A1AA',
  line2: '#2C2C32',
  pillHover: '#36363D',
  surfaceCard: '#232327',
  surfaceCardPicked: '#2D2D33',
};

/** Theme.Radius (dp == vp). */
export class Radius {
  static readonly bubble: number = 20;
  static readonly composer: number = 22;
  static readonly code: number = 12;
  static readonly chip: number = 14;
  static readonly card: number = 26;     // ThreadsView.kt:1444 cardShape
  static readonly row: number = 12;      // ThreadsView.kt:1847 sidebar selected row
  static readonly button: number = 14;   // PairingView.kt:66 ProminentButton
  static readonly appIcon: number = 22;  // PairingView.kt:53 app icon clip
}

/** Theme.Spacing (dp == vp). */
export class Space {
  static readonly gutter: number = 16;
  static readonly messageGap: number = 18;
}

export function isDarkNow(): boolean {
  try {
    const v = AppStorage.get<boolean>('almaSystemDark');
    return v === true;
  } catch (err) {
    return false;
  }
}

export function paletteFor(dark: boolean): Palette {
  return dark ? DARK : LIGHT;
}

export function currentPalette(): Palette {
  return paletteFor(isDarkNow());
}
