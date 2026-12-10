import { InputAppearance, alpha, defaultInputAppearance, inputBorderPaint } from '../model/Appearance';
import { RecessedGlassRelief } from './RecessedGlassRelief';

@Component
export struct StyledInputFrame {
  @Prop theme: InputAppearance = defaultInputAppearance;
  @Prop focused: boolean = false;
  @Prop controlEnabled: boolean = true;
  @Prop errorColor: string = '';
  @Prop labelGapStart: number = 0;
  @Prop labelGapWidth: number = 0;
  @BuilderParam content: () => void;
  @State private frameWidth: number = 0;
  @State private frameHeight: number = 0;

  private measure(area: Area): void {
    const width = Number(area.width), height = Number(area.height);
    if (Number.isFinite(width) && Number.isFinite(height) && (width !== this.frameWidth || height !== this.frameHeight)) {
      this.frameWidth = width;
      this.frameHeight = height;
    }
  }

  @Builder
  private inputDecoration() {
    if (this.frameWidth > 0 && this.frameHeight > 0) {
      Stack() {
        RecessedGlassRelief({ style: this.theme.style, depth: this.theme.depth, dark: this.theme.dark, radius: this.theme.radius,
          frame: this.theme.relief, inputBorder: inputBorderPaint(this.theme, this.focused, this.controlEnabled, this.errorColor),
          controlEnabled: this.controlEnabled,
          labelGapStart: this.labelGapStart, labelGapWidth: this.labelGapWidth })
      }.width(this.frameWidth).height(this.frameHeight).position({ x: 0, y: 0 }).clip(true)
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.inputDecoration()
      this.content()
    }.backgroundColor(alpha(this.theme.surface, .13)).borderRadius(this.theme.radius).clip(true)
      .onAreaChange((_, area: Area) => this.measure(area))
  }
}
