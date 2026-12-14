part of '../workbench_native.dart';

mixin _WorkbenchTasks on _WorkbenchTransport
    implements
        WorkbenchIoTaskControl,
        WorkbenchHttpStreamPreview,
        FileTaskBackend,
        FsWatchBackend,
        FsWatchPlatformCapabilities,
        DirectoryTaskBackend,
        BlobUploadBackend,
        BlobUploadMetadataBackend,
        BlobUploadHistoryBackend,
        BlobHistoryDeliveryBackend,
        BlobPlanBackend,
        DirectoryTaskPlatformCapabilities,
        NativeDirectoryPickerCapabilities,
        ChannelTaskBackend,
        ChangesCheckpointBackend,
        ChangesObservationBackend,
        ChangesWaitBackend,
        FileTaskPlatformCapabilities,
        MutationTaskSupport,
        GuestMutationSupport {
  IoTaskSnapshot _ioSnapshot(host.ResponseReader response, {Uint8List? key}) {
    final snapshot = HttpTaskCodec.snapshot(response.ioState);
    if (key != null && !RustWorkbench._same(snapshot.key, key)) {
      throw const FormatException('IO task response identity changed');
    }
    return snapshot;
  }

  @override
  bool get supportsSelectedFileTasks => _nativeProcess != null;

  @override
  bool get supportsMutationTasks =>
      Platform.isWindows && _nativeProcess != null;

  @override
  late final MutationTaskBackend mutationTasks = NativeMutationTaskClient(
    _callDecoded,
  );

  @override
  bool get supportsGuestMutationTasks =>
      Platform.isWindows && _nativeProcess != null;

  @override
  late final GuestMutationBackend guestMutationTasks =
      NativeGuestMutationClient(_callDecoded);

  /// Retained per backend; attaching a recovery view never starts IO.
  late final MutationRecoverySession mutationRecovery =
      MutationRecoverySession.forBackend(mutationTasks, this);

  @override
  bool get supportsLocalChannels =>
      Platform.isWindows &&
      channel is SupervisedWorkbenchChannel &&
      (channel as SupervisedWorkbenchChannel).supervision.value?.phase ==
          'Running';

  late final _channelTasks = NativeChannelTaskClient(
    _localChannelExchange,
    () => supportsLocalChannels,
  );
  Future<T> _localChannelExchange<T>(
    host.Action action, {
    void Function(host.RequestBuilder)? configure,
    required T Function(host.ResponseReader) decode,
    required bool clearReply,
  }) => _exchangeDecoded<T>(
    action,
    configure: configure,
    decode: decode,
    clearReply: clearReply,
    updatePresentation: false,
    routeBusiness: false,
  );
  @override
  Future<ReviewedChangesProgress> inspectChangesCheckpoint(
    String packageId,
    Uint8List digest,
    BigInt revision,
    ChangesWindowReview selection,
  ) => _channelTasks.inspectChangesCheckpoint(
    packageId,
    digest,
    revision,
    selection,
  );
  @override
  Future<ReviewedChangesProgress?> observeChangesCheckpoint(
    String packageId,
    Uint8List digest,
    BigInt revision,
    ChangesWindowReview selection,
  ) => _channelTasks.observeChangesCheckpoint(
    packageId,
    digest,
    revision,
    selection,
  );
  @override
  Future<ChangesWaitStatus> startChangesWait(ChannelPrepareRequest request) =>
      _channelTasks.startChangesWait(request);
  @override
  Future<ChangesWaitStatus> changesWaitStatus(
    Uint8List submission, {
    bool cancel = false,
  }) => _channelTasks.changesWaitStatus(submission, cancel: cancel);
  @override
  Future<ChannelTaskSnapshot> claimChangesWait(Uint8List submission) =>
      _channelTasks.claimChangesWait(submission);
  @override
  Future<ChannelTaskSnapshot> prepareChannel(ChannelPrepareRequest request) =>
      _channelTasks.prepareChannel(request);
  @override
  Future<ChannelTaskSnapshot> appendChannel(
    Uint8List key,
    ChannelSourceFrame frame,
  ) => _channelTasks.appendChannel(key, frame);
  @override
  Future<ChannelTaskSnapshot> runChannel(Uint8List key, Uint8List input) =>
      _channelTasks.runChannel(key, input);
  @override
  Future<ChannelTaskSnapshot> statusChannel(Uint8List key) =>
      _channelTasks.statusChannel(key);
  @override
  Future<ChannelTaskSnapshot> closeChannel(Uint8List key) =>
      _channelTasks.closeChannel(key);
  @override
  Future<ChannelSentFrame?> readChannelSent(Uint8List key, BigInt sequence) =>
      _channelTasks.readChannelSent(key, sequence);

  @override
  bool get supportsFsWatch => Platform.isWindows;
  late final _fsWatch = NativeFsWatchClient(_callDecoded);
  @override
  Future<void> approveFsWatch(
    String packageId,
    Uint8List digest,
    BigInt revision,
    bool approved,
  ) => _fsWatch.approveFsWatch(packageId, digest, revision, approved);
  @override
  Future<FsWatchSnapshot> startFsWatch(FsWatchRequest request) =>
      _fsWatch.startFsWatch(request);
  @override
  Future<FsWatchSnapshot> pollFsWatch(Uint8List key) =>
      _fsWatch.pollFsWatch(key);
  @override
  Future<FsWatchReply> readFsWatch(Uint8List key) => _fsWatch.readFsWatch(key);
  late final _fileTasks = NativeFileTaskClient(_callDecoded);
  late final _directoryTasks = NativeDirectoryTaskClient(_callDecoded);
  late final _blobPlans = NativeBlobPlanClient(_callDecoded);
  @override
  Future<BlobPlanSnapshot> startBlobPlan(BlobPlanRequest request) =>
      _blobPlans.startBlobPlan(request);
  @override
  Future<BlobPlanSnapshot> statusBlobPlan(Uint8List key) =>
      _blobPlans.statusBlobPlan(key);
  @override
  Future<BlobPlanReply> readBlobPlan(Uint8List key) =>
      _blobPlans.readBlobPlan(key);
  @override
  Future<BlobPlanSnapshot> cancelBlobPlan(Uint8List key) =>
      _blobPlans.cancelBlobPlan(key);
  @override
  Future<void> acknowledgeBlobPlan(Uint8List key) =>
      _blobPlans.acknowledgeBlobPlan(key);
  @override
  Future<BlobPlanSnapshot> approveBlobPlan(
    Uint8List key,
    BlobPlanView reviewed,
  ) => _blobPlans.approveBlobPlan(key, reviewed);
  @override
  Future<BlobPlanSnapshot?> discoverBlobPlan(Uint8List submission) =>
      _blobPlans.discoverBlobPlan(submission);
  late final _blobUploads = NativeBlobUploadClient(_callDecoded);
  late final _blobUploadMetadata = NativeBlobUploadClient(
    _localChannelExchange,
  );
  @override
  Future<BlobUploadMetadataReview> reviewBlobUploadMetadata(Uint8List key) =>
      _blobUploadMetadata.reviewBlobUploadMetadata(key);
  @override
  Future<BlobUploadMetadataCompletion> completeBlobUploadMetadata(
    BlobUploadMetadataReview review,
  ) => _blobUploadMetadata.completeBlobUploadMetadata(review);
  late final _blobHistoryDeliveries = NativeBlobHistoryDeliveryClient(
    _localChannelExchange,
  );
  @override
  Future<BlobHistoryDeliveryPreview> prepareBlobHistoryDelivery(
    BlobHistoryDeliveryRequest request,
  ) => _blobHistoryDeliveries.prepareBlobHistoryDelivery(request);
  @override
  Future<BlobHistoryDeliveryPreview> previewBlobHistoryDelivery(
    Uint8List key,
    BlobHistoryDeliveryRequest expected,
  ) => _blobHistoryDeliveries.previewBlobHistoryDelivery(key, expected);
  @override
  Future<BlobHistoryDeliveryReceipt> approveBlobHistoryDelivery(
    BlobHistoryDeliveryPreview reviewed,
  ) => _blobHistoryDeliveries.approveBlobHistoryDelivery(reviewed);
  @override
  Future<BlobHistoryDeliveryReceipt> readBlobHistoryDelivery(
    Uint8List key,
    Uint8List requestId, {
    String? expectedOutputType,
  }) => _blobHistoryDeliveries.readBlobHistoryDelivery(
    key,
    requestId,
    expectedOutputType: expectedOutputType,
  );
  @override
  Future<BlobHistoryDeliveryReceipt> cancelBlobHistoryDelivery(
    Uint8List key,
    Uint8List requestId,
  ) => _blobHistoryDeliveries.cancelBlobHistoryDelivery(key, requestId);
  @override
  Future<BlobHistoryDeliveryReceipt> acknowledgeBlobHistoryDelivery(
    BlobHistoryDeliveryReceipt original,
  ) => _blobHistoryDeliveries.acknowledgeBlobHistoryDelivery(original);
  @override
  Future<BlobHistoryDeliveryReceipt?> discoverBlobHistoryDelivery(
    Uint8List requestId, {
    String? expectedOutputType,
  }) => _blobHistoryDeliveries.discoverBlobHistoryDelivery(
    requestId,
    expectedOutputType: expectedOutputType,
  );
  late final _blobUploadHistory = NativeBlobUploadHistoryClient(
    _localChannelExchange,
  );
  @override
  Future<BlobUploadHistoryPage> listBlobUploadHistory({
    Uint8List? after,
    int limit = 16,
  }) => _blobUploadHistory.listBlobUploadHistory(after: after, limit: limit);
  @override
  Future<BlobUploadHistoryInspection> inspectBlobUploadHistory(
    Uint8List submission,
  ) => _blobUploadHistory.inspectBlobUploadHistory(submission);
  @override
  Future<void> approveBlobUpload(
    String packageId,
    Uint8List digest,
    BigInt revision,
    bool approved,
  ) => _blobUploads.approveBlobUpload(packageId, digest, revision, approved);
  @override
  Future<BlobUploadSnapshot> startBlobUpload(BlobUploadRequest request) =>
      _blobUploads.startBlobUpload(request);
  @override
  Future<BlobUploadSnapshot> statusBlobUpload(Uint8List key) =>
      _blobUploads.statusBlobUpload(key);
  @override
  Future<BlobUploadReply> readBlobUpload(Uint8List key) =>
      _blobUploads.readBlobUpload(key);
  @override
  Future<BlobUploadSnapshot> inspectBlobUpload(Uint8List key) =>
      _blobUploads.inspectBlobUpload(key);
  @override
  Future<BlobUploadSnapshot> confirmBlobUpload(
    Uint8List key,
    BlobUploadObservation expected,
  ) => _blobUploads.confirmBlobUpload(key, expected);
  @override
  bool get supportsSelectedDirectoryTasks =>
      Platform.isWindows && _nativeProcess != null;
  @override
  bool get supportsNativeDirectoryPicker => supportsSelectedDirectoryTasks;
  @override
  Future<IoTaskSnapshot> startDirectory(DirectoryTaskRequest request) =>
      _directoryTasks.startDirectory(request);
  @override
  Future<IoTaskSnapshot> runDirectoryGuest(Uint8List key, int timeoutMs) =>
      _directoryTasks.runDirectoryGuest(key, timeoutMs);
  @override
  Future<IoTaskSnapshot> finishDirectory(Uint8List key) =>
      _directoryTasks.finishDirectory(key);
  @override
  Future<DirectoryTaskRead> readDirectory(Uint8List key) =>
      _directoryTasks.readDirectory(key);
  @override
  Future<DirectoryTaskRead> readDirectoryGuest(Uint8List key) =>
      _directoryTasks.readDirectoryGuest(key);

  @override
  Future<IoTaskSnapshot> startFile(FileTaskRequest request) =>
      _fileTasks.startFile(request);
  @override
  Future<IoTaskSnapshot> requestFileChunk(
    Uint8List key,
    BigInt offset,
    int limit,
  ) => _fileTasks.requestFileChunk(key, offset, limit);
  @override
  Future<IoTaskSnapshot> finishFile(Uint8List key) =>
      _fileTasks.finishFile(key);
  @override
  Future<FileTaskRead> readFile(Uint8List key) => _fileTasks.readFile(key);

  @override
  Future<IoTaskSnapshot> startHttp(HttpTaskRequest request) async {
    HttpTaskCodec.validateRequest(request);
    final response = await _call(
      host.Action.httpStart,
      configure: (r) => HttpTaskCodec.writeRequest(request, r.initHttpStart()),
    );
    final snapshot = _ioSnapshot(response);
    if (snapshot.key == null ||
        !RustWorkbench._same(snapshot.submission, request.submission)) {
      throw const FormatException('HTTP submission acknowledgement changed');
    }
    return snapshot;
  }

  @override
  Future<IoTaskSnapshot> ioStatus() async =>
      _ioSnapshot(await _call(host.Action.ioStatus));

  Future<IoTaskSnapshot> _ioAction(host.Action action, Uint8List key) async {
    final expected = HttpTaskCodec.identity(key);
    final response = await _call(action, configure: (r) => r.ioKey = expected);
    if (action == host.Action.ioAcknowledge) {
      final snapshot = _ioSnapshot(response);
      if (snapshot.key != null || snapshot.storage != IoStoragePhase.local) {
        throw const FormatException('IO task acknowledgement incomplete');
      }
      return snapshot;
    }
    return _ioSnapshot(response, key: expected);
  }

  @override
  Future<(IoTaskSnapshot, Uint8List)> pollHttpStream(
    Uint8List key,
    int offset,
  ) async {
    final expected = HttpTaskValidation.identity(key);
    if (offset < 0 || offset > 65536) throw RangeError.range(offset, 0, 65536);
    final response = await _call(
      host.Action.ioPoll,
      configure: (r) {
        r.ioKey = expected;
        r.operation = 'morrow.sse.preview.v1';
        r.offset = offset;
      },
    );
    final bytes = Uint8List.fromList(response.payload ?? const []);
    if (bytes.length > 16384 || offset + bytes.length > 65536) {
      throw const FormatException('Invalid SSE preview');
    }
    return (_ioSnapshot(response, key: expected), bytes);
  }

  @override
  Future<IoTaskSnapshot> pollIo(Uint8List key) =>
      _ioAction(host.Action.ioPoll, key);
  @override
  Future<IoTaskSnapshot> cancelIo(Uint8List key) =>
      _ioAction(host.Action.ioCancel, key);
  @override
  Future<IoTaskSnapshot> repairIo(Uint8List key) =>
      _ioAction(host.Action.ioRepair, key);
  @override
  Future<IoTaskSnapshot> acknowledgeIo(Uint8List key) =>
      _ioAction(host.Action.ioAcknowledge, key);
  @override
  Future<IoTaskRead> readIo(Uint8List key) async {
    final expected = HttpTaskCodec.identity(key);
    final response = await _call(
      host.Action.ioRead,
      configure: (r) => r.ioKey = expected,
    );
    return IoTaskRead(
      snapshot: _ioSnapshot(response, key: expected),
      result: HttpTaskCodec.result(response.ioResult),
    );
  }
}
