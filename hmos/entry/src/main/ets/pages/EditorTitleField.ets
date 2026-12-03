import { LengthMetrics } from '@kit.ArkUI';

@Component
export struct EditorTitleField {
  @Prop @Watch('syncText') value: string = '';
  @Prop fontFamily: ResourceStr = 'HarmonyOS Sans';
  @Prop ink: ResourceColor = Color.Black;
  @Prop muted: ResourceColor = Color.Gray;
  @Prop placeholder: ResourceStr = '';
  @Prop editingEnabled: boolean = true;
  controller: RichEditorStyledStringController = new RichEditorStyledStringController();
  onReady: () => void = (): void => {};
  onText: (value: string, preview?: PreviewText) => void = (_value: string, _preview?: PreviewText): void => {};
  onRange: (start: number, end: number) => void = (_start: number, _end: number): void => {};
  onFieldFocus: (focused: boolean) => void = (_focused: boolean): void => {};
  onUncaptured: (event: string) => void = (_event: string): void => {};

  private ready: boolean = false;
  private settingText: boolean = false;
  private committed: string = '';
  private displayed: string = '';
  private activePreview: boolean = false;
  private nextPreview: PreviewText | undefined = undefined;

  aboutToDisappear(): void { this.ready = false; }

  private writeText(value: string): void {
    this.settingText = true;
    try {
      this.committed = value;
      this.displayed = value;
      this.activePreview = false;
      this.nextPreview = undefined;
      const style = new TextStyle({
        fontSize: LengthMetrics.fp(23), fontFamily: this.fontFamily, fontWeight: FontWeight.Medium, fontColor: this.ink
      });
      this.controller.setStyledString(value.length > 0
        ? new StyledString(value, [{ styledKey: StyledStringKey.FONT, styledValue: style }])
        : new StyledString(''));
    } finally {
      this.settingText = false;
    }
  }

  private syncText(): void {
    if (this.ready && this.value !== this.committed) { this.writeText(this.value); }
  }

  private nativeReady(): void {
    this.ready = true;
    this.writeText(this.value);
    this.controller.setTypingStyle({
      fontSize: 23, fontFamily: this.fontFamily, fontWeight: FontWeight.Medium, fontColor: this.ink
    });
    this.controller.onContentChanged({
      onWillChange: (change: StyledStringChangeValue): boolean => this.prepareChange(change),
      onDidChange: (): void => this.captureChange()
    });
    this.onReady();
  }

  private prepareChange(change: StyledStringChangeValue): boolean {
    if (!this.ready) { return false; }
    const insert = change.replacementString;
    if (insert.length > 0 && insert.getStyles(0, insert.length).some((style: SpanStyle): boolean =>
      style.styledKey === StyledStringKey.IMAGE || style.styledKey === StyledStringKey.CUSTOM_SPAN)) { return false; }
    const candidate = change.previewText?.getString() ?? '';
    const previous = this.controller.getPreviewText();
    this.nextPreview = candidate ? {
      value: candidate, offset: previous?.value.length ? previous.offset : change.range.start ?? -1
    } : undefined;
    return true;
  }

  private publishText(text: string, preview?: PreviewText): void {
    this.displayed = text;
    this.activePreview = !!preview?.value.length;
    if (preview && preview.value.length > 0) {
      const end = preview.offset + preview.value.length;
      if (!Number.isInteger(preview.offset) || preview.offset < 0 || text.slice(preview.offset, end) !== preview.value) {
        this.onUncaptured(JSON.stringify({ text: text, preview: preview }));
        return;
      }
      this.committed = text.slice(0, preview.offset) + text.slice(end);
    } else {
      this.committed = text;
    }
    this.onText(this.committed, preview);
  }

  private captureChange(): void {
    if (!this.ready || this.settingText) { return; }
    const preview = this.nextPreview;
    this.nextPreview = undefined;
    this.publishText(this.controller.getStyledString().getString(), preview);
    this.publishRange(this.controller.getSelection());
  }

  private publishRange(range: RichEditorRange): void {
    const caret = this.controller.getCaretOffset();
    const start = range.start !== undefined && range.start >= 0 ? range.start : caret;
    const end = range.end !== undefined && range.end >= 0 ? range.end : caret;
    this.onRange(start, end);
  }

  private selectionChanged(range: RichEditorRange): void {
    if (this.ready && !this.settingText && this.controller.getStyledString().getString() === this.displayed) {
      this.publishRange(range);
    }
  }

  private editingEnded(): void {
    if (this.ready && this.activePreview && !this.controller.getPreviewText()?.value.length) {
      this.publishText(this.controller.getStyledString().getString());
    }
  }

  build() {
    RichEditor({ controller: this.controller })
      .singleLine(true).horizontalScrolling(true).enterKeyType(EnterKeyType.Done)
      .placeholder(this.placeholder, { font: { size: 23, family: this.fontFamily }, fontColor: this.muted })
      .backgroundColor(Color.Transparent).padding(16).height(64).width('100%')
      .enableKeyboardOnFocus(false).enabled(this.editingEnabled).id('draft-title')
      .onReady(() => this.nativeReady())
      .onSelectionChange((range: RichEditorRange) => this.selectionChanged(range))
      .onEditingChange((editing: boolean) => { if (!editing) { this.editingEnded(); } })
      .onFocus(() => this.onFieldFocus(true))
      .onBlur(() => { this.editingEnded(); this.onFieldFocus(false); })
  }
}
