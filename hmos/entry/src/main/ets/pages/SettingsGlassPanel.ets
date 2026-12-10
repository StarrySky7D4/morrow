import { GlassMaterialRim, GlassPaint } from './GlassMaterialMotion';
import { GlassShadows } from './GlassShadows';

@Component
export struct SettingsGlassPanel {
  @Prop paint: GlassPaint | undefined = undefined;
  @Prop blurRadius: number = 0;
  @Prop corner: number = 20;
  @Prop dark: boolean = false;
  @Prop motion: boolean = true;
  @Prop panelId: string = '';
  @BuilderParam content: () => void;
  @State private panelWidth: number = 0;
  @State private panelHeight: number = 0;

  @Builder
  private PaintEdges() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.paint && this.panelWidth > 0 && this.panelHeight > 0) {
        GlassShadows({ panelWidth: this.panelWidth, panelHeight: this.panelHeight,
          corner: this.corner, shadows: this.paint.shadows })
        // The Flutter border is part of the decoration and does not inset the child.
        Stack() {}.width(this.panelWidth).height(this.panelHeight).borderRadius(this.corner)
          .border(this.paint.border).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        GlassMaterialRim({ dark: this.dark, radius: this.corner, intensity: this.paint.liquid, motion: this.motion })
      }
    }.width(this.panelWidth).height(this.panelHeight).clip(false).hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    if (this.paint) {
      Column() {
        Column() { this.content() }.width('100%').borderRadius(this.corner).clip(true)
      }.width('100%').borderRadius(this.corner).backdropBlur(this.blurRadius).linearGradient(this.paint.gradient)
        .id(this.panelId).overlay(this.PaintEdges())
        .onAreaChange((_, area: Area) => {
          const width = Number(area.width), height = Number(area.height);
          if (this.panelWidth !== width) { this.panelWidth = width; }
          if (this.panelHeight !== height) { this.panelHeight = height; }
        })
    }
  }
}
