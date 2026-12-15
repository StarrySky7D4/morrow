part of '../editor_draft_codec.dart';

Uint8List _encodeHandoff(EditorDraftHandoffRequest handoff) {
  if (handoff.request.expectedGeneration != BigInt.zero) {
    throw const FormatException('Handoff must create the first child draft');
  }
  _parentLink(handoff.request, handoff.parentLink);
  final message = MessageBuilder();
  final out = message.initRoot(wire.handoffRequestFactory);
  out.version = 1;
  out.digest = Uint8List.fromList(contract.editor_draft_apiDigest);
  _writeRequest(out.initRequest(), handoff.request);
  _writeParentLink(out.initParentLink(), handoff.parentLink);
  final bytes = message.serialize();
  if (bytes.length > EditorDraftCodec.maxFrameBytes) {
    throw const FormatException('Editor draft handoff frame limit');
  }
  return bytes;
}

void _resumeLink(EditorDraftWriteRequest request, EditorDraftResumeLink link) {
  _request(request);
  for (final id in [
    link.parentDraftId,
    link.parentSaveOperation,
    link.parentBusinessOperation,
    link.retirementOperation,
  ]) {
    _identity(id);
  }
  _u64(link.parentGeneration, positive: true, canBeMax: false);
  _digest(link.parentRequestSha256, emptyAllowed: false);
  if (link.parentDraftId == request.draftId ||
      link.parentBusinessOperation == link.parentSaveOperation ||
      link.retirementOperation == link.parentBusinessOperation ||
      link.retirementOperation == link.parentSaveOperation ||
      request.commitOperation.isEmpty ||
      request.captureScope.isEmpty ||
      request.commitOperation == link.parentBusinessOperation ||
      request.commitOperation == link.retirementOperation ||
      request.predecessorOperation.isNotEmpty ||
      request.predecessorDigest.isNotEmpty ||
      (request.expectedGeneration == BigInt.zero &&
          (request.operation != link.parentBusinessOperation ||
              request.captureEvents != 0))) {
    throw const FormatException('Invalid fresh-session resume binding');
  }
}

Uint8List _encodeResume(EditorDraftResumeRequest proposal) {
  final request = proposal.request, link = proposal.resumeLink;
  _resumeLink(request, link);
  if (request.expectedGeneration != BigInt.zero) {
    throw const FormatException('Resume must create a first child draft');
  }
  final message = MessageBuilder();
  final out = message.initRoot(wire.resumeRequestFactory);
  out.version = 1;
  out.digest = Uint8List.fromList(contract.editor_draft_apiDigest);
  _writeRequest(out.initRequest(), request);
  final target = out.initResumeLink();
  target.parentDraftId = link.parentDraftId;
  target.parentGenerationBigInt = link.parentGeneration;
  target.parentSaveOperation = link.parentSaveOperation;
  target.parentRequestSha256 = Uint8List.fromList(link.parentRequestSha256);
  target.parentBusinessOperation = link.parentBusinessOperation;
  target.retirementOperation = link.retirementOperation;
  final bytes = message.serialize();
  if (bytes.length > EditorDraftCodec.maxFrameBytes) {
    throw const FormatException('Resume frame limit');
  }
  return bytes;
}

EditorDraftResumeLink _decodeResumeLink(
  wire.ResumeLinkReader? value,
  EditorDraftWriteRequest request,
) {
  if (value == null ||
      value.parentDraftId == null ||
      value.parentSaveOperation == null ||
      value.parentRequestSha256 == null ||
      value.parentBusinessOperation == null ||
      value.retirementOperation == null) {
    throw const FormatException('Missing fresh-session resume link');
  }
  final link = EditorDraftResumeLink(
    parentDraftId: value.parentDraftId!,
    parentGeneration: value.parentGenerationBigInt,
    parentSaveOperation: value.parentSaveOperation!,
    parentRequestSha256: value.parentRequestSha256!,
    parentBusinessOperation: value.parentBusinessOperation!,
    retirementOperation: value.retirementOperation!,
  );
  _resumeLink(request, link);
  return link;
}

