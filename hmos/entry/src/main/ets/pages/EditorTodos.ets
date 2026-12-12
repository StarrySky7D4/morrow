import { util } from '@kit.ArkTS';
import { LengthMetrics } from '@kit.ArkUI';
import { alpha } from '../model/Appearance';
import { TextValue, copyText } from '../model/EditorDraft';
import { samePasteTarget } from '../model/EditorPaste';
import { DocumentSelection, backwardSelectionNeedsCaret, documentSelectionKey, horizontalSelectionExtent,
  isSelectionNavigationKey, matchesDocumentSelection, selectionAtExtent, selectionToDocumentBoundary } from '../model/DocumentSelection';
import { EditorTodosDraft, EditorTodoRow, EditorTodoTicket, EditorTodoDrag, EditorTodosView, EditorTodosStatus, EditorTodoFormatResult } from '../model/EditorTodos';
import { CardDragBounds, CardDragPoint, DragInsertion, cardDragScrollDelta, cardDropSide, dragPayloadMatches } from '../model/CardOrder';
import { uiText } from '../model/UiStrings';
import { componentDragBounds, ReorderLine, ReorderPreview } from './ReorderUi';
import { HardwareKeyboard } from './HardwareKeyboard';

class TodoRowArea {
  incarnation: number = 0;
  top: number = 0;
  height: number = 0;
}
interface TodoUncapturedInput { kind: string; text: string; preview?: PreviewText; }
interface TodoUncapturedSelection { kind: string; base: number; extent: number; }
interface DraftTodoDrag {
  row: EditorTodoDrag;
  nonce: string;
  point?: CardDragPoint;
}
interface TodoInitialDisplayEcho {
  controller: TextAreaController;
  ticket: EditorTodoTicket;
  value: TextValue;
  display: string;
  control: string;
  pending: boolean;
}
function todoInputEvent(text: string, preview?: PreviewText): string {
  const event: TodoUncapturedInput = { kind: 'input', text, preview }; return JSON.stringify(event);
}
function todoSelectionEvent(base: number, extent: number): string {
  const event: TodoUncapturedSelection = { kind: 'selection', base, extent }; return JSON.stringify(event);
}

// This component edits only the raw newline field. Its parent owns the journal,
// editorInputPolicy workers and business save. Row IDs are local UI identities.
@Component
export struct EditorTodos {
  @Prop @Watch('sourceChanged') ownerKey: string = '';
  @Prop @Watch('sourceChanged') revision: number = 0;
  @Prop @Watch('sourceChanged') source: TextValue = new TextValue();
  @Prop @Watch('availabilityChanged') editingEnabled: boolean = true;
  @Prop hardwareKeyboard: boolean = false;
  @Prop @Watch('focusIntentChanged') focusIntent: number = 0;
  @Prop @Watch('dragAvailabilityChanged') dragEnabled: boolean = true;
  @Prop dragViewportId: string = '';
  @Prop title: string = '待办';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  // Flutter's ordinary IconButtons use onSurfaceVariant, while the handle uses
  // palette.muted. Parent can supply the actual theme control color explicitly.
  @Prop controlInk: string = '';
  @Prop accent: string = '#7662BA';
  @Prop surface: string = '#FFFFFF';
  @Prop previewSurface: string = '#FFFFFF';
  @Prop dark: boolean = false;
  @Prop line: string = '#DDD8E8';
  @Prop radius: number = 18;
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  onCapture: (value: TextValue, owner: string) => number | undefined = (): undefined => undefined;
  isCurrent: (owner: string, revision: number, value: TextValue) => boolean = (): boolean => false;
  count: (text: string, owned: () => boolean) => Promise<number> = async (): Promise<number> => { throw new Error('待办计数未连接。'); };
  format: (oldValue: TextValue, newValue: TextValue, remaining: number, owned: () => boolean) => Promise<EditorTodoFormatResult> =
    async (): Promise<EditorTodoFormatResult> => { throw new Error('待办行检查未连接。'); };
  onStatus: (status: EditorTodosStatus) => void = (): void => {};
  onUncaptured: (owner: string, row: string, event: string) => void = (): void => {};
  onRowFocused: (owner: string, row: string) => void = (): void => {};
  onRowKeyDown: (owner: string, event: KeyEvent, focused: () => boolean) => boolean =
    (_owner: string, _event: KeyEvent, _focused: () => boolean): boolean => false;
  canRestorePasteFocus: (owner: string, revision: number) => boolean = (_owner: string, _revision: number): boolean => false;
  onRevealRow: (owner: string, row: string, element: string) => void = (): void => {};
  onScrollDrag: (owner: string, point: CardDragPoint) => boolean = (): boolean => false;
  @State private state: EditorTodosView = new EditorTodosView();
  @State private insertion: DragInsertion | undefined = undefined;
  @State private reordering: boolean = false;
  private alive: boolean = false;
  private serial: number = 0;
  private drag: DraftTodoDrag | undefined = undefined;
  private dragTimer: number = -1;
  private visibleRows: Map<string, number> = new Map();
  private areas: Map<string, TodoRowArea> = new Map<string, TodoRowArea>();
  private focusTicket: EditorTodoTicket | undefined = undefined;
  private focusTimer: number = -1;
  private focusAttempt: number = 0;
  private focusRevealed: boolean = false;
  private focusIntentEpoch: number = 0;
  private focusRequestIntent: number = 0;
  private focusRequestOwned: (() => boolean) | undefined = undefined;
  private model: EditorTodosDraft = new EditorTodosDraft({
    capture: (value: TextValue, owner: string): number | undefined => this.alive && this.editingEnabled && owner === this.ownerKey ? this.onCapture(value, owner) : undefined,
    isCurrent: (owner: string, revision: number, value: TextValue): boolean => this.alive && this.editingEnabled && owner === this.ownerKey && this.isCurrent(owner, revision, value),
    count: (text: string, owned: () => boolean): Promise<number> => this.count(text, owned),
    format: (oldValue: TextValue, newValue: TextValue, remaining: number, owned: () => boolean): Promise<EditorTodoFormatResult> => this.format(oldValue, newValue, remaining, owned),
    changed: (): void => this.syncView(),
    failed: (_owner: string, _message: string): void => {},
    id: (): string => 'todo_' + (++this.serial)
  });

