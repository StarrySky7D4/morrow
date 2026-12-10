import { NodeContent } from '@kit.ArkUI';
import native from 'libmorrow.so';

@Component
export struct AppearancePreview {
  @Prop @Watch('updatePreview') title: string = '';
  @Prop @Watch('updatePreview') dark: boolean = false;
  @Prop @Watch('updatePreview') active: boolean = true;
  private content: NodeContent = new NodeContent();
  private attached: boolean = false;

  aboutToDisappear(): void {
    this.attached = false;
    native.releasePreview(this.content);
  }

  private updatePreview(): void {
    if (this.attached && this.active) {
      native.renderPreview(this.content, this.title, '', this.dark);
    }
  }

  build() {
    Column() {
      ContentSlot(this.content)
    }.width('100%').onAppear((): void => {
      this.attached = true;
      this.updatePreview();
    })
  }
}
