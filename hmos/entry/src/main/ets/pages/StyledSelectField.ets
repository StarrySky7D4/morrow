import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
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
  @Prop menuOpen: boolean = false;
  @Prop tabOrder: FocusMovement = {};
  onChoose: (index: number) => void = (_index: number): void => {};
  onMenuChanged: (visible: boolean) => void = (_visible: boolean): void => {};

  @State private focused: boolean = false;
  @State private labelWidth: number = 0;
  @State private triggerWidth: number = 0;
  private restoreTriggerFocus: boolean = false;
  private readonly labelLeft: number = 10;
  private readonly labelRise: number = 8;

  aboutToDisappear(): void {
    this.restoreTriggerFocus = false;
    if (this.menuOpen) { this.onMenuChanged(false); }
  }

  private requestFocus(id: string): void {
    try { this.getUIContext().getFocusController().requestFocus(id); }
    catch (_) { /* The field can disappear during the popup transition. */ }
  }

  private menuVisibilityChanged(visible: boolean): void {
    if (visible) {
      if (this.menuOpen && this.options.length > 0) {
        const index = this.selectedIndex >= 0 ? this.selectedIndex : 0;
        this.requestFocus(this.fieldId + '-option-' + index);
      }
      return;
    }
    this.onMenuChanged(false);
    if (this.restoreTriggerFocus && this.controlEnabled) { this.requestFocus(this.fieldId); }
    this.restoreTriggerFocus = false;
  }

  @Builder
  private Options() {
    Column({ space: 2 }) {
      ForEach(this.options, (option: SelectOption, index: number) => {
        Button({ type: ButtonType.Normal }) {
          Text(option.value).fontFamily(this.fontFamily).fontSize(13).fontColor(this.ink)
            .textAlign(TextAlign.Start).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.id(this.fieldId + '-option-' + index).width('100%').height(48).padding({ left: 12, right: 12 })
          .borderRadius(this.theme.radius).focusBox({ strokeColor: ColorMetrics.resourceColor(this.theme.accent) })
          .accessibilityRole(AccessibilityRoleType.OPTION).accessibilitySelected(index === this.selectedIndex)
          .backgroundColor(index === this.selectedIndex ? alpha(this.theme.accent, .12) : Color.Transparent)
          .onClick((): void => {
            if (this.controlEnabled && this.menuOpen) {
              this.onChoose(index);
              this.onMenuChanged(false);
            }
          })
      }, (_option: SelectOption, index: number): string => index.toString())
    }.id(this.fieldId + '-menu').padding(4).width(this.triggerWidth)
      .accessibilityRole(AccessibilityRoleType.MENU).focusScopeId(this.fieldId + '-options', true, false)
  }

  @Builder
  private Trigger() {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Text(this.value).fontFamily(this.fontFamily).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.controlEnabled ? this.ink : this.muted).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text(String.fromCodePoint(0xe098)).fontFamily('MorrowIcons').fontSize(24).fontColor(this.muted)
          .accessibilityLevel('no')
      }.width('100%')
    }.width('100%').height(54).padding({ left: 14, right: 9 })
      .backgroundColor(Color.Transparent).borderRadius(this.theme.radius)
      .accessibilityText(this.label + ' · ' + this.value).accessibilityRole(AccessibilityRoleType.SELECT)
      .id(this.fieldId).enabled(this.controlEnabled).focusBox({ strokeWidth: LengthMetrics.vp(0) })
      .nextFocus(this.tabOrder)
      .onAreaChange((_, area: Area): void => { this.triggerWidth = Number(area.width); })
      .onFocus((): void => { this.focused = true; }).onBlur((): void => { this.focused = false; })
      .onClick((): void => {
        this.restoreTriggerFocus = true;
        this.onMenuChanged(true);
      })
      .bindPopup(this.menuOpen && this.controlEnabled, { builder: this.Options, placement: Placement.BottomLeft,
        width: this.triggerWidth, radius: this.theme.radius, popupColor: this.theme.surface,
        enableArrow: false, focusable: true, backgroundBlurStyle: BlurStyle.NONE, borderWidth: 0, outlineWidth: 0,
        onStateChange: (event): void => this.menuVisibilityChanged(event.isVisible) })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      StyledInputFrame({ theme: this.theme, controlEnabled: this.controlEnabled, focused: this.focused || this.menuOpen,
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
