import { alpha } from '../model/Appearance';
import { VerifiedPreview } from '../model/AttachmentFiles';
import { writeLocalPlainText } from '../model/PlainClipboard';
import { uiText } from '../model/UiStrings';
import { XlsxCell, XlsxSheetView, readAttachmentXlsx, xlsxAddress, xlsxColumn, xlsxPosition, xlsxRangeText,
  xlsxPageRows, xlsxPageColumns } from '../model/XlsxAttachment';

const sheetHeight: number = 36;
const addressHeight: number = 36;
const selectedHeight: number = 32;
const headerHeight: number = 26;
const rowHeight: number = 31;
const rowHeaderWidth: number = 52;

@Component
export struct AttachmentXlsxPreview {
  @Prop @Watch('documentChanged') preview: VerifiedPreview | undefined = undefined;
  @Prop loading: boolean = false;
  @Prop failure: string = '';
  @Prop foreground: boolean = true;
  @Prop contentWidth: number = 620;
  @Prop contentHeight: number = 320;
  @Prop ink: string = '#302D43';
  @Prop muted: string = '#81798F';
  @Prop accent: string = '#7662BA';
  @Prop line: string = '#227662BA';
  @Prop family: string = 'HarmonyOS Sans';
  @Prop locale: string = 'zh';
  @State private view: XlsxSheetView | undefined = undefined;
  @State private address: string = '';
  @State private selectedCell: XlsxCell | undefined = undefined;
  @State private reading: boolean = false;
  @State private problem: string = '';
  @State private copyStatus: string = '';
  private horizontal: Scroller = new Scroller();
  private vertical: Scroller = new Scroller();
  private alive: boolean = false;
  private generation: number = 0;

  aboutToAppear(): void { this.alive = true; this.documentChanged(); }
  aboutToDisappear(): void { this.alive = false; this.generation++; }
  private t(key: string): string { return uiText(key, this.locale); }

  private documentChanged(): void {
    this.generation++;
    this.view = undefined;
    this.address = ''; this.selectedCell = undefined; this.reading = false; this.problem = ''; this.copyStatus = '';
    if (this.alive && this.preview) { this.show(null, 1, 1); }
  }

  private async show(sheet: number | null, row: number, column: number, selectFirst: boolean = false): Promise<void> {
    const file = this.preview;
    if (!file || !this.alive || this.reading) { return; }
    const generation = this.generation;
    this.reading = true; this.problem = ''; this.copyStatus = '';
    try {
      const view = await readAttachmentXlsx(file, sheet, row, column);
      if (!this.alive || generation !== this.generation) { return; }
      const previous = this.view;
      this.view = view;
      this.selectedCell = undefined;
      this.address = xlsxAddress(row, column);
      if (selectFirst) {
        const first = view.cells.find((cell: XlsxCell): boolean => cell.row === row && cell.column === column);
        if (first) { this.setSelection(first); }
      }
      if (previous) {
        try {
          this.horizontal.scrollTo({ xOffset: 0, yOffset: 0 });
          this.vertical.scrollTo({ xOffset: 0, yOffset: 0 });
        } catch (_) {}
      }
    } catch (_) {
      if (this.alive && generation === this.generation) { this.problem = '暂时无法读取工作簿。'; }
    } finally {
      if (this.alive && generation === this.generation) { this.reading = false; }
    }
  }

  private canAct(): boolean { return this.alive && this.foreground && !this.reading && !!this.view; }

  private jump(): void {
    const view = this.view;
    if (!view || !this.canAct()) { return; }
    const target = xlsxPosition(this.address);
    if (!target || target.row > view.last_row || target.column > view.last_column) {
      this.problem = '单元格地址超出工作表范围。';
      return;
    }
    this.show(view.sheet, target.row, target.column, true);
  }

  private move(rows: number, columns: number): void {
    const view = this.view;
    if (view && this.canMove(rows, columns)) {
      this.show(view.sheet, Math.max(1, view.row + rows), Math.max(1, view.column + columns));
    }
  }

  private canMove(rows: number, columns: number): boolean {
    const view = this.view;
    return !!view && this.canAct() && (rows >= 0 || view.row > 1) && (columns >= 0 || view.column > 1) &&
      view.row + rows <= view.last_row && view.column + columns <= view.last_column;
  }

  private setSelection(cell: XlsxCell): void {
    this.selectedCell = cell;
    this.address = xlsxAddress(cell.source_row, cell.source_column);
    this.copyStatus = ''; this.problem = '';
  }

  private copy(text: string): void {
    if (text && this.canAct()) { this.copyStatus = writeLocalPlainText(text) ? '已复制' : '复制失败'; }
  }

  private labels(start: number, length: number): number[] {
    const labels: number[] = [];
    for (let offset = 0; offset < length; offset++) { labels.push(start + offset); }
    return labels;
  }

  private cellWidth(): number {
    return Math.max(108, Math.min(192, Math.floor((this.contentWidth - rowHeaderWidth) / (this.view?.columns ?? 1))));
  }

