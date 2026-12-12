import { AnimatorResult, curves } from '@kit.ArkUI';
import { GlassShadowPaint } from './GlassMaterialMotion';
import { GlassShadows } from './GlassShadows';

const easing = curves.cubicBezierCurve(.215, .61, .355, 1);

interface SurfacePointer {
  mouse: boolean;
  id: number;
  x: number;
  y: number;
}

@Component
export struct SurfaceInteraction {
  @Prop @Watch('reset') active: boolean = true;
  @Prop @Watch('reset') identity: string = '';
  @Prop radius: number = 20;
  @Prop surfaceId: string = '';
  @BuilderParam content: () => void;
  @State private panelWidth: number = 0;
  @State private panelHeight: number = 0;
  @State private pressScale: number = 1;
  @State private lift: number = 0;
  private pointer?: SurfacePointer;
  private hovered: boolean = false;
  private animator?: AnimatorResult;

  aboutToDisappear(): void { this.reset(); }

  private cancel(): void {
    const animator = this.animator;
    this.animator = undefined;
    if (animator) { try { animator.cancel(); } catch (_) {} }
  }

  private reset(): void {
    this.cancel();
    this.pointer = undefined;
    this.hovered = false;
    this.pressScale = 1;
    this.lift = 0;
  }

  private animate(): void {
    this.cancel();
    const startScale = this.pressScale, startLift = this.lift;
    const scale = this.pointer ? .988 : 1, lift = this.hovered && !this.pointer ? 1 : 0;
    if (startScale === scale && startLift === lift) { return; }
    try {
      const animator = this.getUIContext().createAnimator({
        duration: 150, easing: 'linear', delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: 0, end: 1
      });
      this.animator = animator;
      animator.onFrame = (progress: number): void => {
        if (this.animator !== animator) { return; }
        const t = easing.interpolate(progress);
        this.pressScale = startScale + (scale - startScale) * t;
        this.lift = startLift + (lift - startLift) * t;
      };
      animator.onFinish = (): void => {
        if (this.animator !== animator) { return; }
        this.animator = undefined;
        this.pressScale = scale;
        this.lift = lift;
      };
      animator.play();
    } catch (_) {
      this.cancel();
      this.pressScale = scale;
      this.lift = lift;
    }
  }

  private hover(inside: boolean): void {
    if (!this.active) { return; }
    const changed = this.hovered !== inside;
    this.hovered = inside;
    if (!inside && this.pointer?.mouse) { this.release(); }
    else if (changed && !this.pointer) { this.animate(); }
  }

  private release(): void {
    this.pointer = undefined;
    this.animate();
  }

  private move(pointer: SurfacePointer, x: number, y: number): void {
    // Use window coordinates in vp. The moving surface is not the pointer's reference frame.
    if (Math.hypot(x - pointer.x, y - pointer.y) > 18) { this.release(); }
  }

  private mouse(event: MouseEvent): void {
    if (!this.active) { return; }
    const pointer = this.pointer;
    if (!pointer && event.action === MouseAction.Press && event.button === MouseButton.Left) {
      this.pointer = { mouse: true, id: 0, x: event.windowX, y: event.windowY };
      this.animate();
    } else if (pointer?.mouse) {
      if (event.action === MouseAction.Release && event.button === MouseButton.Left) { this.release(); }
      else if (event.action === MouseAction.Move) { this.move(pointer, event.windowX, event.windowY); }
    }
  }

  private touch(event: TouchEvent): void {
    if (!this.active || event.source === SourceType.Mouse) { return; }
    const pointer = this.pointer;
    if (!pointer && event.type === TouchType.Down && event.changedTouches.length > 0) {
      const down = event.changedTouches[0];
      this.pointer = { mouse: false, id: down.id, x: down.windowX, y: down.windowY };
      this.animate();
    } else if (pointer && !pointer.mouse) {
      const point = event.changedTouches.find((p: TouchObject): boolean => p.id === pointer.id);
      if (event.type === TouchType.Cancel && (point || event.changedTouches.length === 0)) { this.release(); }
      else if (point && event.type === TouchType.Up) { this.release(); }
      else if (point && event.type === TouchType.Move) { this.move(pointer, point.windowX, point.windowY); }
    }
  }

  private shadows(): GlassShadowPaint[] {
    const opacity = Math.round(255 * .08 * this.lift).toString(16).padStart(2, '0');
    return [{ radius: 8 * this.lift, offsetX: 0, offsetY: 3 * this.lift,
      color: '#' + opacity + '000000', blurStyle: 'normal' }];
  }

  @Builder
  private PaintShadow() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.lift > 0) {
        GlassShadows({ panelWidth: this.panelWidth, panelHeight: this.panelHeight,
          corner: this.radius, shadows: this.shadows() })
      }
    }.width(this.panelWidth).height(this.panelHeight).clip(false)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }

  build() {
    // Keep the hit target stationary and let child buttons, scroll and drag recognizers own gestures.
    Stack() {
      Stack() {
        this.content()
      }.width('100%').id(this.surfaceId).clip(false).overlay(this.PaintShadow())
        .scale({ x: this.pressScale, y: this.pressScale, centerX: '50%', centerY: '50%' })
        .translate({ y: -2 * this.lift })
    }.width('100%').clip(false)
      .onAreaChange((_: Area, area: Area): void => {
        const width = Number(area.width), height = Number(area.height);
        if (this.panelWidth !== width) { this.panelWidth = width; }
        if (this.panelHeight !== height) { this.panelHeight = height; }
      })
      .onHover((inside: boolean): void => this.hover(inside))
      .onMouse((event: MouseEvent): void => this.mouse(event))
      .onTouch((event: TouchEvent): void => this.touch(event))
  }
}
