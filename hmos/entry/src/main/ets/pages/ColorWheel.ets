import { CompassColor, colorWheelRadius, hexFromHsv, hsvFromHex, hsvFromWheel } from '../model/ColorCompass';

@Component
export struct ColorWheel {
  @Prop @Watch('paint') color: CompassColor = hsvFromHex('#7662BA');
  @Prop @Watch('paint') diameter: number = 232;
  @Prop acceptInput: boolean = true;
  @Prop label: string = '';
  onPick: (color: CompassColor) => void = () => {};
  private readonly context = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private ready: boolean = false;

  private paint(): void {
    if (!this.ready) { return; }
    const c = this.context;
    const center = this.diameter / 2;
    const radius = colorWheelRadius(this.diameter);
    c.clearRect(0, 0, this.diameter, this.diameter);
    const hue = c.createConicGradient(0, center, center);
    const stops = ['#FF0000', '#FFFF00', '#00FF00', '#00FFFF', '#0000FF', '#FF00FF', '#FF0000'];
    stops.forEach((color: string, index: number): void => hue.addColorStop(index / 6, color));
    const saturation = c.createRadialGradient(center, center, 0, center, center, radius);
    saturation.addColorStop(0, '#FFFFFF');
    saturation.addColorStop(1, 'rgba(255,255,255,0)');
    c.beginPath();
    c.arc(center, center, radius, 0, 2 * Math.PI);
    c.fillStyle = hue;
    c.fill();
    c.fillStyle = saturation;
    c.fill();
    c.fillStyle = `rgba(0,0,0,${1 - this.color.value})`;
    c.fill();

    const angle = this.color.hue * Math.PI / 180;
    const distance = radius * this.color.saturation;
    const x = center + Math.cos(angle) * distance;
    const y = center + Math.sin(angle) * distance;
    c.beginPath();
    c.arc(x, y, 9, 0, 2 * Math.PI);
    c.fillStyle = 'rgba(0,0,0,0.22)';
    c.fill();
    c.beginPath();
    c.arc(x, y, 8, 0, 2 * Math.PI);
    c.fillStyle = hexFromHsv(this.color);
    c.fill();
    c.strokeStyle = '#FFFFFF';
    c.lineWidth = 3;
    c.stroke();
  }

  private pick(event: GestureEvent): void {
    const point = event.fingerList[0];
    if (!this.acceptInput || !point || !Number.isFinite(point.localX) || !Number.isFinite(point.localY)) { return; }
    this.onPick(hsvFromWheel(this.color, point.localX, point.localY, this.diameter));
  }

  build() {
    Canvas(this.context).width(this.diameter).height(this.diameter).id('color-compass-wheel')
      .onReady(() => { this.ready = true; this.paint(); })
      .onDisAppear(() => { this.ready = false; })
      .priorityGesture(GestureGroup(GestureMode.Exclusive,
        PanGesture({ fingers: 1, distance: 1 })
          .onActionStart((event: GestureEvent) => this.pick(event))
          .onActionUpdate((event: GestureEvent) => this.pick(event)),
        TapGesture().onAction((event: GestureEvent) => this.pick(event))))
      .accessibilityText(this.label)
  }
}
