import { LengthMetrics } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { TipItem, alpha, maxTipItems, maxTipTextLength } from '../model/Appearance';
import { CardDragBounds, CardDragPoint, DragInsertion, cardDragScrollDelta, cardDropSide } from '../model/CardOrder';
import { uiText } from '../model/UiStrings';
import { componentDragBounds, ReorderLine, ReorderPreview } from './ReorderUi';
import { HardwareKeyboard } from './HardwareKeyboard';

interface TipGesture {
  id: string;
  epoch: number;
  revision: number;
  point?: CardDragPoint;
}

@Component
export struct WorkspaceTipEditor {
  @Prop @Watch('routeChanged') epoch: number = 0;
  @Prop @Watch('routeChanged') active: boolean = false;
  @Prop @Watch('draftChanged') revision: number = 0;
  @Prop rows: TipItem[] = [];
  @Prop caption: string = '';
  @Prop daily: boolean = false;
  @Prop locale: string = 'zh';
  @Prop dark: boolean = false;
  @Prop accent: string = '#7662BA';
  @Prop surface: string = '#FFFFFF';
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop line: string = '#DDD8E8';
  @Prop radius: number = 18;
  @Prop family: string = 'HarmonyOS Sans';
  @Prop motion: boolean = true;
  @Prop hardware: boolean = false;
  scroller: Scroller = new Scroller();
  owns: (epoch: number, revision: number) => boolean = (): boolean => false;
  append: (epoch: number) => string = (): string => '';
  reset: (epoch: number) => void = (): void => {};
  edit: (id: string, text: string, epoch: number) => void = (): void => {};
  focus: (id: string, epoch: number) => void = (): void => {};
  move: (id: string, delta: number, epoch: number) => void = (): void => {};
  remove: (id: string, epoch: number) => void = (): void => {};
  reorder: (source: string, target: string, after: boolean, epoch: number, revision: number) => void = (): void => {};

  @State private focused: string = '';
  @State private dragging: string = '';
  @State private insertion: DragInsertion | undefined = undefined;
  @State private previewX: number = 0;
  @State private previewY: number = 0;
  private mounted: boolean = false;
  private pending: TipGesture | undefined = undefined;
  private focusTimer: number = -1;
  private drag: TipGesture | undefined = undefined;
  private dragTimer: number = -1;
  private visible: Set<string> = new Set<string>();

  aboutToAppear(): void { this.mounted = true; }
  aboutToDisappear(): void {
    this.mounted = false;
    this.routeChanged();
  }
  private routeChanged(): void {
    this.cancelFocus(); this.stopDrag();
    this.focused = '';
    if (!this.mounted) { this.visible.clear(); }
  }
  private draftChanged(): void {
    if (this.drag && this.drag.revision !== this.revision) { this.stopDrag(); }
    if (this.pending && this.revision > this.pending.revision) { this.cancelFocus(); }
  }
  private t(label: string): string { return uiText(label, this.locale); }
  private rowIndex(id: string): number { return this.rows.findIndex((entry: TipItem): boolean => entry.id === id); }
  private rowText(id: string): string { return id === 'caption' ? this.caption : this.rows[this.rowIndex(id)]?.text ?? ''; }
  private rowLabel(id: string): string {
    return id === 'caption' ? this.t('底部短句') :
      this.t(this.daily ? '小事' : '提示') + ' ' + (this.rowIndex(id) + 1).toString().padStart(2, '0');
  }
  private current(ticket: TipGesture): boolean {
    return this.mounted && this.active && this.epoch === ticket.epoch && this.revision === ticket.revision &&
      this.owns(ticket.epoch, ticket.revision) && this.rowIndex(ticket.id) >= 0;
  }
  private bounds(id: string): CardDragBounds | undefined { return componentDragBounds(this.getUIContext(), id); }

