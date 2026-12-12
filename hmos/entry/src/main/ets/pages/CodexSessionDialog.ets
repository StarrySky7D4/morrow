import { CodexChat } from '../model/CodexHistory';
import { uiText } from '../model/UiStrings';
import { HardwareKeyboard } from './HardwareKeyboard';

export type CodexSessionDialogKind = 'rename' | 'archive' | 'delete';

@CustomDialog
export struct CodexSessionDialog {
  controller?: CustomDialogController;
  kind: CodexSessionDialogKind = 'archive';
  selected?: CodexChat;
  archived: CodexChat[] = [];
  openKeyboardOnFocus: boolean = true;
  locale: string = 'zh';
  family: string = 'HarmonyOS Sans';
  surface: string = '#F8F7FC';
  ink: string = '#302D43';
  muted: string = '#6C667A';
  accent: string = '#7662BA';
  onRename: (id: string, name: string) => boolean = (): boolean => false;
  onRestore: (id: string) => boolean = (): boolean => false;
  onDelete: (id: string) => boolean = (): boolean => false;
  onClose: () => void = (): void => {};

  @State private name: string = '';
  @State private deleteTarget: CodexChat | undefined = undefined;
  @State private failed: boolean = false;

  aboutToAppear(): void {
    this.name = this.selected?.title ?? '';
    if (this.kind === 'delete') { this.deleteTarget = this.selected; }
  }

  private title(chat: CodexChat): string { return chat.title || uiText('新会话', this.locale); }

  private complete(saved: boolean): void {
    if (saved) { this.onClose(); }
    else { this.failed = true; }
  }

  private submitName(): void {
    const name = this.name.trim();
    if (name && this.selected) { this.complete(this.onRename(this.selected.id, name)); }
  }

  @Builder
  Rename() {
    TextInput({ text: this.name, placeholder: uiText('会话名称', this.locale) })
      .id('codex-name-field').fontFamily(this.family).fontSize(14).fontColor(this.ink).width('100%').height(46)
      .enterKeyType(EnterKeyType.Done).defaultFocus(true).enableKeyboardOnFocus(this.openKeyboardOnFocus)
      .customKeyboard(this.openKeyboardOnFocus ? undefined : HardwareKeyboard)
      .onChange((value: string): void => { this.name = value; this.failed = false; })
      .onSubmit((): void => this.submitName())
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
      Button(uiText('取消', this.locale), { type: ButtonType.Normal }).id('codex-session-cancel')
        .backgroundColor(Color.Transparent).fontColor(this.muted).margin({ right: 8 }).onClick(() => this.onClose())
      Button(uiText('保存', this.locale)).id('codex-name-save').backgroundColor(this.accent)
        .enabled(!!this.name.trim()).onClick(() => this.submitName())
    }.width('100%')
  }

  @Builder
  Delete(chat: CodexChat) {
    Scroll() {
      Text(uiText('将永久删除「{name}」的问答、草稿和引用记录。', this.locale).replace('{name}', (): string => this.title(chat)))
        .fontFamily(this.family).fontSize(14).fontColor(this.muted).width('100%').wordBreak(WordBreak.BREAK_WORD)
    }.id('codex-delete-scroll').width('100%').constraintSize({ maxHeight: '52%' }).align(Alignment.TopStart).scrollBar(BarState.Auto)
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
      Button(uiText('取消', this.locale), { type: ButtonType.Normal }).id('codex-session-cancel')
        .backgroundColor(Color.Transparent).fontColor(this.muted).margin({ right: 8 }).onClick(() => {
          if (this.kind === 'archive') { this.deleteTarget = undefined; this.failed = false; }
          else { this.onClose(); }
        })
      Button(uiText('删除会话', this.locale)).id('codex-confirm-delete').backgroundColor(this.accent)
        .onClick(() => this.complete(this.onDelete(chat.id)))
    }.width('100%')
  }

  @Builder
  private ArchiveIcon(code: number, color: string) {
    Text(String.fromCodePoint(code)).fontFamily('MorrowIcons').fontSize(20).fontColor(color)
      .width(20).height(20).textAlign(TextAlign.Center).accessibilityLevel('no')
  }

  @Builder
  Archive() {
    if (this.archived.length === 0) {
      Text(uiText('暂时没有已归档的会话。', this.locale))
        .fontFamily(this.family).fontSize(14).fontColor(this.muted)
    } else {
      List({ space: 4 }) {
        ForEach(this.archived, (chat: CodexChat) => {
          ListItem() {
            Row() {
              Text(this.title(chat)).fontFamily(this.family).fontSize(14).fontColor(this.ink).layoutWeight(1)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              Button({ type: ButtonType.Normal }) { this.ArchiveIcon(0xf46e, this.accent) }
                .id('codex-restore:' + chat.id).width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
                .accessibilityText(uiText('恢复并打开', this.locale)).bindTips(uiText('恢复并打开', this.locale))
                .onClick(() => this.complete(this.onRestore(chat.id)))
              Button({ type: ButtonType.Normal }) { this.ArchiveIcon(0xe1bb, this.muted) }
                .id('codex-archive-delete:' + chat.id).width(48).height(48).padding(0).borderRadius(24).backgroundColor(Color.Transparent)
                .accessibilityText(uiText('删除会话', this.locale)).bindTips(uiText('删除会话', this.locale))
                .onClick(() => { this.deleteTarget = chat; this.failed = false; })
            }.width('100%').constraintSize({ minHeight: 48 })
          }
        }, (chat: CodexChat): string => chat.id)
      }.id('codex-archive-list').width('100%').constraintSize({ maxHeight: '52%' }).scrollBar(BarState.Auto)
    }
    Row() {
      Blank()
      Button(uiText('关闭', this.locale), { type: ButtonType.Normal }).id('codex-archive-close')
        .backgroundColor(Color.Transparent).fontColor(this.muted).onClick(() => this.onClose())
    }.width('100%')
  }

  build() {
    Column({ space: 14 }) {
      Text(uiText(this.deleteTarget ? '删除此会话？' : this.kind === 'rename' ? '重命名会话' : '已归档会话', this.locale))
        .fontFamily(this.family).fontSize(20).fontColor(this.ink).fontWeight(FontWeight.Medium).wordBreak(WordBreak.BREAK_WORD)
      if (this.failed) {
        Text(uiText('未能保存会话改动，请核对后重试。', this.locale))
          .fontFamily(this.family).fontSize(13).fontColor(this.muted)
      }
      if (this.deleteTarget) { this.Delete(this.deleteTarget); }
      else if (this.kind === 'rename') { this.Rename(); }
      else { this.Archive(); }
    }.width('92%').constraintSize({ maxWidth: 440 }).padding(22)
      .alignItems(HorizontalAlign.Start).backgroundColor(this.surface).borderRadius(24).id('codex-session-dialog')
  }
}
