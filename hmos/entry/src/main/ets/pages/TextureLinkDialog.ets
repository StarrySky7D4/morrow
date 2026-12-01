import { KeyboardAvoidMode as PageKeyboardAvoidMode } from '@kit.ArkUI';
import { OnlineTextureSource, TextureKind, textureFromLink } from '../model/TextureSource';
import { uiText } from '../model/UiStrings';

const kinds: TextureKind[] = ['image', 'gif', 'video'];
const labels: string[] = ['图片', 'GIF 动图', '视频'];

@Component
export struct TextureLinkDialog {
  @Prop locale: string = 'zh';
  @Prop fontFamily: string = '';
  @Prop ink: string = '#272332';
  @Prop muted: string = '#615B70';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#13302D43';
  @Prop fieldFill: string = '#21FFFFFF';
  @Prop radius: number = 12;
  @State address: string = '';
  @State kind: TextureKind = 'image';
  @State invalid: boolean = false;
  @State addressFocused: boolean = false;
  onCancel: () => void = (): void => {};
  onApply: (source: OnlineTextureSource) => void = (_source: OnlineTextureSource): void => {};
  private previousKeyboardMode: PageKeyboardAvoidMode = PageKeyboardAvoidMode.OFFSET;

  aboutToAppear(): void {
    const context = this.getUIContext();
    this.previousKeyboardMode = context.getKeyboardAvoidMode();
    context.setKeyboardAvoidMode(PageKeyboardAvoidMode.RESIZE);
  }

  aboutToDisappear(): void {
    this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
  }

  private text(value: string): string { return uiText(value, this.locale); }
  private family(): string { return this.fontFamily || 'HarmonyOS Sans'; }

  private updateAddress(value: string): void {
    this.address = value;
    this.invalid = false;
    try { this.kind = textureFromLink(value).kind; } catch (_) { this.kind = 'image'; }
  }

  private confirm(): void {
    let source: OnlineTextureSource;
    try { source = textureFromLink(this.address, this.kind); }
    catch (_) { this.invalid = true; return; }
    this.onApply(source);
  }

  build() {
    Column({ space: 16 }) {
      Column({ space: 6 }) {
        Text(this.text('媒体地址')).width('100%').fontFamily(this.family()).fontSize(11).fontColor(this.muted)
        TextInput({ text: this.address, placeholder: 'https://…/background.mp4' }).id('texture-url')
          .width('100%').height(44).fontFamily(this.family()).fontSize(13).fontColor(this.ink)
          .type(InputType.URL).enterKeyType(EnterKeyType.Done).maxLength(2048).borderRadius(this.radius)
          .backgroundColor(this.fieldFill).border({ width: 1, color: this.addressFocused ? this.accent : this.line })
          .accessibilityText(this.text('媒体地址'))
          .onFocus(() => { this.addressFocused = true; }).onBlur(() => { this.addressFocused = false; })
          .onChange((value: string): void => this.updateAddress(value))
          .onSubmit((): void => this.confirm())
        if (this.invalid) {
          Text(this.text('请输入有效且不含登录信息的 HTTP / HTTPS 地址')).id('texture-url-error')
            .width('100%').fontFamily(this.family()).fontSize(11).fontColor(this.muted)
        }
      }.width('100%').alignItems(HorizontalAlign.Start)
      Column({ space: 6 }) {
        Text(this.text('素材类型')).width('100%').fontFamily(this.family()).fontSize(11).fontColor(this.muted)
        Select(labels.map((label: string): SelectOption => { return { value: this.text(label) }; }))
          .id('texture-link-kind').width('100%').selected(kinds.indexOf(this.kind))
          .value(this.text(labels[kinds.indexOf(this.kind)])).fontColor(this.ink).font({ size: 13 })
          .onSelect((index: number): void => { this.kind = kinds[index] ?? 'image'; })
      }.width('100%').alignItems(HorizontalAlign.Start)
      Divider().color(this.line).margin({ top: 4 })
      Row({ space: 10 }) {
        Button(this.text('取消'), { type: ButtonType.Normal }).id('texture-link-cancel')
          .fontSize(12).fontColor(this.accent).backgroundColor(Color.Transparent).onClick((): void => this.onCancel())
        Button(this.text('应用素材'), { type: ButtonType.Normal }).id('texture-link-apply')
          .fontSize(12).backgroundColor(this.accent).borderRadius(this.radius).onClick((): void => this.confirm())
      }.width('100%').justifyContent(FlexAlign.End)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