  aboutToAppear(): void { this.alive = true; this.sourceChanged(); }
  aboutToDisappear(): void {
    this.focusIntentChanged(); this.finishDrag(); this.alive = false;
    this.areas.clear(); this.visibleRows.clear(); this.model.stop();
  }
  private t(value: string): string { return uiText(value, this.locale); }
  private sourceChanged(): void {
    if (this.drag && !this.ownsDrag(this.drag)) { this.finishDrag(); }
    if (!this.alive || !this.ownerKey) { return; }
    const value: TextValue = copyText(this.source);
    // Prop watchers may deliver revision and source separately. Only the full
    // parent-owned snapshot can replace rows or cancel an in-flight formatter.
    if (!this.isCurrent(this.ownerKey, this.revision, value)) { return; }
    if (this.state.owner !== this.ownerKey) {
      this.focusIntentChanged(); this.finishDrag(); this.areas.clear(); this.visibleRows.clear();
    }
    try {
      const owner = this.ownerKey, revision = this.revision, previousRevision = this.state.revision;
      this.model.bind(owner, revision, value);
      if (!this.editingEnabled) { this.model.stop(); }
      else if (previousRevision !== revision && this.canRestorePasteFocus(owner, revision)) {
        const selected = this.state.rows.find((row: EditorTodoRow): boolean => row.value.selection_extent >= 0);
        if (selected) { this.requestRowFocus(this.ticket(selected), (): boolean => this.canRestorePasteFocus(owner, revision)); }
      }
    }
    catch (error) {
      // Do not borrow a previous owner's status when this source cannot bind.
      const status = new EditorTodosStatus(); status.owner = this.ownerKey; status.revision = this.revision;
      status.value = copyText(this.source); status.raw_capture_complete = false; status.business_ready = false;
      status.capture_error = String(error); this.onStatus(status);
    }
  }
  private availabilityChanged(): void { if (this.editingEnabled) { this.sourceChanged(); } else { this.focusIntentChanged(); this.finishDrag(); this.model.stop(); } }
  private dragAvailabilityChanged(): void { if (!this.dragEnabled) { this.finishDrag(); } }
  private focusIntentChanged(): void { this.focusIntentEpoch++; this.cancelFocus(); }
  private syncView(): void {
    if (!this.alive) { return; }
    this.state = this.model.view();
    if (this.drag && !this.ownsDrag(this.drag)) { this.finishDrag(); }
    if (this.state.owner === this.ownerKey) {
      this.onStatus(this.model.status());
    }
  }
  private ticket(row: EditorTodoRow): EditorTodoTicket {
    const result = new EditorTodoTicket(); result.owner = this.state.owner; result.id = row.id; result.incarnation = row.incarnation; return result;
  }
  private ownsIdentity(ticket: EditorTodoTicket): boolean {
    const row = this.model.row(ticket.id);
    return this.alive && ticket.owner === this.ownerKey && ticket.owner === this.state.owner && !!row && row.incarnation === ticket.incarnation;
  }
  private owns(ticket: EditorTodoTicket): boolean {
    return this.editingEnabled && this.ownsIdentity(ticket) && this.isCurrent(this.state.owner, this.state.revision, copyText(this.state.value));
  }
  private uncapturedFor(ticket: EditorTodoTicket, event: string): void {
    if (this.ownsIdentity(ticket)) { this.onUncaptured(ticket.owner, ticket.id, event); }
  }
  private element(row: string, owner: string = this.state.owner): string { return 'editor-todo-' + encodeURIComponent(owner) + '-' + row; }
  private async inputFor(ticket: EditorTodoTicket, text: string, preview?: PreviewText): Promise<void> {
    if (!this.editingEnabled) { this.uncapturedFor(ticket, todoInputEvent(text, preview)); return; }
    if (!this.owns(ticket)) { return; }
    await this.model.input(ticket, text, preview?.value || '', preview?.offset ?? -1);
  }
  private async selectionFor(ticket: EditorTodoTicket, base: number, extent: number): Promise<void> {
    if (!this.editingEnabled) { this.uncapturedFor(ticket, todoSelectionEvent(base, extent)); return; }
    if (this.owns(ticket)) { await this.model.selection(ticket, base, extent); }
  }
  private async retryFor(ticket: EditorTodoTicket): Promise<void> {
    if (this.owns(ticket) && this.model.canRetry(ticket)) { await this.model.retryFormat(ticket); }
  }
  private focusFor(ticket: EditorTodoTicket): void {
    if (!this.owns(ticket)) { return; }
    this.focusIntentChanged();
    this.model.focus(ticket); this.onRowFocused(ticket.owner, ticket.id);
  }
  private async addRow(): Promise<void> {
    const owner: string = this.state.owner;
    this.focusIntentChanged();
    const epoch: number = this.focusIntentEpoch, intent: number = this.focusIntent;
    try {
      const id: string | undefined = await this.model.add();
      if (!id || !this.alive || owner !== this.ownerKey || epoch !== this.focusIntentEpoch || intent !== this.focusIntent) { return; }
      const ticket = this.model.ticket(id);
      // A completed model Add is not proof that ArkUI has mounted its field.
      // Wait for that row's measured area, reveal it, then focus in a later frame.
      this.requestRowFocus(ticket);
    } catch (error) {
      // A failed nonmutating Add count is not a missing raw capture or a
      // failed formatter for the current text. Parent still validates save.
      if (this.alive && owner === this.ownerKey) { this.state.error = String(error); }
    }
  }
  private requestRowFocus(ticket: EditorTodoTicket, owned?: () => boolean): void {
    this.cancelFocus(); this.focusTicket = ticket; this.focusRequestIntent = this.focusIntent;
    this.focusRequestOwned = owned; this.queueFocus();
  }
  private cancelFocus(): void {
    if (this.focusTimer !== -1) { clearTimeout(this.focusTimer); }
    this.focusTimer = -1; this.focusTicket = undefined; this.focusAttempt = 0; this.focusRevealed = false; this.focusRequestOwned = undefined;
  }
  private queueFocus(): void {
    if (!this.focusTicket || this.focusTimer !== -1) { return; }
    this.focusTimer = setTimeout((): void => { this.focusTimer = -1; this.focusAddedRow(); }, 32);
  }
  private focusAddedRow(): void {
    const ticket = this.focusTicket;
    if (!ticket || !this.owns(ticket) || this.focusRequestIntent !== this.focusIntent ||
      (this.focusRequestOwned && !this.focusRequestOwned())) { this.cancelFocus(); return; }
    if (++this.focusAttempt > 12) { this.cancelFocus(); return; }
    const area = this.areas.get(ticket.id);
    if (!area || area.incarnation !== ticket.incarnation) { this.queueFocus(); return; }
    const element = this.element(ticket.id, ticket.owner);
    if (!this.focusRevealed || this.focusAttempt % 3 === 0) {
      this.focusRevealed = true; this.onRevealRow(ticket.owner, ticket.id, element); this.queueFocus(); return;
    }
    try {
      this.getUIContext().getFocusController().requestFocus(element); this.cancelFocus();
    } catch (_) {
      // API26 throws 150003 for a not-yet-mounted, clipped or disabled field.
      // It is a presentation delay: do not lose the row or terminate the app.
      this.queueFocus();
    }
  }
  private removeFor(ticket: EditorTodoTicket): void { if (this.owns(ticket)) { this.model.remove(ticket); } }
  private moveFor(ticket: EditorTodoTicket, delta: number): void { if (this.owns(ticket)) { this.model.move(ticket, delta); } }
  private canDragRows(): boolean {
    return this.dragEnabled && this.editingEnabled && this.state.rows.length > 1 && this.model.canChangeRows();
  }
  private startDrag(ticket: EditorTodoTicket): DragItemInfo {
    this.finishDrag();
    if (!this.canDragRows() || !this.owns(ticket)) { return {}; }
    const row = this.model.row(ticket.id), drag = this.model.beginDrag(ticket);
    if (!row || !drag) { return {}; }
    const nonce = util.generateRandomUUID(true);
    this.drag = { row: drag, nonce };
    this.reordering = true;
    this.getUIContext().getFocusController().clearFocus();
    return { extraInfo: nonce, builder: (): void => { this.TodoDragPreview(row.display_text); } };
  }
  private ownsDrag(held: DraftTodoDrag): boolean {
    return this.drag === held && this.alive && this.dragEnabled && this.editingEnabled &&
      held.row.owner === this.ownerKey && this.model.ownsDrag(held.row);
  }
  private matchingDrag(extra: string | undefined): DraftTodoDrag | undefined {
    const held = this.drag;
    return held && dragPayloadMatches(extra, held.nonce) && this.ownsDrag(held) ? held : undefined;
  }
  private listId(): string { return 'editor-todo-list:' + encodeURIComponent(this.ownerKey); }
  private rowId(id: string, owner: string): string { return 'editor-todo-row:' + encodeURIComponent(owner) + ':' + id; }
  private rowIndex(id: string): number { return this.state.rows.findIndex((row: EditorTodoRow): boolean => row.id === id); }
  private rowSnapshot(row: EditorTodoRow): EditorTodoRow {
    // A keyed row keeps the argument from its first build. Read the latest
    // projection for that same native input before updating its text.
    const live = this.state.rows[this.rowIndex(row.id)];
    return live?.incarnation === row.incarnation ? live : row;
  }
  private viewport(): CardDragBounds | undefined {
    return componentDragBounds(this.getUIContext(), this.dragViewportId || this.listId());
  }
  private rememberVisibleRow(ticket: EditorTodoTicket, visible: boolean): void {
    if (visible && this.ownsIdentity(ticket)) { this.visibleRows.set(ticket.id, ticket.incarnation); }
    else if (this.visibleRows.get(ticket.id) === ticket.incarnation) { this.visibleRows.delete(ticket.id); }
  }
  private insertionAt(held: DraftTodoDrag, point: CardDragPoint, viewport: CardDragBounds | undefined): DragInsertion | undefined {
    if (!viewport || !cardDropSide(point, viewport)) { return undefined; }
    for (const row of this.state.rows) {
      if (row.id === held.row.id || this.visibleRows.get(row.id) !== row.incarnation) { continue; }
      const bounds = componentDragBounds(this.getUIContext(), this.rowId(row.id, held.row.owner));
      const side = bounds ? cardDropSide(point, bounds) : undefined;
      if (side) { return { target: row.id, side }; }
    }
    return undefined;
  }
  private showInsertion(insertion: DragInsertion | undefined): void {
    if (this.insertion?.target !== insertion?.target || this.insertion?.side !== insertion?.side) { this.insertion = insertion; }
  }
  private hoverRows(event: DragEvent, extra: string | undefined): void {
    if (!this.drag) { return; }
    const held = this.matchingDrag(extra);
    if (!held) { event.setResult(DragResult.DROP_DISABLED); return; }
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    const viewport = this.viewport();
    held.point = point;
    this.showInsertion(this.insertionAt(held, point, viewport));
    // The parent can scroll a different row under a stationary pointer.
    // The list receives the drop and checks the current geometry.
    event.setResult(DragResult.DROP_ENABLED);
    event.dragBehavior = DragBehavior.MOVE;
    if (this.dragViewportId && viewport && cardDragScrollDelta(point, viewport) && this.dragTimer === -1) {
      this.dragTimer = setInterval((): void => this.scrollHeldRow(held), 16);
    }
  }
  private scrollHeldRow(held: DraftTodoDrag): void {
    if (this.drag !== held) { return; }
    if (!this.ownsDrag(held)) { this.finishDrag(); return; }
    const point = held.point;
    if (!point) { this.stopDragScroll(); return; }
    this.showInsertion(this.insertionAt(held, point, this.viewport()));
    if (!this.onScrollDrag(held.row.owner, point)) { this.stopDragScroll(); }
  }
  private dropRows(event: DragEvent, extra: string | undefined): void {
    if (!this.drag) { return; }
    const held = this.matchingDrag(extra);
    if (!held) { event.setResult(DragResult.DRAG_FAILED); return; }
    const point: CardDragPoint = { x: event.getWindowX(), y: event.getWindowY() };
    const insertion = this.insertionAt(held, point, this.viewport());
    const target = insertion ? this.model.ticket(insertion.target) : undefined;
    event.setResult(target ? DragResult.DRAG_SUCCESSFUL : DragResult.DRAG_FAILED);
    this.finishDrag();
    if (target && insertion) { this.model.drop(held.row, target, insertion.side === 'after'); }
  }
  private stopDragScroll(): void {
    if (this.dragTimer !== -1) { clearInterval(this.dragTimer); this.dragTimer = -1; }
  }
  private leaveRows(): void {
    if (this.drag) { this.drag.point = undefined; }
    this.stopDragScroll();
    this.showInsertion(undefined);
  }
  private finishDrag(): void {
    this.leaveRows();
    this.drag = undefined;
    this.reordering = false;
  }
  private areaFor(ticket: EditorTodoTicket, area: Area): void {
    if (!this.owns(ticket)) { return; }
    if (typeof area.globalPosition.y !== 'number' || typeof area.height !== 'number' ||
      !Number.isFinite(area.globalPosition.y) || !Number.isFinite(area.height) || area.height <= 0) { this.areas.delete(ticket.id); return; }
    const result = new TodoRowArea(); result.incarnation = ticket.incarnation; result.top = area.globalPosition.y; result.height = area.height;
    this.areas.set(ticket.id, result);
  }
  private actionId(action: string, ticket: EditorTodoTicket): string {
    return 'editor-todo-' + action + ':' + encodeURIComponent(ticket.owner) + ':' + ticket.id;
  }
  @Builder
  private icon(code: number, size: number, color: string) {
    Text(String.fromCodePoint(code)).fontFamily('MorrowIcons').fontSize(size).fontColor(color)
      .width(size).height(size).textAlign(TextAlign.Center).accessibilityLevel('no')
  }
  @Builder
  private action(id: string, code: number, description: string, allowed: boolean, run: () => void) {
    Button({ type: ButtonType.Normal }) { this.icon(code, 17, this.controlInk || this.muted) }
      .backgroundColor(Color.Transparent).padding(0).borderRadius(12).height(40).width(40)
      .id(id).accessibilityText(this.t(description)).bindTips(this.t(description))
      .enabled(this.editingEnabled && allowed).onClick(run)
  }
  @Builder
  private TodoDragPreview(label: string) {
    ReorderPreview(label, this.family, this.ink, this.accent, this.previewSurface, this.radius)
  }
  @Builder
  private dragHandle(ticket: EditorTodoTicket) {
    Button({ type: ButtonType.Normal }) { this.icon(0xf6e3, 18, this.muted) }
      .backgroundColor(Color.Transparent).padding(0).borderRadius(12).height(40).width(36)
      .id(this.actionId('drag', ticket)).accessibilityText(this.t('拖拽排序')).bindTips(this.t('拖拽排序'))
      .enabled(this.canDragRows())
      .draggable(this.canDragRows()).onDragStart((): DragItemInfo => this.startDrag(ticket))
      .onDragEnd((): void => this.finishDrag())
  }
  @Builder
  private rowEditor(row: EditorTodoRow, ticket: EditorTodoTicket) {
    Stack() {
      Column() {
        Row() {
          Text(this.t('提示') + ' ' + (this.rowIndex(row.id) + 1).toString().padStart(2, '0'))
            .fontFamily(this.family).fontSize(11).fontColor(this.accent).fontWeight(600).layoutWeight(1)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).id(this.actionId('label', ticket))
          this.dragHandle(ticket)
          this.action(this.actionId('up', ticket), 0xf57e, '上移', this.model.canChangeRows() && this.rowIndex(row.id) > 0,
            (): void => this.moveFor(ticket, -1))
          this.action(this.actionId('down', ticket), 0xf575, '下移',
            this.model.canChangeRows() && this.rowIndex(row.id) < this.state.rows.length - 1, (): void => this.moveFor(ticket, 1))
          this.action(this.actionId('remove', ticket), 0xf647, '删除此条', this.model.canChangeRows(), (): void => this.removeFor(ticket))
        }.width('100%')
        EditorTodoRowInput({ row: this.rowSnapshot(row), owner: ticket.owner, elementId: this.element(row.id),
          editingEnabled: this.editingEnabled && this.model.canEdit(row.id), ink: this.ink, muted: this.muted, accent: this.accent, family: this.family, locale: this.locale,
          reordering: this.reordering, hardwareKeyboard: this.hardwareKeyboard,
          onInput: (captured: EditorTodoTicket, text: string, preview?: PreviewText): Promise<void> => this.inputFor(captured, text, preview),
          onSelection: (captured: EditorTodoTicket, base: number, extent: number): Promise<void> => this.selectionFor(captured, base, extent),
          onUncaptured: (captured: EditorTodoTicket, event: string): void => this.uncapturedFor(captured, event),
          onKeyDown: (captured: EditorTodoTicket, event: KeyEvent, focused: () => boolean): boolean =>
            this.owns(captured) && this.onRowKeyDown(captured.owner, event, focused),
          onRowFocus: (captured: EditorTodoTicket): void => this.focusFor(captured)
        })
        if (this.rowSnapshot(row).pending) { Text(this.t('正在检查…')).fontSize(11).fontColor(this.muted).width('100%') }
        if (this.state.retry_row_id === row.id) {
          Button(this.t('重新检查'), { type: ButtonType.Normal }).fontSize(12).fontColor(this.accent)
            .backgroundColor(this.surface).borderRadius(12)
            .enabled(this.editingEnabled && this.model.canRetry(ticket)).onClick((): void => { this.retryFor(ticket); })
        }
      }.width('100%').padding({ left: 16, right: 12, top: 6, bottom: 14 }).alignItems(HorizontalAlign.Start)
        .backgroundColor(alpha(this.previewSurface, this.dark ? .3 : .58)).border({ width: 1, color: this.line, radius: this.radius })
      if (this.insertion?.target === row.id) {
        ReorderLine('editor-todo-insert:' + this.insertion!.side + ':' + row.id, this.insertion!.side, this.accent)
      }
    }.width('100%').id(this.rowId(row.id, ticket.owner))
      .onAreaChange((_old: Area, next: Area): void => this.areaFor(ticket, next))
      .onVisibleAreaChange([0], (visible: boolean): void => this.rememberVisibleRow(ticket, visible))
      .onDisAppear((): void => this.rememberVisibleRow(ticket, false))
  }
  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Row() { this.icon(0xf796, 23, this.accent) }
          .padding(10).backgroundColor(alpha(this.accent, .12)).borderRadius(this.radius * 14 / 18)
        Text(this.title).fontFamily(this.family).fontSize(18).fontWeight(600).fontColor(this.ink).layoutWeight(1)
        Text(this.state.rows.length + ' / 100').fontFamily(this.family).fontSize(12).fontColor(this.muted).id('editor-todo-count')
      }.width('100%')
      Text(this.t('一条一张卡片，可添加、删除或拖拽排序。随当前卡片一起保存。'))
        .fontFamily(this.family).fontSize(12).fontColor(this.muted).lineHeight(19.2).width('100%')
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 8 }) {
            this.icon(0xf537, 18, this.accent)
            Text(this.t('添加一条')).fontFamily(this.family).fontSize(13).fontColor(this.accent)
          }
        }.id('editor-todo-add').height(40).padding({ left: 16, right: 16 }).backgroundColor(alpha(this.accent, .12))
          .accessibilityText(this.t('添加一条'))
          .enabled(this.editingEnabled && this.model.canChangeRows() && this.state.rows.length < 100 && this.state.count >= 0 && this.state.count < 1000)
          .onClick((): void => { this.addRow(); })
        Text((this.state.counting ? this.t('计数中…') : this.state.count >= 0 ? this.state.count + ' / 1000' : this.t('字数未确认')))
          .fontFamily(this.family).fontSize(12).fontColor(this.muted).id('editor-todo-length')
      }.width('100%')
      if (!this.state.rows.length) {
        Text(this.t('还没有文案。添加一条，或直接保存以恢复默认。')).fontFamily(this.family).fontSize(12).fontColor(this.muted).padding(20)
      }
      ForEach(this.state.rows, (row: EditorTodoRow): void => { this.rowEditor(row, this.ticket(row)); },
        (row: EditorTodoRow): string => this.state.owner + ':' + row.id + ':' + row.incarnation.toString())
      if (this.state.notice) { Text(this.t(this.state.notice)).fontFamily(this.family).fontSize(12).fontColor(this.muted).width('100%') }
      if (this.state.error) { Text(this.t(this.state.error)).fontFamily(this.family).fontSize(12).fontColor(this.accent).width('100%') }
      Text(this.t('空白条目会忽略 · 保存后生效')).fontFamily(this.family).fontSize(11).fontColor(this.muted).width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).id(this.listId())
      .onDragEnter((event: DragEvent, extra?: string): void => this.hoverRows(event, extra))
      .onDragMove((event: DragEvent, extra?: string): void => this.hoverRows(event, extra))
      .onDragLeave((): void => this.leaveRows())
      .onDrop((event: DragEvent, extra?: string): void => this.dropRows(event, extra))
  }
}

