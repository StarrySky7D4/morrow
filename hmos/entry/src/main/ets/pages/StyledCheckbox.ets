import { InputAppearance, ReliefFrame, alpha, contrast, defaultInputAppearance, reliefFrame, visualStyles } from '../model/Appearance';
import { InsetPaint, RecessedGlassRelief } from './RecessedGlassRelief';

@Component
export struct StyledCheckbox {
  @Prop checked: boolean = false;
  @Prop controlEnabled: boolean = true;
  @Prop theme: InputAppearance = defaultInputAppearance;
  @Prop muted: string = '#81798F';
  @BuilderParam control: () => void;

  private frame(): ReliefFrame {
    return this.theme.relief ?? reliefFrame(this.theme.style, this.theme.depth, this.theme.dark, this.theme.surface);
  }

  private radius(): number {
    const flat = this.frame().weights[visualStyles.indexOf('flat')];
    return 2 * flat + (this.theme.radius * 5 / 13) * (1 - flat);
  }

  private checkboxStrokeWidth(): number {
    const weights = this.frame().weights;
    return this.checked ? 0 : 1 + .5 * weights[visualStyles.indexOf('neumorphism')] +
      weights[visualStyles.indexOf('flat')] + weights[visualStyles.indexOf('brutalist')] +
      .6 * weights[visualStyles.indexOf('industrial')];
  }

  private controlColor(color: string): string {
    if (this.controlEnabled) { return color; }
    const hasAlpha = color.length === 9;
    return alpha(hasAlpha ? '#' + color.slice(3) : color, (hasAlpha ? parseInt(color.slice(1, 3), 16) / 255 : 1) * .38);
  }

  private inset(): InsetPaint | undefined {
    const frame = this.frame();
    const strength = frame.weights[visualStyles.indexOf('neumorphism')] * Math.min(1, frame.depth) *
      (this.controlEnabled ? 1 : .38);
    if (strength <= 0) { return undefined; }
    return {
      shade: `rgba(0,0,0,${(.24 + .26 * frame.darkness) * strength})`,
      light: `rgba(255,255,255,${(.8 - .64 * frame.darkness) * strength})`,
      shift: 1.5 * Math.min(2, frame.depth),
      blur: 2.5
    };
  }

  build() {
    Stack() {
      Stack() {
        if (this.inset()) {
          RecessedGlassRelief({ radius: this.radius(), insetPaint: this.inset() })
        }
        if (this.checked) {
          Text(String.fromCodePoint(0xe156)).fontFamily('MorrowIcons').fontSize(15)
            .fontColor(contrast(this.theme.accent, '#FFFFFF') >= contrast(this.theme.accent, '#000000') ?
              '#FFFFFF' : '#000000')
        }
      }.width(18).height(18).borderRadius(this.radius()).border({
        width: this.checkboxStrokeWidth(),
        color: this.controlColor(this.theme.style === 'flat' ? this.muted : this.theme.line)
      }).backgroundColor(this.checked ? this.controlColor(this.theme.accent) : Color.Transparent)
        .clip(true).hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
      this.control()
    }.width(36).height(40)
  }
}
