import { UIContext } from '@kit.ArkUI';
import { CardDragBounds, CardDropSide } from '../model/CardOrder';

export function componentDragBounds(context: UIContext, id: string): CardDragBounds | undefined {
  try {
    const rect = context.getComponentUtils().getRectangleById(id);
    const left = context.px2vp(rect.windowOffset.x), top = context.px2vp(rect.windowOffset.y);
    const right = left + context.px2vp(rect.size.width), bottom = top + context.px2vp(rect.size.height);
    if (Number.isFinite(left) && Number.isFinite(top) && Number.isFinite(right) && Number.isFinite(bottom) &&
      right > left && bottom > top) {
      return { left, top, right, bottom };
    }
  } catch (_) { /* A row can leave the component tree between frames. */ }
  return undefined;
}

@Builder
export function ReorderPreview(label: string, family: string, ink: string, accent: string, surface: string, radius: number) {
  Row({ space: 8 }) {
    Text(String.fromCodePoint(0xf6e3)).fontFamily('MorrowIcons').fontSize(18).fontColor(accent)
      .width(18).height(18).textAlign(TextAlign.Center).accessibilityLevel('no')
    Text(label).fontFamily(family).fontSize(14).fontColor(ink)
      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
  }.width(240).padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor(surface).border({ width: 1, color: accent, radius })
}

@Builder
export function ReorderLine(id: string, side: CardDropSide, accent: string) {
  Divider().color(accent).strokeWidth(3).id(id)
    .position({ left: 0, right: 0, top: side === 'before' ? 0 : undefined, bottom: side === 'after' ? 0 : undefined })
    .hitTestBehavior(HitTestMode.None)
}
