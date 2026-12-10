import { pasteboard } from '@kit.BasicServicesKit';

export function writeLocalPlainText(text: string): boolean {
  if (!text) { return false; }
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    const properties = data.getProperty();
    properties.shareOption = pasteboard.ShareOption.LOCALDEVICE;
    data.setProperty(properties);
    pasteboard.getSystemPasteboard().setDataSync(data);
    return true;
  } catch (_) { return false; }
}
