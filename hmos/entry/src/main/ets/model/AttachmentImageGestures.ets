export class ImageGestureScope {
  token: string = '';
  generation: number = 0;
}

export class ImageGestureTicket extends ImageGestureScope {
  id: number = 0;
  kind: string = '';
}

export class ImageTransformView {
  scale: number = 1;
  x: number = 0;
  y: number = 0;
}

class ImageGestureTrack {
  ticket: ImageGestureTicket = new ImageGestureTicket();
  offsetX: number = 0;
  offsetY: number = 0;
  scale: number = 1;
  eventScale: number = 1;
  sceneX: number = 0;
  sceneY: number = 0;
}

class ImagePanInertia {
  ticket: ImageGestureTicket = new ImageGestureTicket();
  fromX: number = 0;
  fromY: number = 0;
  toX: number = 0;
  toY: number = 0;
  durationMs: number = 0;
  elapsedMs: number = 0;
}

// InteractiveViewer's default pointer scaling and pan inertia.
const MOUSE_SCROLL_SCALE_FACTOR: number = 200;
const PAN_FRICTION: number = 0.0000135;
const MIN_FLING_SPEED: number = 50;
const MAX_FLING_SPEED: number = 8000;

// attachment_view.dart uses a constrained InteractiveViewer inside a tight
// SizedBox. Its zero-margin boundary is the Image layout box, including contain
// letterboxing. _matrixScale consequently raises the nominal .8 minimum to 1.
export class AttachmentImageGestures {
  private token: string = '';
  private generation: number = 0;
  private serial: number = 0;
  private width: number = 0;
  private height: number = 0;
  private ready: boolean = false;
  private current: ImageTransformView = new ImageTransformView();
  private panOne: ImageGestureTrack = new ImageGestureTrack();
  private panTwo: ImageGestureTrack = new ImageGestureTrack();
  private pinch: ImageGestureTrack = new ImageGestureTrack();
  private inertia: ImagePanInertia | undefined = undefined;

  bind(token: string, width: number, height: number): ImageGestureScope {
    this.token = token; this.width = width; this.height = height; this.ready = false;
    this.invalidate(); this.current = new ImageTransformView(); return this.scope();
  }

  resize(token: string, width: number, height: number): ImageGestureScope {
    if (token !== this.token) { return new ImageGestureScope(); }
    if (width !== this.width || height !== this.height) {
      this.width = width; this.height = height; this.invalidate(); this.current = new ImageTransformView();
    }
    return this.scope();
  }

  scope(): ImageGestureScope {
    const result = new ImageGestureScope(); result.token = this.token; result.generation = this.generation; return result;
  }

  view(): ImageTransformView {
    const result = new ImageTransformView(); result.scale = this.current.scale;
    result.x = this.current.x; result.y = this.current.y; return result;
  }

  setReady(token: string, ready: boolean): void {
    if (token !== this.token) { return; }
    if (!ready && this.ready) { this.invalidate(); }
    this.ready = ready;
  }

  invalidate(): void {
    this.generation++; this.clearMotion();
  }

  private clearMotion(): void {
    this.panOne = new ImageGestureTrack(); this.panTwo = new ImageGestureTrack();
    this.pinch = new ImageGestureTrack(); this.inertia = undefined;
  }

  dispose(): void { this.ready = false; this.token = ''; this.invalidate(); this.current = new ImageTransformView(); }

  private admits(scope: ImageGestureScope): boolean {
    return this.ready && !!this.token && scope.token === this.token && scope.generation === this.generation &&
      Number.isFinite(this.width) && this.width > 0 && Number.isFinite(this.height) && this.height > 0;
  }

  private owns(ticket: ImageGestureTicket, track: ImageGestureTrack): boolean {
    return ticket.id > 0 && ticket.id === track.ticket.id && ticket.kind === track.ticket.kind && this.admits(ticket);
  }

  private ticket(scope: ImageGestureScope, kind: string): ImageGestureTicket {
    const result = new ImageGestureTicket(); result.token = scope.token; result.generation = scope.generation;
    result.id = ++this.serial; result.kind = kind; return result;
  }

