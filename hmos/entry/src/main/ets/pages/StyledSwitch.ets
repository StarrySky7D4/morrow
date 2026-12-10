import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import { InputAppearance, alpha, defaultInputAppearance } from '../model/Appearance';
import { SwitchPaint, switchPaint } from '../model/SwitchPaint';
import { InsetPaint, RecessedGlassRelief } from './RecessedGlassRelief';

const trackWidth: number = 52;
const trackHeight: number = 32;
const targetWidth: number = 60;
const targetHeight: number = 48;
const thumbRadius: number = 12;
const trackRadius: number = 16;

@Component
export struct StyledSwitch {
  @Prop @Watch('syncValue') checked: boolean = false;
  @Prop controlEnabled: boolean = true;
  @Prop theme: InputAppearance = defaultInputAppearance;
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#777184';
  @Prop paletteBackground: string = '#F9F8FC';
  @Prop controlId: string = '';
  @Prop title: string = '';
  @Prop detail: string = '';
  @Prop fontFamily: string = 'HarmonyOS Sans';
  @Prop titleSize: number = 12;
  @Prop detailSize: number = 10;
  @Prop tile: boolean = false;
  @Prop dense: boolean = false;
  @Prop motion: boolean = true;
  onChange: (value: boolean) => void = (_value: boolean): void => {};
  @State private nativeChecked: boolean = false;
  @State private touched: boolean = false;
  @State private hovered: boolean = false;

  aboutToAppear(): void { this.syncValue(); }
  private syncValue(): void { this.nativeChecked = this.checked; }

  private request(value: boolean): void {
    try {
      if (this.controlEnabled && value !== this.checked) { this.onChange(value); }
    } finally {
      // The parent owns confirmed settings. A rejected or delayed request must
      // leave the native checked state on the same value as the painted track.
      this.syncValue();
    }
  }

  private paint(): SwitchPaint {
    return switchPaint(this.theme, this.paletteBackground, this.ink, this.muted, this.checked, this.controlEnabled);
  }

  private inset(): InsetPaint | undefined {
    const paint = this.paint();
    if (paint.recess <= 0) { return undefined; }
    return {
      shade: 'rgba(0,0,0,' + ((.23 + .27 * paint.darkness) * paint.recess) + ')',
      light: 'rgba(255,255,255,' + ((.80 - .68 * paint.darkness) * paint.recess) + ')',
      shift: paint.insetDepth,
      blur: 3,
    };
  }

  @Builder
  private ToggleControl() {
    Stack({ alignContent: Alignment.Center }) {
      Stack() {
        if (this.inset()) {
          RecessedGlassRelief({ radius: trackRadius, insetPaint: this.inset() })
        }
      }.width(trackWidth).height(trackHeight).id(this.controlId + ':track')
        .backgroundColor(this.paint().track).borderRadius(trackRadius)
        .border({ width: this.paint().outlineWidth, color: this.paint().outline })
        .animation({ duration: this.motion ? 180 : 0, curve: Curve.EaseOut })
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no-hide-descendants')
      Toggle({ type: ToggleType.Switch, isOn: $$this.nativeChecked })
        .id(this.controlId).width(trackWidth).height(trackHeight).padding(0)
        .selectedColor(Color.Transparent)
        .switchStyle({ pointRadius: thumbRadius, trackBorderRadius: trackRadius, unselectedColor: Color.Transparent,
          pointColor: this.paint().thumb })
        .responseRegion({ x: -4, y: -8, width: targetWidth, height: targetHeight })
        .focusBox({ margin: LengthMetrics.vp(2), strokeWidth: LengthMetrics.vp(1.5),
          strokeColor: ColorMetrics.resourceColor(this.theme.accent) })
        .accessibilityText(this.title).accessibilityDescription(this.detail)
        .enabled(this.controlEnabled)
        .onChange((value: boolean): void => this.request(value))
        .onTouch((event: TouchEvent): void => {
          if (event.type === TouchType.Down) { this.touched = true; }
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.touched = false; }
        })
      if (this.paint().glyph) {
        Text(String.fromCodePoint(this.paint().glyph)).fontFamily('MorrowIcons').fontSize(14)
          .fontColor(this.paint().glyphColor).width(20).height(22).textAlign(TextAlign.Center)
          .translate({ x: (this.checked ? 1 : -1) * (trackWidth - trackHeight) / 2 })
          .opacity(this.touched ? 0 : 1).animation({ duration: this.motion ? 180 : 0, curve: Curve.EaseOut })
          .id(this.controlId + ':glyph').hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      }
    }.width(targetWidth).height(targetHeight)
  }

  build() {
    Row({ space: 12 }) {
      if (this.tile) {
        Column({ space: 3 }) {
          Text(this.title).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(this.titleSize)
            .fontColor(this.ink).width('100%')
          if (this.detail) {
            Text(this.detail).fontFamily(this.fontFamily || 'HarmonyOS Sans').fontSize(this.detailSize)
              .fontColor(this.muted).width('100%')
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1).padding({ top: 8, bottom: 8 })
          .borderRadius(this.theme.radius).constraintSize({ minHeight: this.dense ? 56 : 64 })
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.hovered && this.controlEnabled ? alpha(this.theme.accent, .06) : Color.Transparent)
          .id(this.controlId + ':label').accessibilityLevel('no-hide-descendants')
          .onHover((hover: boolean): void => { this.hovered = hover; })
          .onClick(() => this.request(!this.checked))
      }
      this.ToggleControl()
    }.width(this.tile ? '100%' : targetWidth).constraintSize({ minHeight: this.tile ? (this.dense ? 56 : 64) : targetHeight })
  }
}
