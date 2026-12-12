import { LengthMetrics } from '@kit.ArkUI';
import { PluginFormNode, PluginFormView, PluginFormWorkbench, validPluginFormText } from '../model/PluginFormWorkbench';
import { HardwareKeyboard } from './HardwareKeyboard';

export class PluginFormPalette {
  ink: string = '#302D43';
  muted: string = '#777184';
  accent: string = '#7662BA';
  line: string = '#332D2543';
  radius: number = 11;
  fontFamily: string = 'HarmonyOS Sans';
}

type FormIntent = (id: string, action: string, kind: string, text: string, checked: boolean) => void;

@Component
export struct PluginFormInput {
  @ObjectLink @Watch('synchronize') node: PluginFormNode;
  @Prop canEdit: boolean = false;
  @Prop fieldId: string = '';
  @Prop displayLabel: string = '';
  @Prop hardwareKeyboard: boolean = false;
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  onIntent: FormIntent = (): void => {};
  onLimit: () => void = (): void => {};
  @State value: string = '';
  private composing: boolean = false;
  private deferred: string | undefined;
  private start: number = 0;
  private end: number = 0;

  aboutToAppear(): void { this.value = this.node.text; }

  private synchronize(): void {
    if (this.composing) { this.deferred = this.node.text; }
    else if (this.value !== this.node.text) { this.value = this.node.text; }
  }

  private insert(input: InsertValue): boolean {
    if (this.composing) { return true; }
    const start = input.insertOffset;
    const end = this.start === start ? Math.max(start, this.end) : start;
    const candidate = this.value.slice(0, start) + input.insertValue + this.value.slice(end);
    if (validPluginFormText(candidate, this.node.maxBytes)) { return true; }
    this.onLimit();
    return false;
  }

  private changed(value: string, preview?: PreviewText): void {
    this.composing = !!preview?.value;
    if (this.composing) { return; }
    const deferred = this.deferred;
    this.deferred = undefined;
    if (value === this.value) {
      if (deferred !== undefined) { this.value = deferred; }
      return;
    }
    if (!validPluginFormText(value, this.node.maxBytes)) { this.onLimit(); return; }
    if (this.canEdit && this.node.enabled) {
      this.value = value;
      this.onIntent(this.node.id, this.node.action, 'editText', value, false);
    }
  }

  build() {
    Column({ space: 5 }) {
      Text(this.displayLabel || this.node.label).fontFamily(this.palette.fontFamily).fontSize(11).fontColor(this.palette.muted).width('100%')
      TextArea({ text: this.value }).id(this.fieldId || 'plugin-form-node:' + this.node.id).accessibilityText(this.displayLabel || this.node.label)
        .width('100%').constraintSize({ minHeight: 44, maxHeight: 112 }).maxLines(4)
        .fontFamily(this.palette.fontFamily).fontSize(13).fontColor(this.palette.ink)
        .backgroundColor(Color.Transparent).border({ width: 1, radius: this.palette.radius, color: this.palette.line })
        .enabled(this.canEdit && this.node.enabled).enablePreviewText(true)
        .enableKeyboardOnFocus(!this.hardwareKeyboard).customKeyboard(this.hardwareKeyboard ? HardwareKeyboard : undefined)
        .onTextSelectionChange((start: number, end: number): void => { this.start = Math.min(start, end); this.end = Math.max(start, end); })
        .onWillInsert((input: InsertValue): boolean => this.insert(input))
        .onChange((value: string, preview?: PreviewText): void => this.changed(value, preview))
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
}

@Component
export struct PluginFormControl {
  @ObjectLink node: PluginFormNode;
  @Prop canEdit: boolean = false;
  @Prop actionsEnabled: boolean = false;
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  onIntent: FormIntent = (): void => {};
  onLimit: () => void = (): void => {};
  @State widthVp: number = 0;

  private cellWidth(): number | string {
    if (this.widthVp <= 0 || this.node.children.length === 0) { return '100%'; }
    const columns = Math.max(1, Math.min(this.node.children.length, Math.floor(this.widthVp / 260)));
    return Math.floor((this.widthVp - (columns - 1) * 12) / columns * 10) / 10;
  }

  @Builder
  Child(child: PluginFormNode) {
    PluginFormControl({ node: child, palette: this.palette, canEdit: this.canEdit, actionsEnabled: this.actionsEnabled,
      onIntent: this.onIntent, onLimit: this.onLimit })
  }

  build() {
    if (this.node.kind === 'column') {
      Column({ space: 12 }) {
        ForEach(this.node.children, (child: PluginFormNode) => { this.Child(child) },
          (child: PluginFormNode): string => child.id + ':' + child.kind)
      }.alignItems(HorizontalAlign.Start).width('100%')
    } else if (this.node.kind === 'row') {
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(12) } }) {
        ForEach(this.node.children, (child: PluginFormNode) => {
          Column() { this.Child(child) }.alignItems(HorizontalAlign.Start).width(this.cellWidth())
        }, (child: PluginFormNode): string => child.id + ':' + child.kind)
      }.width('100%').onAreaChange((_: Area, area: Area): void => { this.widthVp = Number(area.width); })
    } else if (this.node.kind === 'text') {
      Text(this.node.text).id('plugin-form-node:' + this.node.id).width('100%').fontFamily(this.palette.fontFamily)
        .fontSize(13).fontWeight(this.node.tone === 'emphasis' ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.node.tone === 'muted' ? this.palette.muted : this.node.tone === 'emphasis' ? this.palette.accent : this.palette.ink)
    } else if (this.node.kind === 'textInput') {
      PluginFormInput({ node: this.node, palette: this.palette, canEdit: this.canEdit, onIntent: this.onIntent, onLimit: this.onLimit })
    } else if (this.node.kind === 'button') {
      Button(this.node.label, { type: ButtonType.Normal }).id('plugin-form-node:' + this.node.id)
        .constraintSize({ minHeight: 40, maxWidth: '100%' }).padding({ left: 14, right: 14 })
        .borderRadius(this.palette.radius).backgroundColor(this.palette.accent).fontColor(Color.White).fontSize(12)
        .enabled(this.node.enabled && this.actionsEnabled)
        .onClick((): void => this.onIntent(this.node.id, this.node.action, 'activate', '', false))
    } else if (this.node.kind === 'toggle') {
      Row({ space: 9 }) {
        Text(this.node.label).fontFamily(this.palette.fontFamily).fontSize(13).fontColor(this.palette.ink).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.node.checked }).id('plugin-form-node:' + this.node.id)
          .accessibilityText(this.node.label).selectedColor(this.palette.accent).enabled(this.node.enabled && this.actionsEnabled)
          .onChange((checked: boolean): void => {
            if (checked !== this.node.checked) { this.onIntent(this.node.id, this.node.action, 'setToggle', '', checked); }
          })
      }.width('100%').constraintSize({ minHeight: 40 })
    }
  }
}

