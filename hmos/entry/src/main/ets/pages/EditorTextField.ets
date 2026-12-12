import { LengthMetrics } from '@kit.ArkUI';
import { alpha } from '../model/Appearance';
import { DocumentSelection, RestoreDocumentSelection, backwardSelectionNeedsCaret, documentSelectionKey, horizontalSelectionExtent,
  isSelectionNavigationKey, matchesDocumentSelection, selectionAtExtent, selectionExtent, selectionToDocumentBoundary,
  validSelectionOffset } from '../model/DocumentSelection';
import { writeLocalPlainText } from '../model/PlainClipboard';
import { HardwareKeyboard } from './HardwareKeyboard';

@Component
export struct EditorTextField {
  @Prop @Watch('syncText') value: string = '';
  @Prop fontFamily: ResourceStr = 'HarmonyOS Sans';
  @Prop ink: ResourceColor = Color.Black;
  @Prop muted: ResourceColor = Color.Gray;
  @Prop accent: string = '#7662BA';
  @Prop placeholder: ResourceStr = '';
  @Prop fieldId: string = 'draft-title';
  @Prop label: string = '';
  @Prop singleLine: boolean = true;
  @Prop minLines: number = 2;
  @Prop maxLines: number = 5;
  @Prop horizontalInset: number = 12;
  @Prop verticalInset: number = 12;
  @Prop editingEnabled: boolean = true;
  @Prop hardwareKeyboard: boolean = false;
  controller: RichEditorStyledStringController = new RichEditorStyledStringController();
  onReady: () => void = (): void => {};
  onText: (value: string, preview?: PreviewText) => void = (_value: string, _preview?: PreviewText): void => {};
  onRange: (start: number, end: number) => void = (_start: number, _end: number): void => {};
  onFieldFocus: (focused: boolean, restore?: RestoreDocumentSelection) => void = (_focused: boolean): void => {};
  onUncaptured: (event: string) => void = (_event: string): void => {};
  onNativeInteraction: () => void = (): void => {};
  onTextPaste: (text: string) => boolean = (_text: string): boolean => false;
  onNativeTextPasted: (text: string) => void = (_text: string): void => {};
  onKeyDown: (event: KeyEvent) => boolean = (_event: KeyEvent): boolean => false;

  private ready: boolean = false;
  private settingText: boolean = false;
  private committed: string = '';
  private displayed: string = '';
  private activePreview: boolean = false;
  private nextPreview: PreviewText | undefined = undefined;
  private nativePastePending: boolean = false;
  private nativePasteAccepted: boolean = false;
  private documentSelection?: DocumentSelection;
  private extendingSelection: boolean = false;

  aboutToDisappear(): void {
    this.ready = false; this.nativePastePending = false; this.nativePasteAccepted = false; this.documentSelection = undefined;
  }

  private fontSize(): number { return this.singleLine ? 23 : 13; }
  private fontWeight(): FontWeight { return this.singleLine ? FontWeight.Medium : FontWeight.Normal; }
  private fieldHeight(lines: number): number { return this.singleLine ? 64 : lines * 22.1 + 2 * this.verticalInset; }