@Component
struct EditorTodoRowInput {
  @Prop @Watch('rowChanged') row: EditorTodoRow = new EditorTodoRow();
  @Prop owner: string = '';
  @Prop elementId: string = '';
  @Prop editingEnabled: boolean = true;
  @Prop reordering: boolean = false;
  @Prop hardwareKeyboard: boolean = false;
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  onInput: (ticket: EditorTodoTicket, text: string, preview?: PreviewText) => Promise<void> = async (): Promise<void> => {};
  onSelection: (ticket: EditorTodoTicket, base: number, extent: number) => Promise<void> = async (): Promise<void> => {};
  onUncaptured: (ticket: EditorTodoTicket, event: string) => void = (): void => {};
  onRowFocus: (ticket: EditorTodoTicket) => void = (): void => {};
  onKeyDown: (ticket: EditorTodoTicket, event: KeyEvent, focused: () => boolean) => boolean =
    (_ticket: EditorTodoTicket, _event: KeyEvent, _focused: () => boolean): boolean => false;
  @State private text: string = '';
  @State private session: EditorTodoTicket = new EditorTodoTicket();
  private controller: TextAreaController = new TextAreaController();
  private alive: boolean = false;
  @State private focused: boolean = false;
  private serial: number = 0;
  private expectedBase: number = -1;
  private expectedExtent: number = -1;
  private nativeBase: number = -1;
  private nativeExtent: number = -1;
  private documentSelection?: DocumentSelection;
  private extendingSelection: boolean = false;
  private awaitingNativeSelection: boolean = false;
  private mountedOnce: boolean = false;
  private everFocused: boolean = false;
  private initialEcho: TodoInitialDisplayEcho | undefined = undefined;