  private cancelFocus(): void {
    if (this.focusTimer !== -1) { clearTimeout(this.focusTimer); this.focusTimer = -1; }
    this.pending = undefined;
  }
  private add(): void {
    if (!this.active || this.rows.length >= maxTipItems) { return; }
    this.cancelFocus(); this.stopDrag();
    const epoch = this.epoch, revision = this.revision + 1;
    const id = this.append(epoch);
    if (!id) { return; }
    const ticket: TipGesture = { id, epoch, revision };
    this.pending = ticket;
    this.focusTimer = setTimeout((): void => this.reveal(ticket, 0, false), 16);
  }
  private reveal(ticket: TipGesture, attempt: number, scrolled: boolean): void {
    if (this.pending !== ticket) { return; }
    this.focusTimer = -1;
    if (!this.mounted || !this.active || ticket.epoch !== this.epoch ||
      !this.owns(ticket.epoch, ticket.revision) || attempt > 14) { this.cancelFocus(); return; }
    // The append receipt can precede the first measured frame of the field.
    const viewport = this.bounds('settings-scroll');
    const row = this.bounds('tip-row:' + ticket.id);
    const field = this.bounds('tip-text:' + ticket.id);
    let wait = 24, sent = scrolled;
    if (viewport && row && field && this.current(ticket)) {
      try {
        if (!scrolled) {
          const available = viewport.bottom - viewport.top - (row.bottom - row.top);
          const delta = row.top - viewport.top - Math.max(0, available) * .35;
          const duration = this.motion ? 220 : 0;
          this.scroller.scrollTo({ xOffset: 0, yOffset: Math.max(0, this.scroller.currentOffset().yOffset + delta),
            animation: duration ? { duration, curve: Curve.Ease } : false });
          sent = true; wait = duration + 32;
        } else if (field.bottom > viewport.top && field.top < viewport.bottom) {
          this.getUIContext().getFocusController().requestFocus('tip-text:' + ticket.id);
          this.cancelFocus(); return;
        } else { sent = false; }
      } catch (_) { this.cancelFocus(); return; }
    }
    this.focusTimer = setTimeout((): void => this.reveal(ticket, attempt + 1, sent), wait);
  }
  private rowFocus(id: string, epoch: number, focused: boolean): void {
    if (!this.mounted || !this.active || this.epoch !== epoch || (!focused && this.focused !== id)) { return; }
    if (focused && this.pending && this.pending.id !== id) { this.cancelFocus(); }
    this.focused = focused ? id : '';
    this.focus(this.focused, epoch);
  }
  private stopDrag(): void {
    if (this.dragTimer !== -1) { clearInterval(this.dragTimer); this.dragTimer = -1; }
    this.drag = undefined; this.dragging = ''; this.insertion = undefined;
  }
  private trackVisible(id: string, epoch: number, visible: boolean): void {
    if (epoch !== this.epoch) { return; }
    if (visible) { this.visible.add(id); } else { this.visible.delete(id); }
  }
  private begin(id: string, epoch: number, event: GestureEvent): void {
    this.cancelFocus(); this.stopDrag();
    const held: TipGesture = { id, epoch, revision: this.revision };
    if (!this.current(held)) { return; }
    this.drag = held; this.dragging = id;
    this.updateDrag(id, epoch, event, false);
  }
  private targetAt(held: TipGesture, point: CardDragPoint, viewport: CardDragBounds): DragInsertion | undefined {
    if (!cardDropSide(point, viewport)) { return undefined; }
    for (const id of this.visible) {
      if (id === held.id || this.rowIndex(id) < 0) { continue; }
      const rect = this.bounds('tip-row:' + id);
      if (!rect) { continue; }
      const side = cardDropSide(point, rect);
      if (side) { return { target: id, side }; }
    }
    return undefined;
  }
  private showDrag(held: TipGesture, point: CardDragPoint, viewport: CardDragBounds): void {
    const editor = this.bounds('tip-editor');
    if (editor) {
      this.previewX = Math.max(0, Math.min(editor.right - editor.left - 240, point.x - editor.left - 120));
      // Leave room for a two-line preview even while scrolling at the top.
      const top = Math.max(viewport.top, editor.top) + 4;
      const bottom = Math.min(viewport.bottom, editor.bottom) - 76;
      const preferred = point.y - 84 < top ? point.y + 16 : point.y - 84;
      this.previewY = Math.max(top, Math.min(bottom, preferred)) - editor.top;
    }
    const target = this.targetAt(held, point, viewport);
    if (target?.target !== this.insertion?.target || target?.side !== this.insertion?.side) { this.insertion = target; }
  }
  private scrollDrag(held: TipGesture): void {
    if (held !== this.drag) { return; }
    const viewport = this.bounds('settings-scroll'), point = held.point;
    if (!this.current(held) || !point || !viewport) { this.stopDrag(); return; }
    const delta = cardDragScrollDelta(point, viewport);
    try {
      if (!delta || (delta > 0 && this.scroller.isAtEnd()) || (delta < 0 && this.scroller.currentOffset().yOffset <= 0)) {
        clearInterval(this.dragTimer); this.dragTimer = -1;
      } else { this.scroller.scrollBy(0, delta); }
      this.showDrag(held, point, viewport);
    } catch (_) { this.stopDrag(); }
  }
  private updateDrag(id: string, epoch: number, event: GestureEvent, end: boolean): void {
    const held = this.drag;
    if (!held || held.id !== id || held.epoch !== epoch) { return; }
    const viewport = this.bounds('settings-scroll'), finger = event.fingerList[0];
    if (!this.current(held) || !viewport || event.fingerList.length !== 1 ||
      !Number.isFinite(finger.globalX) || !Number.isFinite(finger.globalY)) { this.stopDrag(); return; }
    const point: CardDragPoint = { x: finger.globalX, y: finger.globalY };
    held.point = point;
    this.showDrag(held, point, viewport);
    if (end) {
      const target = this.insertion;
      this.stopDrag();
      if (target) { this.reorder(id, target.target, target.side === 'after', epoch, held.revision); }
    } else if (this.dragTimer === -1 && cardDragScrollDelta(point, viewport) !== 0) {
      this.dragTimer = setInterval((): void => this.scrollDrag(held), 16);
    }
  }

