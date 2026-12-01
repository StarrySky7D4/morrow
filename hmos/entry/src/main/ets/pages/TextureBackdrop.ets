import { TextureKind } from '../model/TextureSource';

@Component
export struct TextureBackdrop {
  @Prop uri: string = '';
  @Prop kind: TextureKind = 'image';
  @Prop active: boolean = false;
  @Prop @Watch('syncPlayback') playing: boolean = false;
  onFailure: () => void = (): void => {};
  private controller: VideoController = new VideoController();
  private alive: boolean = false;
  private prepared: boolean = false;

  aboutToAppear(): void { this.alive = true; }
  aboutToDisappear(): void {
    this.alive = false;
    if (this.prepared) { this.controller.stop(); }
    this.prepared = false;
  }

  private syncPlayback(): void {
    if (!this.alive || !this.prepared) { return; }
    if (this.playing) { this.controller.start(); }
    else { this.controller.pause(); }
  }

  private failure(): void {
    if (this.alive) { this.onFailure(); }
  }

  build() {
    Stack() {
      if (this.kind === 'video') {
        Video({ src: this.uri, controller: this.controller })
          .width('100%').height('100%').objectFit(ImageFit.Cover).controls(false).muted(true).loop(true).autoPlay(false)
          .onPrepared((): void => { this.prepared = true; this.syncPlayback(); })
          .onStart((): void => { if (this.alive && !this.playing) { this.controller.pause(); } })
          .onError((): void => this.failure())
      } else if (this.kind === 'image' || this.active) {
        Image(this.uri).width('100%').height('100%').objectFit(ImageFit.Cover).autoResize(true)
          .onError((): void => this.failure())
      }
    }.width('100%').height('100%').clip(true).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