  aboutToAppear(): void {
    const firstMount: boolean = !this.mountedOnce; this.mountedOnce = true;
    this.alive = true; this.rowChanged();
    if (firstMount) {
      const ticket = new EditorTodoTicket(); ticket.owner = this.session.owner; ticket.id = this.session.id; ticket.incarnation = this.session.incarnation;
      const echo: TodoInitialDisplayEcho = { controller: this.controller, ticket, value: copyText(this.row.value), display: this.row.display_text, control: this.text, pending: this.row.pending };
      this.initialEcho = echo;
    }
  }
  aboutToDisappear(): void { this.initialEcho = undefined; this.alive = false; this.focused = false; this.serial++; this.controller.stopEditing(); }
  private ownsIdentity(ticket: EditorTodoTicket): boolean {
    return this.alive && ticket.owner === this.owner && ticket.id === this.row.id && ticket.incarnation === this.row.incarnation;
  }
  private owns(ticket: EditorTodoTicket): boolean { return this.editingEnabled && this.ownsIdentity(ticket); }
  private rowChanged(): void {
    this.initialEcho = undefined;
    if (!this.alive) { return; }
    const fresh = new EditorTodoTicket(); fresh.owner = this.owner; fresh.id = this.row.id; fresh.incarnation = this.row.incarnation;
    const replaced = this.session.owner !== fresh.owner || this.session.id !== fresh.id || this.session.incarnation !== fresh.incarnation;
    const textChanged = this.text !== this.row.display_text;
    this.session = fresh; this.text = this.row.display_text;
    if (replaced || textChanged) {
      this.expectedBase = -1; this.expectedExtent = -1; this.documentSelection = undefined;
    }
    if (replaced) { this.nativeBase = -1; this.nativeExtent = -1; this.awaitingNativeSelection = false; }
    const serial: number = ++this.serial, value = copyText(this.row.value);
    if (this.row.pending || value.composing_start !== -1 || value.composing_end !== -1 || value.selection_base < 0 || value.selection_extent < 0) { return; }
    // During ordinary typing the control owns the moving caret. The journal's
    // previous selection can arrive before the native selection callback.
    if (!textChanged && (this.awaitingNativeSelection ||
      (value.selection_base === this.nativeBase && value.selection_extent === this.nativeExtent))) { return; }
    if (value.selection_base === this.expectedBase && value.selection_extent === this.expectedExtent) { return; }
    setTimeout((): void => {
      if (this.owns(fresh) && serial === this.serial && this.focused) {
        this.expectedBase = value.selection_base; this.expectedExtent = value.selection_extent;
        this.controller.setTextSelection(value.selection_base, value.selection_extent);
      }
    }, 0);
  }
  private changeFor(ticket: EditorTodoTicket, text: string, preview?: PreviewText): void {
    if (!this.ownsIdentity(ticket)) { return; }
    // Only the first admitted callback of a new control can acknowledge its
    // already-set initial display. A refresh, focus or prior input revokes this
    // capability; equal text by itself never clears a missing capture/Unknown.
    const echo = this.initialEcho; this.initialEcho = undefined;
    if (echo && echo.controller === this.controller && echo.ticket.owner === ticket.owner && echo.ticket.id === ticket.id &&
      echo.ticket.incarnation === ticket.incarnation && !this.everFocused && !this.focused && !echo.pending && !this.row.pending &&
      echo.value.composing_start === -1 && echo.value.composing_end === -1 && samePasteTarget(echo.value, this.row.value) &&
      echo.value.text === echo.display && echo.display === this.row.display_text && echo.control === this.text && text === echo.display && text === echo.control &&
      (preview === undefined || (!!preview && preview.value === '' && preview.offset === -1))) { return; }
    if (!this.editingEnabled) {
      this.onUncaptured(ticket, todoInputEvent(text, preview)); return;
    }
    this.documentSelection = undefined;
    this.serial++; this.awaitingNativeSelection = true;
    this.text = text; this.expectedBase = -1; this.expectedExtent = -1;
    this.onInput(ticket, text, preview);
  }
  private selectionFor(ticket: EditorTodoTicket, base: number, extent: number): void {
    // Unfocused construction callbacks describe the native control, not a new
    // raw selection. A disabled focused row can still deliver a real event.
    if (this.extendingSelection || !this.ownsIdentity(ticket) || !this.focused) { return; }
    this.serial++; this.awaitingNativeSelection = false; this.nativeBase = base; this.nativeExtent = extent;
    const selection = this.documentSelection;
    if (selection && (selection.start !== base || selection.end !== extent)) { this.documentSelection = undefined; }
    if (this.expectedBase >= 0 && this.expectedExtent >= 0 && base === this.expectedBase && extent === this.expectedExtent) {
      this.expectedBase = -1; this.expectedExtent = -1; return;
    }
    this.expectedBase = -1; this.expectedExtent = -1;
    if (!this.editingEnabled) { this.onUncaptured(ticket, todoSelectionEvent(base, extent)); return; }
    this.onSelection(ticket, base, extent);
  }
  private focusFor(ticket: EditorTodoTicket, focused: boolean): void {
    if (!this.ownsIdentity(ticket)) { return; }
    this.initialEcho = undefined;
    if (focused) { this.everFocused = true; }
    if (!focused) {
      this.focused = false; this.serial++; this.awaitingNativeSelection = false;
      this.expectedBase = -1; this.expectedExtent = -1; this.documentSelection = undefined; return;
    }
    if (!this.editingEnabled) { return; }
    this.focused = true; this.onRowFocus(ticket);
  }

