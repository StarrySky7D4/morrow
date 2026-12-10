import { ColorMetrics, FrameCallback, LengthMetrics } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { alpha, defaultInputAppearance, InputAppearance } from '../model/Appearance';
import { StyledInputFrame } from './StyledInputFrame';

export interface StyledSelectOption {
  value: string;
  optionKey: string;
  disabled?: boolean;
}

const optionHeight: number = 48;
const optionGap: number = 2;
const visibleOptions: number = 6;

class SelectFocusFrame extends FrameCallback {
  private readonly run: () => void;
  constructor(run: () => void) { super(); this.run = run; }
  onFrame(_time: number): void {}
  onIdle(_time: number): void { this.run(); }
}

@Component
export struct StyledSelectField {
  @Prop theme: InputAppearance = defaultInputAppearance;
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop options: StyledSelectOption[] = [];
  @Prop selectedKey: string = '';
  @Prop fieldId: string = '';
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#777184';
  @Prop controlEnabled: boolean = true;
  @Prop menuOpen: boolean = false;
  @Prop tabOrder: FocusMovement = {};
  onChoose: (index: number, option: StyledSelectOption) => void = (_index: number, _option: StyledSelectOption): void => {};
  onMenuChanged: (visible: boolean) => void = (_visible: boolean): void => {};

  @State private focused: boolean = false;
  @State private labelWidth: number = 0;
  @State private triggerWidth: number = 0;
  private restoreTriggerFocus: boolean = false;
  private focusPending: boolean = false;
  private focusEpoch: number = 0;
  private readonly labelLeft: number = 10;
  private readonly labelRise: number = 8;

  aboutToDisappear(): void {
    this.restoreTriggerFocus = false;
    this.focusEpoch++;
    if (this.menuOpen) { this.onMenuChanged(false); }
  }

  private requestFocus(id: string, activate: boolean = false): void {
    try {
      const focus = this.getUIContext().getFocusController();
      focus.requestFocus(id);
      if (activate) { focus.activate(true); }
    }
    catch (_) { /* The field can disappear during the popup transition. */ }
  }

  private firstFocusIndex(): number {
    const selected = this.options.findIndex((option: StyledSelectOption): boolean => option.optionKey === this.selectedKey && !option.disabled);
    return selected >= 0 ? selected : this.options.findIndex((option: StyledSelectOption): boolean => !option.disabled);
  }

  private firstVisibleIndex(): number {
    return Math.max(0, Math.min(this.options.length - visibleOptions, this.firstFocusIndex() - 2));
  }

  private menuVisibilityChanged(visible: boolean): void {
    if (visible) { return; }
    this.focusEpoch++;
    this.focusPending = false;
    this.onMenuChanged(false);
    if (this.restoreTriggerFocus && this.controlEnabled) { this.requestFocus(this.fieldId, true); }
    this.restoreTriggerFocus = false;
  }

  private openMenu(): void {
    if (!this.controlEnabled || this.menuOpen) { return; }
    this.restoreTriggerFocus = true;
    this.focusPending = true;
    this.focusEpoch++;
    this.onMenuChanged(true);
  }

  private focusMountedOption(index: number): void {
    if (!this.focusPending || !this.menuOpen || index !== this.firstFocusIndex()) { return; }
    this.focusPending = false;
    const epoch = this.focusEpoch;
    this.getUIContext().postFrameCallback(new SelectFocusFrame((): void => {
      if (epoch === this.focusEpoch && this.controlEnabled && this.menuOpen && index === this.firstFocusIndex()) {
        this.requestFocus(this.fieldId + '-option-' + index);
      }
    }));
  }

  private activated(event: KeyEvent): boolean {
    return event.type === KeyType.Down &&
      (event.keyCode === KeyCode.KEYCODE_ENTER || event.keyCode === KeyCode.KEYCODE_NUMPAD_ENTER ||
        event.keyCode === KeyCode.KEYCODE_SPACE) &&
      !event.getModifierKeyState?.(['Ctrl']) && !event.getModifierKeyState?.(['Alt']) && !event.getModifierKeyState?.(['Shift']);
  }

  private chooseOption(entry: RepeatItem<StyledSelectOption>): void {
    const index = entry.index;
    const option = this.options[index];
    if (this.controlEnabled && this.menuOpen && option && !option.disabled &&
      option.optionKey === entry.item.optionKey && option.value === entry.item.value) {
      this.onChoose(index, option);
      this.onMenuChanged(false);
    }
  }

  @Builder
  private Options() {
    List({ space: optionGap, initialIndex: this.firstVisibleIndex() }) {
      Repeat<StyledSelectOption>(this.options)
        .each((entry: RepeatItem<StyledSelectOption>) => {
          ListItem() {
            Button({ type: ButtonType.Normal }) {
              Text(entry.item.value).fontFamily(this.fontFamily).fontSize(13)
                .fontColor(entry.item.disabled ? this.muted : this.ink)
                .textAlign(TextAlign.Start).width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.id(this.fieldId + '-option-' + entry.index).width('100%').height(optionHeight).padding({ left: 12, right: 12 })
              .enabled(!entry.item.disabled).defaultFocus(entry.item.optionKey === this.selectedKey)
              .borderRadius(this.theme.radius).focusBox({ strokeColor: ColorMetrics.resourceColor(this.theme.accent) })
              .accessibilityRole(AccessibilityRoleType.OPTION).accessibilitySelected(entry.item.optionKey === this.selectedKey)
              .backgroundColor(entry.item.optionKey === this.selectedKey ? alpha(this.theme.accent, .12) : Color.Transparent)
              .onAreaChange((): void => this.focusMountedOption(entry.index))
              .onClick((): void => this.chooseOption(entry))
              .onKeyEvent((event: KeyEvent): boolean => {
                if (!this.activated(event)) { return false; }
                this.chooseOption(entry);
                return true;
              })
          }
        })
        .key((option: StyledSelectOption): string => 'option:' + option.optionKey)
        .virtualScroll({ reusable: false })
    }.id(this.fieldId + '-menu').padding(4).width(this.triggerWidth)
      .height(Math.min(visibleOptions, this.options.length) * (optionHeight + optionGap) + 8 - optionGap)
      .cachedCount(2).scrollBar(BarState.Auto).edgeEffect(EdgeEffect.None)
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
      .onClick((): void => this.openMenu())
      .onKeyEvent((event: KeyEvent): boolean => {
        if (!this.activated(event)) { return false; }
        this.openMenu();
        return true;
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