  @Builder
  private icon(code: number, size: number, color: string) {
    Text(String.fromCodePoint(code)).fontFamily('MorrowIcons').fontSize(size).fontColor(color)
      .width(size).height(size).textAlign(TextAlign.Center).accessibilityLevel('no')
  }
  @Builder
  private action(id: string, code: number, label: string, enabled: boolean, run: () => void) {
    Button({ type: ButtonType.Normal }) { this.icon(code, 17, this.muted) }
      .width(40).height(40).padding(0).borderRadius(12).backgroundColor(Color.Transparent)
      .id(id).accessibilityText(this.t(label)).bindTips(this.t(label)).enabled(this.active && enabled)
      .onClick((): void => { this.cancelFocus(); this.stopDrag(); run(); })
  }
  @Builder
  private handle(id: string, epoch: number) {
    Row() { this.icon(0xf6e3, 18, this.muted) }.width(36).height(40).justifyContent(FlexAlign.Center)
      .id('tip-drag:' + id).enabled(this.active).accessibilityText(this.t('拖拽排序')).bindTips(this.t('拖拽排序'))
      .gesture(GestureGroup(GestureMode.Sequence,
        LongPressGesture({ fingers: 1, repeat: false, duration: 380 })
          .onAction((event: GestureEvent): void => this.begin(id, epoch, event)),
        PanGesture({ fingers: 1, direction: PanDirection.All })
          .onActionUpdate((event: GestureEvent): void => this.updateDrag(id, epoch, event, false))
          .onActionEnd((event: GestureEvent): void => this.updateDrag(id, epoch, event, true))
      ).onCancel((): void => { if (this.drag?.id === id && this.epoch === epoch) { this.stopDrag(); } }))
  }
  @Builder
  private tipRow(id: string, epoch: number) {
    Stack() {
      Column() {
        Row() {
          Text(this.rowLabel(id)).fontFamily(this.family).fontSize(11).fontWeight(600).fontColor(this.accent)
            .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).id('tip-label:' + id)
          if (id !== 'caption') {
            this.handle(id, epoch)
            this.action('tip-up:' + id, 0xf57e, '上移', this.rowIndex(id) > 0, (): void => this.move(id, -1, epoch))
            this.action('tip-down:' + id, 0xf575, '下移', this.rowIndex(id) < this.rows.length - 1,
              (): void => this.move(id, 1, epoch))
            this.action('tip-remove:' + id, 0xf647, '删除此条', true, (): void => this.remove(id, epoch))
          }
        }.width('100%')
        TextArea({ text: this.rowText(id), placeholder: this.t('写下一句话…') })
          .id('tip-text:' + id).accessibilityText(this.rowLabel(id)).fontFamily(this.family).fontSize(14).fontColor(this.ink)
          .width('100%').minLines(1).maxLines(3, { overflowMode: MaxLinesMode.SCROLL }).barState(BarState.Off)
          .maxLength(maxTipTextLength).lineHeight(23.1).placeholderColor(this.muted)
          .padding({ top: 8, bottom: 8 }).backgroundColor(Color.Transparent)
          .borderRadius(0).borderWidth({ bottom: this.focused === id ? 1 : 0 }).borderColor(this.accent)
          .enableKeyboardOnFocus(!this.hardware).customKeyboard(this.hardware ? HardwareKeyboard : undefined)
          .enabled(this.active).onChange((value: string): void => this.edit(id, value, epoch))
          .onFocus((): void => this.rowFocus(id, epoch, true)).onBlur((): void => this.rowFocus(id, epoch, false))
      }.width('100%').padding({ left: 16, top: 6, right: 12, bottom: 14 })
        .backgroundColor(alpha(this.surface, this.dark ? .3 : .58))
        .border({ width: 1, color: this.line, radius: this.radius }).opacity(this.dragging === id ? .45 : 1)
      if (this.insertion?.target === id) {
        ReorderLine('tip-insert:' + this.insertion!.side + ':' + id, this.insertion!.side, this.accent)
      }
    }.width('100%').id('tip-row:' + id)
      .onVisibleAreaChange([0], (visible: boolean): void => this.trackVisible(id, epoch, visible))
      .onDisAppear((): void => this.trackVisible(id, epoch, false))
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          Row() { this.icon(this.daily ? 0xf637 : 0xf796, 23, this.accent) }
            .padding(10).backgroundColor(alpha(this.accent, .12)).borderRadius(this.radius * 14 / 18)
          Text(this.t(this.daily ? '小事清单' : '提示文案')).fontFamily(this.family)
            .fontSize(18).fontWeight(600).fontColor(this.ink).layoutWeight(1)
          Text(this.rows.length.toString() + ' / ' + maxTipItems.toString()).fontFamily(this.family)
            .fontSize(12).fontColor(this.muted).id('tip-count')
        }.width('100%')
        Text(this.t(this.daily ? '把此刻想做的小事留在这里。修改或排序不会打乱已完成状态。' : '一句一张卡片，按顺序轮换。写下你想看见的话。'))
          .fontFamily(this.family).fontSize(12).lineHeight(19.2).fontColor(this.muted).width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 8 }) {
              this.icon(0xf537, 18, this.accent)
              Text(this.t('添加一条')).fontFamily(this.family).fontSize(13).fontColor(this.accent)
            }
          }.id('tip-add').height(40).padding({ left: 16, right: 16 }).backgroundColor(alpha(this.accent, .12))
            .accessibilityText(this.t('添加一条')).enabled(this.active && this.rows.length < maxTipItems)
            .onClick((): void => this.add())
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 8 }) {
              this.icon(0xf010b, 18, this.accent)
              Text(this.t('恢复默认')).fontFamily(this.family).fontSize(13).fontColor(this.accent)
            }
          }.id('tip-reset').height(40).padding({ left: 12, right: 12 }).backgroundColor(Color.Transparent)
            .accessibilityText(this.t('恢复默认')).enabled(this.active)
            .onClick((): void => { this.cancelFocus(); this.stopDrag(); this.reset(this.epoch); })
        }.width('100%')
        if (!this.rows.length) {
          Text(this.t('还没有文案。添加一条，或直接保存以恢复默认。'))
            .fontFamily(this.family).fontSize(12).fontColor(this.muted).padding(20)
        }
        ForEach(this.rows.map((row: TipItem): string => row.id), (id: string) => {
          this.tipRow(id, this.epoch)
        }, (id: string): string => this.epoch.toString() + ':' + id)
        if (this.daily) { this.tipRow('caption', this.epoch) }
        Text(this.t('空白条目会忽略 · 保存后生效')).fontFamily(this.family).fontSize(11).fontColor(this.muted).width('100%')
      }.width('100%').padding(24).alignItems(HorizontalAlign.Start)
      if (this.dragging) {
        Row() { ReorderPreview(this.rowText(this.dragging) || this.rowLabel(this.dragging),
          this.family, this.ink, this.accent, this.surface, this.radius) }
          .position({ x: this.previewX, y: this.previewY }).id('tip-drag-preview').hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').id('tip-editor')
      .onTouch((event: TouchEvent): void => { if (event.type === TouchType.Down) { this.cancelFocus(); } })
      .onKeyEvent((event: KeyEvent): boolean => {
        if (event.type === KeyType.Down && event.keyCode === KeyCode.KEYCODE_TAB) { this.cancelFocus(); }
        return false;
      })
  }
}