  private tableWidth(): number { return rowHeaderWidth + (this.view?.columns ?? 1) * this.cellWidth(); }

  private gridHeight(): number { return Math.max(headerHeight + rowHeight, this.contentHeight - sheetHeight - addressHeight - selectedHeight); }

  private rangeLabel(view: XlsxSheetView): string {
    return xlsxAddress(view.row, view.column) + '–' + xlsxAddress(view.row + view.rows - 1, view.column + view.columns - 1);
  }

  private cellText(cell: XlsxCell): string {
    return cell.value ?? (cell.formula !== null ? (cell.formula ? '=' + cell.formula : this.t('无缓存结果')) : '');
  }

  @Builder
  private Label(text: string, column: boolean, header: boolean) {
    Text(text).width(column ? this.cellWidth() : rowHeaderWidth).height(header ? headerHeight : rowHeight)
      .padding({ left: 2, right: 2 }).fontFamily(this.family).fontSize(11)
      .fontColor(this.muted).textAlign(TextAlign.Center).backgroundColor(alpha(this.accent, 0.07))
      .border({ width: { bottom: 1, right: 1 }, color: this.line }).maxLines(1)
  }

  @Builder
  private GridCell(cell: XlsxCell) {
    Button({ type: ButtonType.Normal }) {
      Text(this.cellText(cell)).fontFamily(this.family).fontSize(12).fontColor(this.ink).textAlign(TextAlign.Start)
        .width('100%').padding({ left: 7, right: 5 }).maxLines(cell.rows).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width(cell.columns * this.cellWidth()).height(cell.rows * rowHeight).padding(0).borderRadius(0)
      .position({ x: rowHeaderWidth + (cell.column - this.view!.column) * this.cellWidth(), y: (cell.row - this.view!.row) * rowHeight })
      .border({ width: { bottom: 1, right: 1 }, color: this.line })
      .backgroundColor(this.selectedCell?.source_row === cell.source_row && this.selectedCell?.source_column === cell.source_column ?
        alpha(this.accent, 0.19) : Color.Transparent)
      .accessibilityText(xlsxAddress(cell.source_row, cell.source_column) + ' ' + this.cellText(cell))
      .id('attachment-xlsx-cell:' + xlsxAddress(cell.row, cell.column))
      .enabled(this.canAct()).onClick(() => { if (this.canAct()) { this.setSelection(cell); } })
  }

  @Builder
  private Grid() {
    Scroll(this.horizontal) {
      Column() {
        Row() {
          this.Label('', false, true)
          ForEach(this.labels(this.view!.column, this.view!.columns), (column: number) => {
            this.Label(xlsxColumn(column), true, true)
          }, (column: number): string => column.toString())
        }.width(this.tableWidth()).height(headerHeight)
        Scroll(this.vertical) {
          Stack({ alignContent: Alignment.TopStart }) {
            ForEach(this.labels(this.view!.row, this.view!.rows), (row: number) => {
              Column() { this.Label(row.toString(), false, false) }
                .width(rowHeaderWidth).height(rowHeight).position({ x: 0, y: (row - this.view!.row) * rowHeight })
            }, (row: number): string => row.toString())
            ForEach(this.view!.cells, (cell: XlsxCell) => { this.GridCell(cell) },
              (cell: XlsxCell): string => this.view!.sheet + ':' + this.view!.row + ':' + this.view!.column + ':' + cell.row + ':' + cell.column)
          }.width(this.tableWidth()).height(this.view!.rows * rowHeight)
        }.scrollBar(BarState.Auto).scrollBarColor(this.line).width(this.tableWidth())
          .height(this.gridHeight() - headerHeight).align(Alignment.TopStart).id('attachment-xlsx-vertical')
      }.width(this.tableWidth()).height(this.gridHeight()).alignItems(HorizontalAlign.Start)
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Auto).scrollBarColor(this.line)
      .width(this.contentWidth).height(this.gridHeight()).align(Alignment.TopStart).clip(true).id('attachment-xlsx-grid')
  }

  @Builder
  private Header() {
    Select(this.view!.sheets.map((name: string): SelectOption => ({ value: name })))
      .selected(this.view!.sheet).value(this.view!.sheets[this.view!.sheet]).font({ size: 13, family: this.family })
      .fontColor(this.ink).backgroundColor(alpha(this.accent, 0.07)).width('100%').height(sheetHeight)
      .accessibilityText(this.t('工作表') + ' · ' + this.view!.sheets[this.view!.sheet]).id('attachment-xlsx-sheet')
      .enabled(this.canAct()).onSelect((index: number) => { if (this.canAct() && index !== this.view?.sheet) { this.show(index, 1, 1); } })
    Row({ space: 8 }) {
      TextInput({ text: this.address, placeholder: 'A1' }).fontFamily(this.family).fontSize(12).fontColor(this.ink)
        .backgroundColor(alpha(this.accent, 0.07)).height(31).width(110).maxLength(12)
        .accessibilityText(this.t('单元格地址')).id('attachment-xlsx-address')
        .enabled(this.canAct()).onChange((value: string) => { this.address = value; this.problem = ''; this.copyStatus = ''; })
        .onSubmit(() => this.jump())
      Button(this.t('跳转'), { type: ButtonType.Normal }).height(32).fontFamily(this.family).fontSize(12)
        .fontColor(this.accent).backgroundColor(Color.Transparent).id('attachment-xlsx-go')
        .enabled(this.canAct()).onClick(() => this.jump())
      Text(this.rangeLabel(this.view!)).fontFamily(this.family).fontSize(11).fontColor(this.muted).layoutWeight(1)
        .textAlign(TextAlign.End).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).id('attachment-xlsx-range')
    }.width('100%').height(addressHeight)
  }

