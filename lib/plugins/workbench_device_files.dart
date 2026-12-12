import 'dart:typed_data';

import '../attachments/attachment.dart';
import '../media/texture_source.dart';

/// Local platform streams beside the framed host protocol. Implementations must
/// use the same host import/export rules; they never upload files to a service.
abstract interface class WorkbenchDeviceFiles {
  Future<IdeaAttachment> importDeviceFile(String card, IdeaAttachment selected);
  Future<DeviceFilePreview> exportDeviceFile(
    String card,
    String asset,
    String name,
    TextureKind kind,
  );
  bool hasDevicePreview(TextureSource source);
  void releaseDevicePreview(TextureSource source);
  void releaseDevicePreviews();
}

abstract interface class WorkbenchDraftDocuments {
  Future<bool> saveDraftDocument(String path, {required bool bundle});
}

/// A device without native paths can provide bytes alongside a single, bound
/// draft request. The host still owns admission, retention and receipts.
abstract interface class WorkbenchDraftDeviceFiles {
  String draftFileToken();
  void stageDraftInput(String token, Uint8List bytes);
  Future<void> sendDraftFile(
    Uint8List frame,
    String token, {
    required bool exporting,
  });
  Future<Uint8List> readDraftPreview(TextureSource source);
  TextureSource takeDraftOutput(String token, String name, TextureKind kind);
  void releaseDraftFile(String token);
}

class DeviceFilePreview {
  const DeviceFilePreview(this.source, this.bytes, this.sha256);
  final TextureSource source;
  final BigInt bytes;
  final String sha256;
}