@Component
export struct PluginForm {
  pluginId: string = '';
  digest: string = '';
  catalogRevision: string = '0';
  @Prop foreground: boolean = true;
  @Prop locale: string = 'zh';
  @Prop palette: PluginFormPalette = new PluginFormPalette();
  @State view: PluginFormView = new PluginFormView();
  private controller: PluginFormWorkbench | undefined;

  aboutToAppear(): void {
    this.controller = new PluginFormWorkbench(this.pluginId, this.digest, this.catalogRevision,
      (view: PluginFormView): void => { this.view = view; });
    this.controller.open();
  }

  aboutToDisappear(): void {
    this.controller?.dispose();
    this.controller = undefined;
  }

  private message(): string {
    if (this.view.problem === 'plugin' && this.view.message) { return this.view.message; }
    const zh = this.locale === 'zh';
    switch (this.view.problem) {
      case 'inputLimit': return zh ? '输入超出表单的字节限制。' : 'The input exceeds the form’s byte limit.';
      case 'rejected': return zh ? '表单拒绝了这次操作。' : 'The form rejected this action.';
      case 'invalidDocument': return zh ? '插件返回了无效的表单。' : 'The plugin returned an invalid form.';
      default: return zh ? '表单已中断，请关闭后重新打开。' : 'The form was interrupted. Close and reopen it.';
    }
  }

  build() {
    Column({ space: 8 }) {
      if (this.view.root) {
        PluginFormControl({ node: this.view.root, palette: this.palette, canEdit: this.foreground && this.view.canEdit,
          actionsEnabled: this.foreground && this.view.actionsEnabled,
          onIntent: (id: string, action: string, kind: string, text: string, checked: boolean): void => {
            if (this.foreground) { this.controller?.submit(id, action, kind, text, checked); }
          }, onLimit: (): void => { this.controller?.rejectInput(); } })
      }
      if (this.view.problem) {
        Text(this.message()).id('plugin-form-error').fontFamily(this.palette.fontFamily).fontSize(11)
          .fontColor(this.palette.muted).width('100%')
      }
      if (this.view.busy) { LoadingProgress().width(18).height(18).color(this.palette.accent) }
    }.id('plugin-form-document').width('100%').alignItems(HorizontalAlign.Start).padding({ top: 8, bottom: 8 })
  }
}
