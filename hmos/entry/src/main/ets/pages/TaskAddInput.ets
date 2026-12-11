import { LengthMetrics } from '@kit.ArkUI';
import { InputAppearance, alpha, defaultInputAppearance } from '../model/Appearance';
import { StyledInputFrame } from './StyledInputFrame';
import { HardwareKeyboard } from './HardwareKeyboard';

@Component
export struct TaskAddInput {
  @Prop theme: InputAppearance = defaultInputAppearance;
  @Prop value: string = '';
  @Prop label: string = '';
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#777184';
  @Prop controlEnabled: boolean = true;
  @Prop hardwareKeyboard: boolean = false;
  @Prop tabOrder: FocusMovement = {};
  fieldId: string = '';
  controller: TextInputController = new TextInputController();
  onInput: (text: string, preview?: PreviewText) => void = (_text: string, _preview?: PreviewText): void => {};
  onSubmit: () => void = (): void => {};
  onRange: (start: number, end: number) => void = (_start: number, _end: number): void => {};
  onFieldFocus: (focused: boolean) => void = (_focused: boolean): void => {};
  onKeyDown: (event: KeyEvent) => boolean = (_event: KeyEvent): boolean => false;

  @State private focused: boolean = false;
  @State private labelWidth: number = 0;
  private readonly contentLeft: number = 18;
  private readonly gapPadding: number = 4;
  private readonly labelRise: number = 5;

  private labelFloats(): boolean {
    return this.focused || this.value.length > 0;
  }

  @Builder
  private Input() {
    TextInput({ text: this.value, placeholder: this.labelFloats() ? '' : this.label, controller: this.controller })
      .id(this.fieldId).accessibilityText(this.label)
      .nextFocus(this.tabOrder)
      .fontFamily(this.fontFamily).fontSize(16).lineHeight(24).fontColor(this.ink)
      .placeholderFont({ size: 12, family: this.fontFamily }).placeholderColor(this.muted)
      .width('100%').height(54).padding({ left: this.contentLeft, right: this.contentLeft, top: 0, bottom: 0 })
      .backgroundColor(Color.Transparent).focusBox({ strokeWidth: LengthMetrics.vp(0) })
      .caretColor(this.theme.accent).selectedBackgroundColor(alpha(this.theme.accent, .22))
      .enabled(this.controlEnabled).enableKeyboardOnFocus(false).enterKeyType(EnterKeyType.Done)
      .customKeyboard(this.hardwareKeyboard ? HardwareKeyboard : undefined)
      .onFocus((): void => { this.focused = true; this.onFieldFocus(true); })
      .onBlur((): void => { this.focused = false; this.onFieldFocus(false); })
      .onKeyPreIme((event: KeyEvent): boolean => this.onKeyDown(event))
      .onChange((text: string, preview?: PreviewText): void => this.onInput(text, preview))
      .onTextSelectionChange((start: number, end: number): void => this.onRange(start, end))
      .onSubmit((): void => this.onSubmit())
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      StyledInputFrame({ theme: this.theme, focused: this.focused, controlEnabled: this.controlEnabled,
        labelGapStart: this.contentLeft - this.gapPadding, labelGapWidth: this.labelFloats() ? this.labelWidth : 0,
        content: (): void => { this.Input(); } })
        .width('100%').margin({ top: this.labelRise })
      if (this.labelFloats()) {
        Text(this.label).fontFamily(this.fontFamily).fontSize(9).lineHeight(10).fontColor(this.muted)
          .width(LayoutPolicy.wrapContent).constraintSize({ maxWidth: '90%' }).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: this.gapPadding, right: this.gapPadding })
          .position({ x: this.contentLeft - this.gapPadding, y: 0 })
          .onAreaChange((_, area: Area): void => { this.labelWidth = Number(area.width); })
          .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
    }.width('100%')
  }
}