EditorDraftResumeRequest _decodeResume(Uint8List bytes) {
  try {
    final value = _read(bytes).getRoot(wire.resumeRequestFactory);
    _header(value.version, value.digest);
    final request = _decodeRequest(value.request);
    if (request.expectedGeneration != BigInt.zero) {
      throw const FormatException('Resume requires a first child');
    }
    return EditorDraftResumeRequest(
      request: request,
      resumeLink: _decodeResumeLink(value.resumeLink, request),
    );
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Malformed resume frame');
  }
}

void _proposal(EditorDraftHandoffProposal proposal) {
  final handoff = proposal.handoff;
  if (handoff.request.expectedGeneration != BigInt.zero) {
    throw const FormatException('Proposal must create the first child draft');
  }
  _parentLink(handoff.request, handoff.parentLink);
  _identity(proposal.retirementOperation);
  if (proposal.retirementOperation == handoff.request.operation ||
      proposal.retirementOperation == handoff.parentLink.parentSaveOperation ||
      proposal.retirementOperation == handoff.parentLink.committedOperation) {
    throw const FormatException('Reused editor draft proposal operation');
  }
}

Uint8List _encodeHandoffProposal(EditorDraftHandoffProposal proposal) {
  // Validate the entire immutable input before allocating the wire frame.
  _proposal(proposal);
  final message = MessageBuilder();
  final out = message.initRoot(wire.handoffProposalFactory);
  out.version = 1;
  out.digest = Uint8List.fromList(contract.editor_draft_apiDigest);
  _writeRequest(out.initRequest(), proposal.handoff.request);
  _writeParentLink(out.initParentLink(), proposal.handoff.parentLink);
  out.retirementOperation = proposal.retirementOperation;
  final bytes = message.serialize();
  if (bytes.length > EditorDraftCodec.maxFrameBytes) {
    throw const FormatException('Editor draft proposal frame limit');
  }
  return bytes;
}

EditorDraftHandoffProposal _decodeProposal(wire.HandoffProposalReader? value) {
  if (value == null || value.retirementOperation == null) {
    throw const FormatException('Missing editor draft handoff proposal');
  }
  _header(value.version, value.digest);
  final request = _decodeRequest(value.request);
  final result = EditorDraftHandoffProposal(
    handoff: EditorDraftHandoffRequest(
      request: request,
      parentLink: _decodeParentLink(value.parentLink, request),
    ),
    retirementOperation: value.retirementOperation!,
  );
  _proposal(result);
  return result;
}

EditorDraftHandoffProposal _decodeHandoffProposal(Uint8List bytes) {
  try {
    return _decodeProposal(_read(bytes).getRoot(wire.handoffProposalFactory));
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Malformed editor draft handoff proposal');
  }
}

EditorDraftParentLink _decodeParentLink(
  wire.ParentLinkReader? value,
  EditorDraftWriteRequest? request,
) {
  if (value == null ||
      value.parentDraftId == null ||
      value.parentSaveOperation == null ||
      value.parentRequestSha256 == null ||
      value.committedOperation == null ||
      value.committedSha256 == null ||
      value.childOperation == null) {
    throw const FormatException('Missing editor draft parent link');
  }
  final result = EditorDraftParentLink(
    parentDraftId: value.parentDraftId!,
    parentGeneration: value.parentGenerationBigInt,
    parentSaveOperation: value.parentSaveOperation!,
    parentRequestSha256: value.parentRequestSha256!,
    committedOperation: value.committedOperation!,
    committedSha256: value.committedSha256!,
    childOperation: value.childOperation!,
  );
  if (request == null) {
    _linkShape(result);
  } else {
    _parentLink(request, result);
  }
  return result;
}

EditorDraftHandoffRequest _decodeHandoff(Uint8List bytes) {
  try {
    final value = _read(bytes).getRoot(wire.handoffRequestFactory);
    _header(value.version, value.digest);
    final request = _decodeRequest(value.request);
    if (request.expectedGeneration != BigInt.zero) {
      throw const FormatException('Handoff must create the first child draft');
    }
    return EditorDraftHandoffRequest(
      request: request,
      parentLink: _decodeParentLink(value.parentLink, request),
    );
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Malformed editor draft handoff');
  }
}