  private canSelect(ticket: EditorTodoTicket): boolean {
    const value = this.row.value;
    return this.focused && this.owns(ticket) && !this.reordering && !this.row.pending && this.text === value.text &&
      value.composing_start === -1 && value.composing_end === -1;
  }

  private applyDocumentSelection(selection: DocumentSelection): void {
    this.serial++;
    this.expectedBase = -1; this.expectedExtent = -1;
    this.documentSelection = selection;
    if (selection.start === selection.end) { this.controller.caretPosition(selection.start); }
    else { this.controller.setTextSelection(selection.start, selection.end, { menuPolicy: MenuPolicy.HIDE }); }
  }

  private selectDocumentBoundary(ticket: EditorTodoTicket, event: KeyEvent): boolean {
    const boundary = documentSelectionKey(event);
    if (!boundary || !this.canSelect(ticket)) { return false; }
    const selection = selectionToDocumentBoundary(boundary, this.text.length, this.controller.getCaretOffset()?.index ?? -1,
      this.nativeBase, this.nativeExtent, this.documentSelection);
    if (!selection) { return false; }
    this.applyDocumentSelection(selection);
    return true;
  }

  private dispatchSelectionKey(ticket: EditorTodoTicket, event: KeyEvent): boolean {
    const dispatch = (): boolean => this.getUIContext().dispatchKeyEvent(this.elementId, event);
    const selection = this.documentSelection;
    if (!selection || !isSelectionNavigationKey(event) || !this.canSelect(ticket)) { return dispatch(); }
    const caret = this.controller.getCaretOffset()?.index ?? -1;
    if (!matchesDocumentSelection(selection, caret, this.nativeBase, this.nativeExtent)) { return dispatch(); }
    const horizontalExtent = horizontalSelectionExtent(event, this.text, selection);
    if (horizontalExtent >= 0) {
      this.applyDocumentSelection(selectionAtExtent(selection.anchor, horizontalExtent));
      return true;
    }
    if (!backwardSelectionNeedsCaret(selection, caret)) { return dispatch(); }

    let extent = selection.start;
    let handled = false;
    this.extendingSelection = true;
    try {
      this.controller.caretPosition(extent);
      if (this.controller.getCaretOffset()?.index === extent) {
        handled = dispatch();
        const movedCaret = this.controller.getCaretOffset()?.index ?? -1;
        if (Number.isInteger(movedCaret) && movedCaret >= 0 && movedCaret <= this.text.length) { extent = movedCaret; }
      }
    } finally {
      this.extendingSelection = false;
      if (this.documentSelection === selection && this.canSelect(ticket)) {
        this.applyDocumentSelection(selectionAtExtent(selection.anchor, extent));
      }
    }
    return handled;
  }
  @Builder
  private field(ticket: EditorTodoTicket) {
    TextArea({ text: this.text, placeholder: uiText('写下一句话…', this.locale), controller: this.controller })
      .barState(BarState.Off)
      .focusable(!this.reordering).enableKeyboardOnFocus(!this.reordering && !this.hardwareKeyboard)
      .customKeyboard(this.hardwareKeyboard ? HardwareKeyboard : undefined)
      .id(this.elementId).enabled(this.editingEnabled).fontFamily(this.family).fontSize(14).fontColor(this.ink).placeholderColor(this.muted)
      .caretColor(this.accent).selectedBackgroundColor(alpha(this.accent, .22))
      .backgroundColor(Color.Transparent).borderRadius(0).borderWidth({ bottom: this.focused ? 1 : 0 }).borderColor(this.accent)
      .padding({ top: 8, bottom: 8 }).width('100%').lineHeight('23.1fp')
      .minLines(1).maxLines(3, { overflowMode: MaxLinesMode.SCROLL }).textOverflow(TextOverflow.None)
      .enablePreviewText(true).onChange((text: string, preview?: PreviewText): void => this.changeFor(ticket, text, preview))
      .onTextSelectionChange((base: number, extent: number): void => this.selectionFor(ticket, base, extent))
      .onTouch((event: TouchEvent): void => { if (event.type === TouchType.Down) { this.documentSelection = undefined; } })
      .onMouse((event: MouseEvent): void => { if (event.action === MouseAction.Press) { this.documentSelection = undefined; } })
      .onKeyPreIme((event: KeyEvent): boolean => {
        if (event.type !== KeyType.Down || !this.focused || this.awaitingNativeSelection || !this.ownsIdentity(ticket)) { return false; }
        return this.onKeyDown(ticket, event, (): boolean => this.focused && this.ownsIdentity(ticket)) ||
          this.selectDocumentBoundary(ticket, event);
      })
      .onFocus((): void => this.focusFor(ticket, true)).onBlur((): void => this.focusFor(ticket, false))
  }
  build() {
    Stack() { this.field(this.session) }
    .width('100%').onKeyEventDispatch((event: KeyEvent): boolean => this.dispatchSelectionKey(this.session, event))
  }
}
