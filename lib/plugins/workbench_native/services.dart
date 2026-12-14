part of '../workbench_native.dart';

mixin _WorkbenchServices on _WorkbenchTransport
    implements
        WorkbenchServiceControl,
        WorkbenchServiceRunControl,
        WorkbenchServiceTlsControl,
        WorkbenchTlsIdentityControl {
  @override
  Future<ServiceConfigPage> serviceConfigPage({
    String? after,
    Uint8List? snapshot,
  }) {
    final bound = snapshot == null ? null : Uint8List.fromList(snapshot);
    return _callDecoded<ServiceConfigPage>(
      host.Action.serviceConfigPage,
      configure: (r) =>
          ServiceCodec.writeConfigPage(r, after: after, snapshot: bound),
      decode: ServiceCodec.configPage,
      clearReply: true,
    );
  }

  @override
  Future<StoredServiceConfig> saveServiceConfig(ServiceConfigUpdate update) =>
      _callDecoded<StoredServiceConfig>(
        host.Action.serviceConfigSave,
        configure: (r) =>
            ServiceCodec.writeConfig(update, r.initServiceConfig()),
        decode: ServiceCodec.configResult,
        clearReply: true,
      );

  @override
  Future<StoredServiceConfig> disableServiceConfig(
    String id,
    BigInt expectedRevision,
  ) => _callDecoded<StoredServiceConfig>(
    host.Action.serviceConfigDisable,
    configure: (r) => ServiceCodec.writeConfigDisable(id, expectedRevision, r),
    decode: ServiceCodec.configResult,
    clearReply: true,
  );

  @override
  Future<ServiceAuthorityPage> serviceAuthorityPage({
    Uint8List? after,
    Uint8List? snapshot,
  }) {
    final cursor = after == null ? null : Uint8List.fromList(after);
    final bound = snapshot == null ? null : Uint8List.fromList(snapshot);
    return _callDecoded<ServiceAuthorityPage>(
      host.Action.serviceAuthorityPage,
      configure: (r) =>
          ServiceCodec.writeAuthorityPage(r, after: cursor, snapshot: bound),
      decode: ServiceCodec.authorityPage,
      clearReply: true,
    );
  }

  @override
  Future<IssuedServiceAuthentication> issueServiceAuthentication({
    required Uint8List reference,
    required BigInt expectedRevision,
    required String principalId,
    required int lifetimeDays,
  }) {
    final owned = Uint8List.fromList(reference);
    return _callDecoded<IssuedServiceAuthentication>(
      host.Action.serviceAuthenticationIssue,
      configure: (r) => ServiceCodec.writeAuthentication(
        r,
        reference: owned,
        expectedRevision: expectedRevision,
        principalId: principalId,
        lifetimeDays: lifetimeDays,
      ),
      decode: ServiceCodec.issuedAuthentication,
      clearReply: true,
    );
  }

  @override
  Future<StoredServiceAuthority> disableServiceAuthority(
    Uint8List reference,
    BigInt expectedRevision,
  ) {
    final owned = Uint8List.fromList(reference);
    return _callDecoded<StoredServiceAuthority>(
      host.Action.serviceAuthorityDisable,
      configure: (r) =>
          ServiceCodec.writeAuthorityDisable(owned, expectedRevision, r),
      decode: ServiceCodec.authorityResult,
      clearReply: true,
    );
  }

  @override
  Future<StoredServiceAuthority> saveServicePublication(
    ServicePublicationUpdate update,
  ) => _callDecoded<StoredServiceAuthority>(
    host.Action.servicePublicationSave,
    configure: (r) =>
        ServiceCodec.writePublication(update, r.initServicePublication()),
    decode: ServiceCodec.publicationResult,
    clearReply: true,
  );

  @override
  Future<ServiceRunSnapshot> startServiceRun(ServiceRunRequest request) async {
    ServiceRunValidation.request(request);
    try {
      return await _callDecoded<ServiceRunSnapshot>(
        host.Action.serviceRunStart,
        configure: (r) =>
            ServiceRunCodec.writeRequest(request, r.initServiceRun()),
        decode: (r) =>
            ServiceRunCodec.snapshot(r, expectedSubmission: request.submission),
        clearReply: true,
        updatePresentation: false,
      );
    } on _HostResponseError catch (error) {
      throw ServiceRunStartFailure(error.message);
    }
  }

  @override
  Future<ServiceTlsSelection> inspectServiceTls({
    required String certificatePath,
    required String privateKeyPath,
  }) {
    ServiceRunValidation.tlsPath(certificatePath);
    ServiceRunValidation.tlsPath(privateKeyPath);
    return _callDecoded<ServiceTlsSelection>(
      host.Action.serviceTlsInspect,
      configure: (r) {
        final selected = r.initServiceTls();
        selected.certificatePath = certificatePath;
        selected.privateKeyPath = privateKeyPath;
      },
      decode: (r) => ServiceRunCodec.tlsSelection(
        r,
        certificatePath: certificatePath,
        privateKeyPath: privateKeyPath,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceTlsIdentityPage> tlsIdentityPage({
    Uint8List? after,
    Uint8List? snapshot,
  }) {
    final cursor = after == null ? null : ServiceRunValidation.identity(after);
    final frozenSnapshot = snapshot == null
        ? null
        : ServiceRunValidation.identity(snapshot);
    if (cursor != null && frozenSnapshot == null) {
      throw const FormatException('TLS identity snapshot required');
    }
    return _callDecoded<ServiceTlsIdentityPage>(
      host.Action.tlsIdentityPage,
      configure: (r) {
        if (cursor != null) r.serviceCursor = cursor;
        if (frozenSnapshot != null) r.serviceSnapshot = frozenSnapshot;
      },
      decode: (r) => ServiceTlsIdentityCodec.page(
        r,
        after: cursor,
        expectedSnapshot: frozenSnapshot,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceTlsIdentityInfo> saveTlsIdentity({
    required ServiceTlsSelection selection,
    required Uint8List reference,
    required BigInt expectedRevision,
  }) {
    final frozenReference = Uint8List.fromList(reference).asUnmodifiableView();
    final frozen = ServiceTlsSelection(
      certificatePath: selection.certificatePath,
      privateKeyPath: selection.privateKeyPath,
      certificateSha256: selection.certificateSha256,
      validity: selection.validity,
    );
    ServiceRunValidation.tlsMutation(
      frozenReference,
      expectedRevision,
      create: true,
    );
    ServiceRunValidation.tlsSelection(frozen);
    if (expectedRevision == ServiceRunValidation.maxTlsRevision) {
      throw const FormatException('TLS identity revision exhausted');
    }
    return _callDecoded<ServiceTlsIdentityInfo>(
      host.Action.tlsIdentitySave,
      configure: (r) {
        r.serviceReference = frozenReference;
        r.revisionBigInt = expectedRevision;
        ServiceRunCodec.writeTls(frozen, r.initServiceTls());
      },
      decode: (r) => ServiceTlsIdentityCodec.saved(
        r,
        reference: frozenReference,
        revision: expectedRevision + BigInt.one,
        certificateSha256: frozen.certificateSha256,
        disabled: false,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceTlsIdentityInfo> disableTlsIdentity(
    ServiceTlsIdentityInfo expected,
  ) {
    final choice = expected.choice;
    ServiceRunValidation.tlsIdentity(choice);
    if (!expected.disabled &&
        choice.revision == ServiceRunValidation.maxTlsRevision) {
      throw const FormatException('TLS identity revision exhausted');
    }
    return _callDecoded<ServiceTlsIdentityInfo>(
      host.Action.tlsIdentityDisable,
      configure: (r) {
        r.serviceReference = choice.reference;
        r.revisionBigInt = choice.revision;
      },
      decode: (r) => ServiceTlsIdentityCodec.saved(
        r,
        reference: choice.reference,
        revision:
            choice.revision + (expected.disabled ? BigInt.zero : BigInt.one),
        certificateSha256: choice.certificateSha256,
        disabled: true,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceRunSnapshot> serviceRunStatus({Uint8List? key}) {
    final owned = key == null ? null : ServiceRunValidation.identity(key);
    return _callDecoded<ServiceRunSnapshot>(
      host.Action.serviceRunStatus,
      configure: (r) {
        if (owned != null) r.ioKey = owned;
      },
      decode: (r) => ServiceRunCodec.snapshot(r, expectedKey: owned),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<OwnerCommandSnapshot> submitServiceCommand(
    Uint8List task,
    Uint8List submission,
    Uint8List frame,
  ) async {
    final taskId = ServiceRunValidation.identity(task);
    final attempt = ServiceRunValidation.identity(submission);
    ServiceRunValidation.command(frame);
    // The caller owns its original frame. Protect this asynchronous queue copy
    // until host_request has serialized and wiped its own command envelope.
    final input = Uint8List.fromList(frame);
    try {
      return await _callDecoded<OwnerCommandSnapshot>(
        host.Action.commandSubmit,
        configure: (r) {
          r.ioKey = taskId;
          r.commandSubmission = attempt;
          r.payload = input;
        },
        decode: (r) => ServiceRunCodec.command(r, expectedSubmission: attempt),
        clearReply: true,
        updatePresentation: false,
      );
    } finally {
      input.fillRange(0, input.length, 0);
    }
  }

  Future<OwnerCommandSnapshot> _serviceCommandAction(
    host.Action action,
    Uint8List task,
    Uint8List key,
  ) {
    final taskId = ServiceRunValidation.identity(task);
    final commandId = ServiceRunValidation.identity(key);
    return _callDecoded<OwnerCommandSnapshot>(
      action,
      configure: (r) {
        r.ioKey = taskId;
        r.commandKey = commandId;
      },
      decode: (r) => ServiceRunCodec.command(r, expectedKey: commandId),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<OwnerCommandSnapshot> serviceCommandStatus(
    Uint8List task,
    Uint8List key,
  ) => _serviceCommandAction(host.Action.commandStatus, task, key);

  @override
  Future<OwnerCommandSnapshot> serviceCommandBySubmission(
    Uint8List task,
    Uint8List submission,
  ) {
    final taskId = ServiceRunValidation.identity(task);
    final attempt = ServiceRunValidation.identity(submission);
    return _callDecoded<OwnerCommandSnapshot>(
      host.Action.commandStatus,
      configure: (r) {
        r.ioKey = taskId;
        r.commandSubmission = attempt;
      },
      decode: (r) => ServiceRunCodec.command(r, expectedSubmission: attempt),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<OwnerCommandSnapshot> cancelServiceCommand(
    Uint8List task,
    Uint8List key,
  ) => _serviceCommandAction(host.Action.commandCancel, task, key);

  @override
  Future<OwnerCommandRead> readServiceCommand(Uint8List task, Uint8List key) {
    final taskId = ServiceRunValidation.identity(task);
    final commandId = ServiceRunValidation.identity(key);
    return _callDecoded<OwnerCommandRead>(
      host.Action.commandRead,
      configure: (r) {
        r.ioKey = taskId;
        r.commandKey = commandId;
      },
      decode: (r) => ServiceRunCodec.read(r, expectedKey: commandId),
      clearReply: true,
      updatePresentation: false,
    );
  }

  Future<Uint8List> service(Uint8List bytes) async => (await _call(
    host.Action.service,
    configure: (r) => r.payload = bytes,
  )).payload!;
}
