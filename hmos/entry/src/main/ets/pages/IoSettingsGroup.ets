import { GlassPaint } from './GlassMaterialMotion';
import { SettingsGlassPanel } from './SettingsGlassPanel';

export interface IoPanelStyle {
  paint: GlassPaint;
  blurRadius: number;
  dark: boolean;
  motion: boolean;
}

@Component
export struct IoSettingsGroup {
  @Prop groupId: string = '';
  @Prop panel: IoPanelStyle | undefined = undefined;
  @BuilderParam content: () => void;

  @Builder
  private GroupContent() {
    Column({ space: 10 }) {
      this.content()
    }.width('100%').alignItems(HorizontalAlign.Start).padding(20)
  }

  build() {
    if (this.panel) {
      SettingsGlassPanel({ paint: this.panel.paint, blurRadius: this.panel.blurRadius,
        corner: this.panel.paint.radius, dark: this.panel.dark, motion: this.panel.motion,
        panelId: 'io-group:' + this.groupId, content: (): void => { this.GroupContent() } })
    } else {
      this.content()
    }
  }
}