  private bounded(value: number, extent: number): number {
    const limit = extent * (this.current.scale - 1) / 2; return Math.max(-limit, Math.min(limit, value));
  }

  private move(x: number, y: number): void {
    this.current.x = this.bounded(x, this.width); this.current.y = this.bounded(y, this.height);
  }

  private scale(value: number): void { this.current.scale = Math.max(1, Math.min(2.5, value)); }

  beginPan(scope: ImageGestureScope, fingers: number, x: number, y: number): ImageGestureTicket {
    if (!this.admits(scope) || !Number.isFinite(x) || !Number.isFinite(y) ||
      (fingers !== 1 && fingers !== 2) || this.pinch.ticket.id > 0 || (fingers === 1 && this.panTwo.ticket.id > 0)) {
      return new ImageGestureTicket();
    }
    this.inertia = undefined;
    const track = new ImageGestureTrack(); track.ticket = this.ticket(scope, fingers === 1 ? 'pan-one' : 'pan-two');
    track.offsetX = x; track.offsetY = y;
    if (fingers === 1) { this.panOne = track; }
    else { this.panOne = new ImageGestureTrack(); this.panTwo = track; }
    return track.ticket;
  }

  movePan(ticket: ImageGestureTicket, x: number, y: number): boolean {
    const track = ticket.kind === 'pan-one' ? this.panOne : this.panTwo;
    if (!this.owns(ticket, track) || this.pinch.ticket.id > 0 || !Number.isFinite(x) || !Number.isFinite(y)) { return false; }
    this.move(this.current.x + x - track.offsetX, this.current.y + y - track.offsetY);
    // Rebase even when a boundary clips the movement. Reversing direction then
    // moves immediately, as InteractiveViewer updates its reference scene point.
    track.offsetX = x; track.offsetY = y; return true;
  }

  endPan(ticket: ImageGestureTicket, x: number, y: number): boolean {
    const changed = this.movePan(ticket, x, y); this.cancel(ticket); return changed;
  }

  startPanInertia(scope: ImageGestureScope, velocityX: number, velocityY: number): ImageGestureTicket | undefined {
    if (!this.admits(scope) || this.current.scale === 1 || this.panOne.ticket.id || this.panTwo.ticket.id ||
      this.pinch.ticket.id || !Number.isFinite(velocityX) || !Number.isFinite(velocityY)) { return undefined; }
    const speed = Math.hypot(velocityX, velocityY);
    if (!Number.isFinite(speed) || speed < MIN_FLING_SPEED) { return undefined; }
    const motion = new ImagePanInertia();
    const flingSpeed = Math.min(speed, MAX_FLING_SPEED);
    const distanceFactor = (flingSpeed / speed) / -Math.log(PAN_FRICTION);
    motion.fromX = this.current.x; motion.fromY = this.current.y;
    motion.toX = motion.fromX + velocityX * distanceFactor; motion.toY = motion.fromY + velocityY * distanceFactor;
    if (this.bounded(motion.toX, this.width) === motion.fromX && this.bounded(motion.toY, this.height) === motion.fromY) {
      return undefined;
    }
    motion.durationMs = Math.round(1000 * Math.log(10 / flingSpeed) / Math.log(PAN_FRICTION / 100));
    motion.ticket = this.ticket(scope, 'pan-inertia');
    this.inertia = motion;
    return motion.ticket;
  }

  // Return true only while this release owns more frames. Keep the full
  // friction target for interpolation and clip each sample to the viewport.
  advancePanInertia(ticket: ImageGestureTicket, elapsedMs: number): boolean {
    const motion = this.inertia;
    if (!motion || ticket.id !== motion.ticket.id || ticket.kind !== motion.ticket.kind || !this.admits(ticket)) { return false; }
    if (!Number.isFinite(elapsedMs) || elapsedMs < motion.elapsedMs) { this.inertia = undefined; return false; }
    motion.elapsedMs = elapsedMs;
    const remaining = 1 - Math.min(1, elapsedMs / motion.durationMs);
    const progress = 1 - remaining * remaining;
    this.move(motion.fromX + (motion.toX - motion.fromX) * progress, motion.fromY + (motion.toY - motion.fromY) * progress);
    if (progress === 1 || (this.current.x === this.bounded(motion.toX, this.width) &&
      this.current.y === this.bounded(motion.toY, this.height))) { this.inertia = undefined; }
    return this.inertia !== undefined;
  }

