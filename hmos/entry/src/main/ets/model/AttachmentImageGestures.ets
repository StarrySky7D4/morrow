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

interface ImageScaleSample {
  timeMs: number;
  scale: number;
}

class ImageGestureTrack {
  ticket: ImageGestureTicket = new ImageGestureTicket();
  offsetX: number = 0;
  offsetY: number = 0;
  scale: number = 1;
  eventScale: number = 1;
  sceneX: number = 0;
  sceneY: number = 0;
  samples: ImageScaleSample[] = [];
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

class ImageScaleInertia {
  ticket: ImageGestureTicket = new ImageGestureTicket();
  from: number = 1;
  to: number = 1;
  focalX: number = 0;
  focalY: number = 0;
  durationMs: number = 0;
  elapsedMs: number = 0;
}

// InteractiveViewer's default scaling and release physics.
const MOUSE_SCROLL_SCALE_FACTOR: number = 200;
const PAN_FRICTION: number = 0.0000135;
const MIN_FLING_SPEED: number = 50;
const MAX_FLING_SPEED: number = 8000;
const MIN_SCALE_VELOCITY: number = 0.1;
const SCALE_SAMPLE_COUNT: number = 20;
const SCALE_SAMPLE_WINDOW_MS: number = 100;
const SCALE_IDLE_MS: number = 40;

function deceleratedProgress(elapsedMs: number, durationMs: number): number {
  const remaining = 1 - Math.min(1, elapsedMs / durationMs);
  return 1 - remaining * remaining;
}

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
  private scaleInertia: ImageScaleInertia | undefined = undefined;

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
    this.panOne = new ImageGestureTrack(); this.panTwo = new ImageGestureTrack(); this.pinch = new ImageGestureTrack();
    this.stopInertia();
  }

  stopInertia(): void {
    this.inertia = undefined; this.scaleInertia = undefined;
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

  private boundedScale(value: number): number { return Math.max(1, Math.min(2.5, value)); }
  private scale(value: number): void { this.current.scale = this.boundedScale(value); }

  private scaleAround(value: number, x: number, y: number): void {
    const previous = this.current.scale;
    this.scale(value);
    const ratio = this.current.scale / previous;
    const focalX = x - this.width / 2, focalY = y - this.height / 2;
    this.move(focalX - (focalX - this.current.x) * ratio, focalY - (focalY - this.current.y) * ratio);
  }

  beginPan(scope: ImageGestureScope, fingers: number, x: number, y: number): ImageGestureTicket {
    if (!this.admits(scope) || !Number.isFinite(x) || !Number.isFinite(y) ||
      (fingers !== 1 && fingers !== 2) || this.pinch.ticket.id > 0 || (fingers === 1 && this.panTwo.ticket.id > 0)) {
      return new ImageGestureTicket();
    }
    this.stopInertia();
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
    this.stopInertia();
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
    const progress = deceleratedProgress(elapsedMs, motion.durationMs);
    this.move(motion.fromX + (motion.toX - motion.fromX) * progress, motion.fromY + (motion.toY - motion.fromY) * progress);
    if (progress === 1 || (this.current.x === this.bounded(motion.toX, this.width) &&
      this.current.y === this.bounded(motion.toY, this.height))) { this.inertia = undefined; }
    return this.inertia !== undefined;
  }

  beginPinch(scope: ImageGestureScope, scale: number, x: number, y: number, timeMs: number = -1): ImageGestureTicket {
    if (!this.admits(scope) || !Number.isFinite(scale) || scale <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) {
      return new ImageGestureTicket();
    }
    const track = new ImageGestureTrack(); track.ticket = this.ticket(scope, 'pinch');
    track.scale = this.current.scale; track.eventScale = scale;
    track.sceneX = (x - this.width / 2 - this.current.x) / this.current.scale;
    track.sceneY = (y - this.height / 2 - this.current.y) / this.current.scale;
    this.sampleScale(track, timeMs, 1);
    this.clearMotion(); this.pinch = track; return track.ticket;
  }

  movePinch(ticket: ImageGestureTicket, scale: number, x: number, y: number, timeMs: number = -1): boolean {
    const track = this.pinch;
    if (!this.owns(ticket, track) || !Number.isFinite(scale) || scale <= 0 || !Number.isFinite(x) || !Number.isFinite(y)) {
      return false;
    }
    const normalizedScale = scale / track.eventScale;
    const desiredScale = track.scale * normalizedScale;
    if (!Number.isFinite(desiredScale)) { return false; }
    this.sampleScale(track, timeMs, normalizedScale);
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

  private sampleScale(track: ImageGestureTrack, timeMs: number, scale: number): void {
    if (!Number.isFinite(timeMs) || timeMs < 0) { return; }
    const samples = track.samples;
    const last = samples[samples.length - 1];
    if (last && timeMs < last.timeMs) { return; }
    if (last && timeMs === last.timeMs) { last.scale = scale; return; }
    samples.push({ timeMs: timeMs, scale: scale });
    if (samples.length > SCALE_SAMPLE_COUNT) { samples.shift(); }
  }

  pinchReleaseVelocity(ticket: ImageGestureTicket, releaseMs: number): number {
    if (!this.owns(ticket, this.pinch) || !Number.isFinite(releaseMs)) { return 0; }
    const samples = this.pinch.samples;
    const last = samples[samples.length - 1];
    if (!last || releaseMs < last.timeMs || releaseMs - last.timeMs > SCALE_IDLE_MS) { return 0; }
    // Fit the recent scale factors to a quadratic, with time zero at the last sample.
    // Centered sums remove the constant term. Time is normalized to the window for stability.
    let count = 0, tSum = 0, t2Sum = 0, t3Sum = 0, t4Sum = 0, scaleSum = 0, tScaleSum = 0, t2ScaleSum = 0;
    let newerMs = last.timeMs;
    for (let index = samples.length - 1; index >= 0; index--) {
      const sample = samples[index];
      const age = last.timeMs - sample.timeMs;
      if (age > SCALE_SAMPLE_WINDOW_MS || newerMs - sample.timeMs > SCALE_IDLE_MS) { break; }
      const time = -age / SCALE_SAMPLE_WINDOW_MS, timeSquared = time * time;
      const scale = sample.scale - last.scale;
      count++; tSum += time; t2Sum += timeSquared; t3Sum += timeSquared * time; t4Sum += timeSquared * timeSquared;
      scaleSum += scale; tScaleSum += time * scale; t2ScaleSum += timeSquared * scale;
      newerMs = sample.timeMs;
    }
    if (count < 3) { return 0; }
    const timeVariance = t2Sum - tSum * tSum / count;
    const squaredTimeVariance = t4Sum - t2Sum * t2Sum / count;
    const timeCovariance = t3Sum - tSum * t2Sum / count;
    const scaleCovariance = tScaleSum - tSum * scaleSum / count;
    const squaredScaleCovariance = t2ScaleSum - t2Sum * scaleSum / count;
    const determinant = timeVariance * squaredTimeVariance - timeCovariance * timeCovariance;
    if (determinant <= 0) { return 0; }
    const velocity = (scaleCovariance * squaredTimeVariance - squaredScaleCovariance * timeCovariance) /
      determinant * (1000 / SCALE_SAMPLE_WINDOW_MS);
    return Number.isFinite(velocity) ? velocity : 0;
  }

  endPinch(ticket: ImageGestureTicket, scale: number, x: number, y: number): boolean {
    const changed = this.movePinch(ticket, scale, x, y); this.cancel(ticket); return changed;
  }

  startScaleInertia(scope: ImageGestureScope, velocity: number, x: number, y: number): ImageGestureTicket | undefined {
    const speed = Math.abs(velocity);
    if (!this.admits(scope) || this.panOne.ticket.id || this.panTwo.ticket.id || this.pinch.ticket.id ||
      !Number.isFinite(speed) || speed <= MIN_SCALE_VELOCITY || !Number.isFinite(x) || !Number.isFinite(y)) { return undefined; }
    const seconds = Math.log(MIN_SCALE_VELOCITY / speed) / Math.log(PAN_FRICTION / 100);
    const logDrag = Math.log(PAN_FRICTION * MOUSE_SCROLL_SCALE_FACTOR);
    const motion = new ImageScaleInertia();
    motion.from = this.current.scale;
    motion.to = motion.from + velocity * Math.expm1(logDrag * seconds) / (10 * logDrag);
    motion.durationMs = Math.round(seconds * 1000);
    if (!motion.durationMs || this.boundedScale(motion.to) === motion.from) { return undefined; }
    motion.focalX = x; motion.focalY = y;
    motion.ticket = this.ticket(scope, 'scale-inertia');
    this.stopInertia();
    this.scaleInertia = motion;
    return motion.ticket;
  }

  advanceScaleInertia(ticket: ImageGestureTicket, elapsedMs: number): boolean {
    const motion = this.scaleInertia;
    if (!motion || ticket.id !== motion.ticket.id || ticket.kind !== motion.ticket.kind || !this.admits(ticket)) { return false; }
    if (!Number.isFinite(elapsedMs) || elapsedMs < motion.elapsedMs) { this.scaleInertia = undefined; return false; }
    motion.elapsedMs = elapsedMs;
    const progress = deceleratedProgress(elapsedMs, motion.durationMs);
    this.scaleAround(motion.from + (motion.to - motion.from) * progress, motion.focalX, motion.focalY);
    if (progress === 1 || this.current.scale === this.boundedScale(motion.to)) { this.scaleInertia = undefined; }
    return this.scaleInertia !== undefined;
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
    this.scaleAround(this.current.scale * Math.exp(-delta / MOUSE_SCROLL_SCALE_FACTOR), x, y);
    return true;
  }
}