  private writeText(value: string): void {
    this.settingText = true;
    try {
      this.committed = value;
      this.displayed = value;
      this.activePreview = false;
      this.nextPreview = undefined;
      this.nativePasteAccepted = false;
      this.documentSelection = undefined;
      const style = new TextStyle({
        fontSize: LengthMetrics.fp(this.fontSize()), fontFamily: this.fontFamily, fontWeight: this.fontWeight(), fontColor: this.ink
      });
      const styles: SpanStyle[] = [{ start: 0, length: value.length, styledKey: StyledStringKey.FONT, styledValue: style }];
      if (!this.singleLine) {
        styles.push({ start: 0, length: value.length, styledKey: StyledStringKey.LINE_HEIGHT,
          styledValue: new LineHeightStyle(LengthMetrics.fp(22.1)) });
      }
      this.controller.setStyledString(value.length > 0 ? new StyledString(value, styles) : new StyledString(''));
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
      fontSize: this.fontSize(), fontFamily: this.fontFamily, fontWeight: this.fontWeight(), fontColor: this.ink,
      lineHeight: this.singleLine ? undefined : 22.1
    });
    this.controller.onContentChanged({
      onWillChange: (change: StyledStringChangeValue): boolean => this.prepareChange(change),
      onDidChange: (): void => this.captureChange()
    });
    this.onReady();
  }

  private prepareChange(change: StyledStringChangeValue): boolean {
    if (!this.ready) { return false; }
    const paste = this.nativePastePending;
    this.nativePastePending = false;
    this.nativePasteAccepted = false;
    const insert = change.replacementString;
    if (insert.length > 0 && insert.getStyles(0, insert.length).some((style: SpanStyle): boolean =>
      style.styledKey === StyledStringKey.IMAGE || style.styledKey === StyledStringKey.CUSTOM_SPAN)) { return false; }
    const candidate = change.previewText?.getString() ?? '';
    if (paste && !candidate && this.onTextPaste(insert.getString())) { return false; }
    // Native paste retains RichEditor's undo and selection. Only an applied
    // insertion can open the preview, after both text and range are captured.
    this.nativePasteAccepted = paste && !candidate && !this.activePreview && insert.length > 0;
    const previous = this.controller.getPreviewText();
    this.nextPreview = candidate ? {
      value: candidate, offset: previous?.value.length ? previous.offset : change.range.start ?? -1
    } : undefined;
    return true;
  }

  private publishText(text: string, preview?: PreviewText): void {
    this.documentSelection = undefined;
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
    const pasted = this.nativePasteAccepted;
    this.nativePasteAccepted = false;
    const preview = this.nextPreview;
    this.nextPreview = undefined;
    this.publishText(this.controller.getStyledString().getString(), preview);
    this.publishRange(this.controller.getSelection());
    if (pasted && this.ready && this.editingEnabled) { this.onNativeTextPasted(this.committed); }
  }

  private publishRange(range: RichEditorRange): void {
    const caret = this.controller.getCaretOffset();
    const start = range.start !== undefined && range.start >= 0 ? range.start : caret;
    const end = range.end !== undefined && range.end >= 0 ? range.end : caret;
    if (this.nativePastePending && start === end) {
      // Closing the selection menu for Paste can announce a caret while the
      // controller still holds the range that the paste will replace.
      const native = this.controller.getSelection();
      if (native.start !== undefined && native.end !== undefined && native.start >= 0 && native.end > native.start) { return; }
    }
    const selection = this.documentSelection;
    // The journal stores base/extent. ArkUI echoes an ordered range even
    // when we put the active end at the beginning of the selection.
    if (selection && selection.start === start && selection.end === end) {
      this.onRange(selection.anchor, selectionExtent(selection));
      return;
    }
    this.documentSelection = undefined;
    if (start < end && caret === start && this.canSelect()) {
      const current = this.controller.getSelection();
      if (current.start === start && current.end === end) { this.onRange(end, start); return; }
    }
    this.onRange(start, end);
  }

  private selectionChanged(range: RichEditorRange): void {
    if (!this.extendingSelection && this.ready && !this.settingText &&
      this.controller.getStyledString().getString() === this.displayed) {
      this.publishRange(range);
    }
  }

  private editingEnded(): void {
    if (this.ready && this.activePreview && !this.controller.getPreviewText()?.value.length) {
      this.publishText(this.controller.getStyledString().getString());
    }
  }

  private copySelection(): boolean {
    if (!this.ready || this.settingText || this.activePreview || this.controller.getPreviewText()?.value.length ||
      this.controller.getStyledString()?.getString() !== this.committed) { return false; }
    const range = this.controller.getSelection();
    const start = range?.start, end = range?.end;
    if (start === undefined || end === undefined || !Number.isInteger(start) || !Number.isInteger(end) ||
      start === end || Math.min(start, end) < 0 || Math.max(start, end) > this.committed.length) { return false; }
    // These are plain editing fields. The native styled copy also publishes HTML,
    // which the rich paste flow would preserve as an extra attachment.
    return writeLocalPlainText(this.committed.slice(Math.min(start, end), Math.max(start, end)));
  }

  private userInput(): void {
    this.nativePastePending = false;
    this.onNativeInteraction();
  }

  private canSelect(): boolean {
    return this.ready && this.editingEnabled && !this.settingText && !this.activePreview &&
      !this.controller.getPreviewText()?.value.length;
  }

  private fieldFocused(): void {
    this.onFieldFocus(true, (text: string, anchor: number, extent: number): void => this.restoreSelection(text, anchor, extent));
  }

  private restoreSelection(text: string, anchor: number, extent: number): void {
    if (!this.canSelect() || this.nextPreview || this.nativePastePending || this.nativePasteAccepted ||
      this.committed !== text || this.displayed !== text || this.controller.getStyledString().getString() !== text ||
      !validSelectionOffset(text, anchor) || !validSelectionOffset(text, extent)) { return; }
    const selection = selectionAtExtent(anchor, extent);
    this.extendingSelection = true;
    try {
      this.applyDocumentSelection(selection);
    } finally {
      this.extendingSelection = false;
      const range = this.controller.getSelection();
      if (selection.start === selection.end || range.start !== selection.start || range.end !== selection.end) {
        this.documentSelection = undefined;
      }
    }
  }

  private applyDocumentSelection(selection: DocumentSelection): void {
    this.documentSelection = selection;
    if (selection.start === selection.end) { this.controller.setCaretOffset(selection.start); }
    else {
      this.controller.setSelection(selection.start, selection.end, { menuPolicy: MenuPolicy.HIDE });
      if (selection.anchor === selection.end) {
        this.controller.scrollToVisible({ start: selection.start, end: selection.start + 1 });
      }
    }
  }

  private selectDocumentBoundary(event: KeyEvent): boolean {
    const boundary = documentSelectionKey(event);
    if (!boundary || !this.canSelect()) { return false; }
    const native = this.controller.getSelection();
    const selection = selectionToDocumentBoundary(boundary, this.committed.length, this.controller.getCaretOffset(),
      native.start ?? -1, native.end ?? -1, this.documentSelection);
    if (!selection) { return false; }
    this.applyDocumentSelection(selection);
    this.publishRange(this.controller.getSelection());
    return true;
  }

  private dispatchSelectionKey(event: KeyEvent): boolean {
    const dispatch = (): boolean => this.getUIContext().dispatchKeyEvent(this.fieldId, event);
    const selection = this.documentSelection;
    if (!selection || !isSelectionNavigationKey(event) || !this.canSelect()) { return dispatch(); }
    const range = this.controller.getSelection();
    const caret = this.controller.getCaretOffset();
    if (!matchesDocumentSelection(selection, caret, range.start ?? -1, range.end ?? -1)) {
      return dispatch();
    }
    const horizontalExtent = horizontalSelectionExtent(event, this.committed, selection);
    if (horizontalExtent >= 0) {
      this.applyDocumentSelection(selectionAtExtent(selection.anchor, horizontalExtent));
      this.publishRange(this.controller.getSelection());
      return true;
    }
    if (!backwardSelectionNeedsCaret(selection, caret)) { return dispatch(); }
    // ArkUI sets the caret at the end of a programmatic range. Run the real
    // keystroke at the active end, then restore the range around its anchor.
    let extent = selection.start;
    let handled = false;
    this.extendingSelection = true;
    try {
      if (this.controller.setCaretOffset(extent)) {
        handled = dispatch();
        const movedCaret = this.controller.getCaretOffset();
        if (Number.isInteger(movedCaret) && movedCaret >= 0 && movedCaret <= this.committed.length) { extent = movedCaret; }
      }
    } finally {
      this.extendingSelection = false;
      if (this.documentSelection === selection) {
        this.applyDocumentSelection(selectionAtExtent(selection.anchor, extent));
      }
    }
    this.publishRange(this.controller.getSelection());
    return handled;
  }

  build() {
    Stack() { this.field() }
    .width('100%').onKeyEventDispatch((event: KeyEvent): boolean => this.dispatchSelectionKey(event))
  }

  @Builder
  private field() {
    RichEditor({ controller: this.controller })
      .singleLine(this.singleLine).horizontalScrolling(this.singleLine)
      .enterKeyType(this.singleLine ? EnterKeyType.Done : EnterKeyType.NEW_LINE)
      .placeholder(this.placeholder, { font: { size: this.fontSize(), family: this.fontFamily }, fontColor: this.muted })
      .backgroundColor(Color.Transparent).barState(BarState.Off)
      .caretColor(this.accent).selectedBackgroundColor(alpha(this.accent, .22))
      .focusBox({ strokeWidth: LengthMetrics.vp(0) })
      .padding(this.singleLine ? 16 : { left: this.horizontalInset, right: this.horizontalInset,
        top: this.verticalInset, bottom: this.verticalInset })
      .constraintSize({ minHeight: this.fieldHeight(this.minLines), maxHeight: this.fieldHeight(this.maxLines) }).width('100%')
      .enableKeyboardOnFocus(false).enabled(this.editingEnabled).accessibilityText(this.label).id(this.fieldId)
      .customKeyboard(this.hardwareKeyboard ? HardwareKeyboard : undefined)
      .onReady(() => this.nativeReady())
      .onCopy((event: CopyEvent) => {
        if (event.preventDefault && this.copySelection()) { event.preventDefault(); }
      })
      .onCut((event: CutEvent) => {
        if (event.preventDefault && this.editingEnabled && this.copySelection()) {
          event.preventDefault();
          this.userInput();
          this.controller.deleteBackward();
        }
      })
      .onPaste(() => { this.nativePastePending = this.ready; })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.documentSelection = undefined; this.userInput(); }
      })
      .onMouse((event: MouseEvent) => {
        if (event.action === MouseAction.Press) { this.documentSelection = undefined; this.userInput(); }
      })
      .onKeyPreIme((event: KeyEvent) => {
        if (event.type !== KeyType.Down) { return false; }
        if (this.ready && this.onKeyDown(event)) {
          this.nativePastePending = false;
          return true;
        }
        this.userInput();
        return this.selectDocumentBoundary(event);
      })
      .onSelectionChange((range: RichEditorRange) => this.selectionChanged(range))
      .onEditingChange((editing: boolean) => { if (!editing) { this.editingEnded(); } })
      .onFocus(() => this.fieldFocused())
      .onBlur(() => {
        this.nativePastePending = false;
        this.documentSelection = undefined;
        this.editingEnded();
        this.onFieldFocus(false);
      })
  }
}
