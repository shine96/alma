// Colour tokens for light and dark mode. The system dark flag lives in
// AppStorage ('almaSystemDark'), set by EntryAbility from the ability's
// colour mode and kept current in onConfigurationUpdate.

export interface Palette {
  bg: string;
  sidebarBg: string;
  surface: string;
  surfaceAlt: string;
  border: string;
  text: string;
  textSecondary: string;
  textTertiary: string;
  accent: string;
  accentSoft: string;
  onAccent: string;
  bubbleUser: string;
  bubbleUserText: string;
  codeBg: string;
  codeText: string;
  codeBorder: string;
  danger: string;
  dangerSoft: string;
  ok: string;
  warn: string;
  overlay: string;
  inputBg: string;
  selected: string;
}

const LIGHT: Palette = {
  bg: '#FFFFFF',
  sidebarBg: '#F7F7F9',
  surface: '#FFFFFF',
  surfaceAlt: '#F2F3F5',
  border: '#E4E6EB',
  text: '#17181C',
  textSecondary: '#5F6470',
  textTertiary: '#9AA0AC',
  accent: '#4F46E5',
  accentSoft: '#ECECFE',
  onAccent: '#FFFFFF',
  bubbleUser: '#ECECFE',
  bubbleUserText: '#17181C',
  codeBg: '#F5F5F7',
  codeText: '#1F2328',
  codeBorder: '#E4E6EB',
  danger: '#D92D20',
  dangerSoft: '#FEECEA',
  ok: '#12A150',
  warn: '#C27803',
  overlay: '#66000000',
  inputBg: '#FFFFFF',
  selected: '#E9EAF7',
};

const DARK: Palette = {
  bg: '#101114',
  sidebarBg: '#15161A',
  surface: '#191B20',
  surfaceAlt: '#23252C',
  border: '#2B2E37',
  text: '#ECEDF0',
  textSecondary: '#9BA1AE',
  textTertiary: '#6E7480',
  accent: '#8B90FF',
  accentSoft: '#2A2C55',
  onAccent: '#FFFFFF',
  bubbleUser: '#2A2C55',
  bubbleUserText: '#ECEDF0',
  codeBg: '#16181D',
  codeText: '#E6E8EC',
  codeBorder: '#2B2E37',
  danger: '#FF6B5E',
  dangerSoft: '#3A1D1A',
  ok: '#3DD68C',
  warn: '#F5A524',
  overlay: '#99000000',
  inputBg: '#191B20',
  selected: '#26283A',
};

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
