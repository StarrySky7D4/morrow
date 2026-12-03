import { SymbolGlyphModifier } from '@kit.ArkUI';
import { alpha, defaultInputAppearance, InputAppearance } from '../model/Appearance';
import { StyledInputFrame } from './StyledInputFrame';

@Component
export struct StyledSelectField {
  @Prop theme: InputAppearance = defaultInputAppearance;
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop options: SelectOption[] = [];
  @Prop selectedIndex: number = -1;
  @Prop fieldId: string = '';
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#777184';
  @Prop controlEnabled: boolean = true;
  onChoose: (index: number) => void = (_index: number): void => {};

  @State private focused: boolean = false;
  @State private labelWidth: number = 0;
  private readonly labelLeft: number = 10;
  private readonly labelRise: number = 8;

  @Builder
  private Trigger() {
    Stack({ alignContent: Alignment.End }) {
      Select(this.options).selected(this.selectedIndex).value(this.value)
        .width('100%').height(54).padding({ left: 14, right: 14 })
        .backgroundColor(Color.Transparent).borderRadius(this.theme.radius)
        .font({ size: 13, family: this.fontFamily }).fontColor(this.controlEnabled ? this.ink : this.muted)
        .arrowModifier(new SymbolGlyphModifier().fontColor([Color.Transparent]))
        .menuBackgroundColor(this.theme.surface).optionWidth(OptionWidthMode.FIT_TRIGGER)
        .optionFont({ size: 13, family: this.fontFamily }).optionFontColor(this.ink)
        .selectedOptionFont({ size: 13, family: this.fontFamily }).selectedOptionFontColor(this.ink)
        .selectedOptionBgColor(alpha(this.theme.accent, .12))
        .accessibilityText(this.label + ' · ' + this.value).id(this.fieldId).enabled(this.controlEnabled)
        .onFocus((): void => { this.focused = true; }).onBlur((): void => { this.focused = false; })
        .onSelect((index: number): void => this.onChoose(index))
      Text(String.fromCodePoint(0xe098)).fontFamily('MorrowIcons').fontSize(24).fontColor(this.muted)
        .margin({ right: 9 }).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }.width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      StyledInputFrame({ theme: this.theme, controlEnabled: this.controlEnabled, focused: this.focused,
        labelGapStart: this.labelLeft, labelGapWidth: this.labelWidth, content: (): void => { this.Trigger(); } })
        .width('100%').margin({ top: this.labelRise })
      Text(this.label).fontFamily(this.fontFamily).fontSize(12).lineHeight(16).fontColor(this.muted)
        .width(LayoutPolicy.wrapContent).constraintSize({ maxWidth: '90%' }).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 4, right: 4 }).position({ x: this.labelLeft, y: 0 })
        .onAreaChange((_, area: Area): void => { this.labelWidth = Number(area.width); })
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }.width('100%')
  }
}
