import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppState } from '../state/AppState';

const TAG = 'Alma';
const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    try {
      const isDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      AppStorage.setOrCreate('almaSystemDark', isDark);
      AppStorage.setOrCreate('almaRev', 0);
      AppStorage.setOrCreate('almaThemeTick', Date.now());
      AppStorage.setOrCreate('almaPendingLink', '');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'onCreate storage init failed');
    }
    this.handleWant(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.handleWant(want);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const isDark = newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    try {
      AppStorage.setOrCreate('almaSystemDark', isDark);
      AppStorage.setOrCreate('almaThemeTick', Date.now());
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'onConfigurationUpdate failed');
    }
  }

  private handleWant(want: Want): void {
    const uri = want.uri;
    if (uri !== undefined && uri !== null && uri.toLowerCase().startsWith('alma://')) {
      try {
        AppStorage.setOrCreate('almaPendingLink', uri);
        AppState.I.bump();
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'pending link failed');
      }
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // QA-BUG-007: shrink the page when the soft keyboard opens (default OFFSET
    // moves the whole page up, hiding the chat header and message list).
    try {
      windowStage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'setKeyboardAvoidMode(RESIZE) failed');
    }
    windowStage.loadContent('pages/Index', (err) => {
      if (err !== null && err !== undefined && err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}d', err.code);
      }
    });
  }
}