  beginPinch(scope: ImageGestureScope, scale: number, x: number, y: number): ImageGestureTicket {
    if (!this.admits(scope) || !Number.isFinite(scale) || scale <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) {
      return new ImageGestureTicket();
    }
    const track = new ImageGestureTrack(); track.ticket = this.ticket(scope, 'pinch');
    track.scale = this.current.scale; track.eventScale = scale;
    track.sceneX = (x - this.width / 2 - this.current.x) / this.current.scale;
    track.sceneY = (y - this.height / 2 - this.current.y) / this.current.scale;
    this.clearMotion(); this.pinch = track; return track.ticket;
  }

  movePinch(ticket: ImageGestureTicket, scale: number, x: number, y: number): boolean {
    const track = this.pinch;
    if (!this.owns(ticket, track) || !Number.isFinite(scale) || scale <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) {
      return false;
    }
    const desiredScale = track.scale * (scale / track.eventScale);
    if (!Number.isFinite(desiredScale)) { return false; }
    this.scale(desiredScale);
    const focalX = x - this.width / 2, focalY = y - this.height / 2;
    const desiredX = focalX - track.sceneX * this.current.scale;
    const desiredY = focalY - track.sceneY * this.current.scale;
    this.move(desiredX, desiredY);
    // Keep the moving two-finger focal point on its scene point, rebasing the
    // reference only where the zero-margin layout boundary stopped translation.
    if (Math.abs(desiredX - this.current.x) > 0.000000001) { track.sceneX = (focalX - this.current.x) / this.current.scale; }
    if (Math.abs(desiredY - this.current.y) > 0.000000001) { track.sceneY = (focalY - this.current.y) / this.current.scale; }
    return true;
  }

  endPinch(ticket: ImageGestureTicket, scale: number, x: number, y: number): boolean {
    const changed = this.movePinch(ticket, scale, x, y); this.cancel(ticket); return changed;
  }

  cancel(ticket: ImageGestureTicket): void {
    if (this.owns(ticket, this.panOne)) { this.panOne = new ImageGestureTrack(); }
    if (this.owns(ticket, this.panTwo)) { this.panTwo = new ImageGestureTrack(); }
    if (this.owns(ticket, this.pinch)) { this.pinch = new ImageGestureTrack(); }
  }

  reset(scope: ImageGestureScope): boolean {
    if (!this.admits(scope)) { return false; }
    this.clearMotion();
    this.current = new ImageTransformView(); return true;
  }

  zoomBy(scope: ImageGestureScope, delta: number): boolean {
    if (!this.admits(scope) || !Number.isFinite(delta)) { return false; }
    this.clearMotion();
    this.scale(this.current.scale + delta); this.move(this.current.x, this.current.y); return true;
  }

  zoomWheel(scope: ImageGestureScope, delta: number, x: number, y: number): boolean {
    if (!this.admits(scope) || !Number.isFinite(delta) || delta === 0 || !Number.isFinite(x) || !Number.isFinite(y) ||
      x < 0 || x > this.width || y < 0 || y > this.height) { return false; }
    this.clearMotion();
    const previous = this.current.scale;
    this.scale(previous * Math.exp(-delta / MOUSE_SCROLL_SCALE_FACTOR));
    const ratio = this.current.scale / previous;
    const focalX = x - this.width / 2, focalY = y - this.height / 2;
    this.move(focalX - (focalX - this.current.x) * ratio, focalY - (focalY - this.current.y) * ratio);
    return true;
  }
}
