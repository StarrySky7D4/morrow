import 'dart:convert';
import 'dart:typed_data';

import 'package:capnproto_dart/capnproto_dart.dart';

import 'editor_draft.dart';
import 'generated/editor_draft_api.capnp.dart' as wire;
import 'generated/identity.dart' as contract;
import 'versioned_content_codec.dart';

part 'editor_draft_codec/validation.dart';
part 'editor_draft_codec/request.dart';
part 'editor_draft_codec/handoff.dart';
part 'editor_draft_codec/record.dart';
part 'editor_draft_codec/lineage.dart';
part 'editor_draft_codec/proposals.dart';
part 'editor_draft_codec/archive.dart';
part 'editor_draft_codec/envelope.dart';

/// The protobuf journal body is limited to 4 MiB by the host. Cap'n Proto
/// framing can be larger, so the private transfer lane admits up to 8 MiB.
abstract final class EditorDraftCodec {
  static const int maxFrameBytes = 8 * 1024 * 1024;

  static BigInt unsigned(int carrier) =>
      VersionedContentCodec.unsigned(carrier);
  static int wireU64(BigInt value) => VersionedContentCodec.wireU64(value);

  static Uint8List encodeWrite(EditorDraftWriteRequest request) =>
      _encodeWrite(request);

  static Uint8List encodeHandoff(EditorDraftHandoffRequest handoff) =>
      _encodeHandoff(handoff);

  static EditorDraftHandoffRequest decodeHandoff(Uint8List bytes) =>
      _decodeHandoff(bytes);

  static Uint8List encodeResume(EditorDraftResumeRequest proposal) =>
      _encodeResume(proposal);

  static EditorDraftResumeRequest decodeResume(Uint8List bytes) =>
      _decodeResume(bytes);

  static Uint8List encodeHandoffProposal(EditorDraftHandoffProposal proposal) =>
      _encodeHandoffProposal(proposal);

  static EditorDraftHandoffProposal decodeHandoffProposal(Uint8List bytes) =>
      _decodeHandoffProposal(bytes);

  static void validateHandoffProposalIdentity(
    String cardId,
    String parentDraftId,
    String childOperation,
  ) => _validateHandoffProposalIdentity(cardId, parentDraftId, childOperation);

  static void validateHandoffProposalPageRequest({
    required String cursor,
    required int limit,
  }) => _validateHandoffProposalPageRequest(cursor: cursor, limit: limit);

  static void validateRetirement(EditorDraftRetirementRequest request) =>
      _validateRetirement(request);

  static void validateLineagePageRequest({
    String cursor = '',
    int limit = 32,
  }) => _validateLineagePageRequest(cursor: cursor, limit: limit);

  static Uint8List encodeArchiveMaintenance(
    EditorDraftRecord original,
    EditorDraftArchiveReceipt archive,
    String operation,
  ) => _encodeArchiveMaintenance(original, archive, operation);

  static EditorDraftEnvelope decodeEnvelope(Uint8List bytes) =>
      _decodeEnvelope(bytes);
}