  @Builder
  private Selection() {
    Row({ space: 6 }) {
      if (this.reading) {
        LoadingProgress().width(22).height(22).color(this.accent)
      } else if (this.problem) {
        Text(this.t(this.problem)).fontFamily(this.family).fontSize(11).fontColor(this.muted).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).id('attachment-xlsx-error')
      } else if (this.selectedCell) {
        Text(xlsxAddress(this.selectedCell.source_row, this.selectedCell.source_column)).fontFamily(this.family).fontSize(11).fontColor(this.accent)
          .id('attachment-xlsx-selected-address')
        Text(this.selectedCell.formula ? '=' + this.selectedCell.formula : this.cellText(this.selectedCell)).fontFamily(this.family).fontSize(11)
          .fontColor(this.ink).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .id('attachment-xlsx-selected-value')
        if (this.selectedCell.formula !== null && this.selectedCell.value === null) {
          Text(this.t('无缓存结果')).fontFamily(this.family).fontSize(11).fontColor(this.muted)
        }
      }
      if (this.copyStatus) {
        Text(this.t(this.copyStatus)).fontFamily(this.family).fontSize(11).fontColor(this.muted).id('attachment-xlsx-copy-status')
      }
    }.height(selectedHeight).width('100%').padding({ left: 4, right: 4 })
  }

  @Builder
  private PageArrow(label: string, hint: string, id: string, rows: number, columns: number) {
    Button(label, { type: ButtonType.Normal }).width(34).height(36).padding(0).fontSize(18)
      .fontColor(this.accent).backgroundColor(Color.Transparent).accessibilityText(this.t(hint)).id(id)
      .enabled(this.canMove(rows, columns)).onClick(() => this.move(rows, columns))
  }

  @Builder
  private Controls() {
    Row() {
      if (this.view!.last_row > xlsxPageRows || this.view!.row > 1) {
        this.PageArrow('↑', '上一组行', 'attachment-xlsx-prev-row', -xlsxPageRows, 0)
        this.PageArrow('↓', '下一组行', 'attachment-xlsx-next-row', xlsxPageRows, 0)
      }
      if (this.view!.last_column > xlsxPageColumns || this.view!.column > 1) {
        this.PageArrow('‹', '上一组列', 'attachment-xlsx-prev-column', 0, -xlsxPageColumns)
        this.PageArrow('›', '下一组列', 'attachment-xlsx-next-column', 0, xlsxPageColumns)
      }
      Blank()
      Button(this.t('复制单元格'), { type: ButtonType.Normal }).height(36).fontFamily(this.family).fontSize(11)
        .fontColor(this.accent).backgroundColor(Color.Transparent).id('attachment-xlsx-copy-cell')
        .enabled(this.canAct() && !!this.selectedCell?.value).onClick(() => this.copy(this.selectedCell?.value ?? ''))
      Button(this.t('复制区域'), { type: ButtonType.Normal }).height(36).fontFamily(this.family).fontSize(11)
        .fontColor(this.accent).backgroundColor(Color.Transparent).id('attachment-xlsx-copy-range')
        .enabled(this.canAct() && this.view!.cells.some((cell: XlsxCell): boolean => !!cell.value))
        .onClick(() => { if (this.view && this.canAct()) { this.copy(xlsxRangeText(this.view)); } })
    }.width('100%').height(40)
  }

  build() {
    Column() {
      if (this.view) {
        this.Header()
        this.Grid()
        this.Selection()
        this.Controls()
      } else {
        Stack() {
          if (this.failure || this.problem) {
            Column({ space: 8 }) {
              Text(this.failure || this.t(this.problem)).fontFamily(this.family).fontSize(13).fontColor(this.muted)
                .textAlign(TextAlign.Center).id('attachment-xlsx-open-error')
              if (this.problem) {
                Button(this.t('重试'), { type: ButtonType.Normal }).fontColor(this.accent).fontSize(12)
                  .backgroundColor(Color.Transparent).enabled(this.foreground)
                  .id('attachment-xlsx-retry').onClick(() => this.show(null, 1, 1))
              }
            }.padding(20)
          } else if (this.loading || this.reading || !this.preview) {
            LoadingProgress().width(32).height(32).color(this.accent).id('attachment-xlsx-loading')
          }
        }.width(this.contentWidth).height(this.contentHeight + 40)
      }
    }.width(this.contentWidth).id('attachment-xlsx-preview')
  }
}
