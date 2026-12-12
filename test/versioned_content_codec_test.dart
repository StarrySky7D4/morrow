import 'dart:typed_data';

import 'package:capnproto_dart/capnproto_dart.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:morrow_studio/plugins/generated/content_api.capnp.dart' as wire;
import 'package:morrow_studio/plugins/generated/identity.dart' as contract;
import 'package:morrow_studio/plugins/versioned_content.dart';
import 'package:morrow_studio/plugins/versioned_content_codec.dart';

Uint8List recordFrame(
  BigInt revision, {
  int formatVersion = 1,
  bool badDigest = false,
  String envelopeId = 'card-1',
  String cardId = 'card-1',
  int? completeCount,
  int ambiguousCompletion = 2,
  BigInt? assetBytes,
}) {
  final message = MessageBuilder();
  final envelope = message.initRoot(wire.envelopeFactory);
  envelope.version = 1;
  envelope.digest = Uint8List.fromList(
    badDigest ? List<int>.filled(32, 0) : contract.content_apiDigest,
  );
  envelope.kind = wire.EnvelopeKind.record;
  envelope.id = envelopeId;
  envelope.operation = '';
  envelope.sourceRevisionBigInt = revision;
  envelope.revisionBigInt = revision;
  final card = envelope.initRecord();
  card.id = cardId;
  card.title = 'title';
  card.revisionBigInt = revision;
  card.formatVersion = formatVersion;
  card.description = '';
  card.category = '灵感';
  card.stage = '待整理';
  card.hypothesis = '';
  card.conclusion = '';
  card.projectedStage = '待整理';
  if (assetBytes != null) {
    final asset = card.initAssets(1)[0];
    asset.id = 'asset-1';
    asset.name = 'asset.bin';
    asset.kind = 'file';
    asset.bytesBigInt = assetBytes;
  }
  card.completeCount = completeCount ?? (formatVersion == 2 ? 0 : 0);
  card.incompleteCount = formatVersion == 2 ? 1 : 0;
  card.ambiguousCount = formatVersion == 2 ? 1 : 0;
  if (formatVersion == 2) {
    final tasks = card.initTasks(2);
    final first = tasks[0];
    first.id = 'task-1';
    first.text = 'open';
    first.completion = 0;
    final second = tasks[1];
    second.id = 'task-2';
    second.text = 'duplicate';
    second.completion = ambiguousCompletion;
    second.legacyCompleted = true;
    second.legacyDuplicates = 2;
    final bytes = Uint8List.fromList([0x08, 0x01, 0xa2, 0x06, 0x01, 0xff]);
    final origin = card.initOrigin();
    origin.cardId = cardId;
    origin.sourceRevisionBigInt = revision - BigInt.one;
    origin.sourceSha256 = Uint8List.fromList(sha256.convert(bytes).bytes);
    origin.migratorVersion = 1;
    origin.targetVersion = 2;
    origin.originalProperties = bytes;
    origin.historicalProjectStage = '待整理';
    origin.originalTitle = 'original';
  }
  return message.serialize();
}

Uint8List planFrame(BigInt revision, {String operation = 'migrate-card-1'}) {
  final message = MessageBuilder();
  final out = message.initRoot(wire.envelopeFactory);
  out.version = 1;
  out.digest = Uint8List.fromList(contract.content_apiDigest);
  out.kind = wire.EnvelopeKind.plan;
  out.id = 'card-1';
  out.operation = operation;
  out.sourceRevisionBigInt = revision;
  out.revisionBigInt = revision;
  return message.serialize();
}

Uint8List commitFrame(
  BigInt sourceRevision, {
  String operation = 'edit-card-1',
  BigInt? reportedSource,
}) {
  final revision = sourceRevision + BigInt.one;
  final message = MessageBuilder();
  final out = message.initRoot(wire.envelopeFactory);
  out.version = 1;
  out.digest = Uint8List.fromList(contract.content_apiDigest);
  out.kind = wire.EnvelopeKind.commit;
  out.id = 'card-1';
  out.operation = operation;
  out.sourceRevisionBigInt = reportedSource ?? sourceRevision;
  out.revisionBigInt = revision;
  final card = out.initRecord();
  card.id = 'card-1';
  card.title = 'title';
  card.revisionBigInt = revision;
  card.formatVersion = 1;
  card.description = '';
  card.category = '灵感';
  card.stage = '待整理';
  card.hypothesis = '';
  card.conclusion = '';
  card.projectedStage = '待整理';
  return message.serialize();
}

Uint8List _prefix(List<(BigInt, Uint8List)> rows) {
  final builder = BytesBuilder();
  final header = ByteData(8)
    ..setUint32(0, 0x4d565031, Endian.big)
    ..setUint32(4, rows.length, Endian.little);
  builder.add(header.buffer.asUint8List());
  for (final (revision, frame) in rows) {
    final entry = ByteData(12)
      ..setUint32(0, revision.toUnsigned(32).toInt(), Endian.little)
      ..setUint32(4, (revision >> 32).toInt(), Endian.little)
      ..setUint32(8, frame.length, Endian.little);
    builder.add(entry.buffer.asUint8List());
    builder.add(frame);
  }
  return builder.takeBytes();
}

void main() {
  test('MVP1 preserves mixed record order and exact unsigned revisions', () {
    final maximum = VersionedContentCodec.maxU64;
    final large = (BigInt.one << 63) + BigInt.from(17);
    final bytes = _prefix([
      (large, recordFrame(large)),
      (
        maximum,
        recordFrame(maximum, formatVersion: 2, envelopeId: 'b', cardId: 'b'),
      ),
    ]);
    const ids = ['card-1', 'b', 'uncovered'];
    final records = VersionedContentCodec.decodePagePrefix(bytes, ids: ids);
    expect(records.map((r) => r.id), ['card-1', 'b']);
    expect(records.map((r) => r.revision), [large, maximum]);
    expect(records.last.ambiguousCount, 1);
    expect(VersionedContentCodec.decodePagePrefix(null, ids: ids), isEmpty);
    expect(
      VersionedContentCodec.decodePagePrefix(Uint8List(0), ids: ids),
      isEmpty,
    );
    expect(
      () => VersionedContentCodec.decodePagePrefix(bytes, ids: ['b', 'card-1']),
      throwsFormatException,
    );
  });

  test('MVP1 rejects bad framing and bad records anywhere in the prefix', () {
    final revision = BigInt.from(3);
    final first = (revision, recordFrame(revision));
    final valid = _prefix([first]);
    Uint8List change(int offset, int word) {
      final bytes = Uint8List.fromList(valid);
      ByteData.sublistView(bytes).setUint32(offset, word, Endian.little);
      return bytes;
    }

    for (final bytes in [
      Uint8List(7),
      Uint8List.sublistView(valid, 0, 19),
      Uint8List.sublistView(valid, 0, valid.length - 1),
      Uint8List.fromList([...valid, 0]),
      change(0, 0),
      change(4, 0),
      change(4, 3),
      change(8, 0),
      change(8, 4),
      change(16, 0),
      change(16, 0xffffffff),
      _prefix([first, (revision, recordFrame(revision, envelopeId: 'b'))]),
      _prefix([
        first,
        (
          revision,
          recordFrame(revision, envelopeId: 'b', cardId: 'b', badDigest: true),
        ),
      ]),
      _prefix([(revision, planFrame(revision))]),
    ]) {
      expect(
        () =>
            VersionedContentCodec.decodePagePrefix(bytes, ids: ['card-1', 'b']),
        throwsFormatException,
      );
    }
  });

  test('MVP1 enforces the 128-record prefix limit', () {
    final ids = List.generate(129, (i) => 'id-$i');
    final rows = [
      for (final id in ids)
        (BigInt.one, recordFrame(BigInt.one, envelopeId: id, cardId: id)),
    ];
    expect(
      VersionedContentCodec.decodePagePrefix(
        _prefix(rows.sublist(0, 128)),
        ids: ids,
      ),
      hasLength(128),
    );
    expect(
      () => VersionedContentCodec.decodePagePrefix(_prefix(rows), ids: ids),
      throwsFormatException,
    );
  });

  test('exact u64 fields preserve the top bit and adjacent revisions', () {
    final top = BigInt.one << 63;
    final max = VersionedContentCodec.maxU64;
    final precise = BigInt.one << 53;
    for (final value in [
      precise - BigInt.one,
      precise,
      precise + BigInt.one,
      top - BigInt.one,
      top,
      top + BigInt.one,
      max - BigInt.one,
      max,
    ]) {
      if (kIsWeb && value.toSigned(64).abs() > BigInt.from(9007199254740991)) {
        expect(
          () => VersionedContentCodec.wireU64(value),
          throwsFormatException,
        );
      } else {
        expect(
          VersionedContentCodec.unsigned(VersionedContentCodec.wireU64(value)),
          value,
        );
      }
      final record = VersionedContentCodec.decodeRecord(
        recordFrame(value),
        id: 'card-1',
        outerRevision: value,
      );
      expect(record.revision, value);
      expect(record.formatVersion, 1);
    }
    final withAsset = VersionedContentCodec.decodeRecord(
      recordFrame(max - BigInt.one, assetBytes: max),
      id: 'card-1',
      outerRevision: max - BigInt.one,
    );
    expect(withAsset.assets.single.bytes, max);
    expect(
      () => VersionedContentCodec.wireU64(-BigInt.one),
      throwsFormatException,
    );
    expect(
      () => VersionedContentCodec.wireU64(max + BigInt.one),
      throwsFormatException,
    );
  });

  test('V2 keeps ambiguity, independent stage and migration provenance', () {
    final revision = (BigInt.one << 63) + BigInt.one;
    final record = VersionedContentCodec.decodeRecord(
      recordFrame(revision, formatVersion: 2),
      id: 'card-1',
      outerRevision: revision,
    );
    expect(record.projectedStage, '待整理');
    expect(record.tasks.map((task) => task.completion), [
      VersionedTaskCompletion.incomplete,
      VersionedTaskCompletion.legacyAmbiguous,
    ]);
    expect(
      [record.completeCount, record.incompleteCount, record.ambiguousCount],
      [0, 1, 1],
    );
    expect(record.origin!.sourceRevision, revision - BigInt.one);
    expect(record.origin!.originalProperties.last, 0xff);
    expect(
      () => record.origin!.originalProperties[0] = 0,
      throwsUnsupportedError,
    );
  });

  test('wrong digest, identity, revision, format and counts are rejected', () {
    final revision = BigInt.from(42);
    for (final bytes in [
      recordFrame(revision, badDigest: true),
      recordFrame(revision, envelopeId: 'other'),
      recordFrame(revision, formatVersion: 3),
      recordFrame(revision, formatVersion: 2, completeCount: 1),
    ]) {
      expect(
        () => VersionedContentCodec.decodeRecord(
          bytes,
          id: 'card-1',
          outerRevision: revision,
        ),
        throwsFormatException,
      );
    }
    expect(
      () => VersionedContentCodec.decodeRecord(
        recordFrame(revision),
        id: 'card-1',
        outerRevision: revision + BigInt.one,
      ),
      throwsFormatException,
    );
  });

  test(
    'plan and commit bind identity, operation, and exact unsigned source',
    () {
      final source = (BigInt.one << 63) + BigInt.from(17);
      final plan = VersionedContentCodec.decodePlan(
        planFrame(source),
        id: 'card-1',
        outerRevision: source,
      );
      expect(plan.sourceRevision, source);
      expect(plan.operation, 'migrate-card-1');
      expect(
        () => VersionedContentCodec.decodePlan(
          planFrame(source),
          id: 'other',
          outerRevision: source,
        ),
        throwsFormatException,
      );
      final receipt = VersionedContentCodec.decodeCommit(
        commitFrame(source),
        id: 'card-1',
        operation: 'edit-card-1',
        sourceRevision: source,
        outerRevision: source + BigInt.one,
      );
      expect(receipt.revision, source + BigInt.one);
      expect(
        () => VersionedContentCodec.decodeCommit(
          commitFrame(source, operation: 'different'),
          id: 'card-1',
          operation: 'edit-card-1',
          sourceRevision: source,
          outerRevision: source + BigInt.one,
        ),
        throwsFormatException,
      );
      expect(
        () => VersionedContentCodec.decodeCommit(
          commitFrame(source, reportedSource: source - BigInt.one),
          id: 'card-1',
          operation: 'edit-card-1',
          sourceRevision: source,
          outerRevision: source + BigInt.one,
        ),
        throwsFormatException,
      );
    },
  );

  test('unknown completion and trailing frame bytes are rejected', () {
    final revision = BigInt.from(42);
    expect(
      () => VersionedContentCodec.decodeRecord(
        recordFrame(revision, formatVersion: 2, ambiguousCompletion: 3),
        id: 'card-1',
        outerRevision: revision,
      ),
      throwsFormatException,
    );
    final trailing = Uint8List.fromList([...recordFrame(revision), 0]);
    expect(
      () => VersionedContentCodec.decodeRecord(
        trailing,
        id: 'card-1',
        outerRevision: revision,
      ),
      throwsFormatException,
    );
  });

  test('card edit rejects icon and color truncation before serialization', () {
    CardEditCommand edit(int icon, int color) => CardEditCommand.edit(
      CardEditFields(
        title: 'title',
        description: '',
        hypothesis: '',
        conclusion: '',
        icon: icon,
        color: color,
        assets: const [],
      ),
    );
    for (final value in [
      edit(-1, 0),
      edit(0x10000, 0),
      edit(0, -1),
      edit(0, 0x100000000),
    ]) {
      expect(
        () => VersionedContentCodec.encodeCardEdit(value),
        throwsFormatException,
      );
    }
    expect(
      VersionedContentCodec.encodeCardEdit(edit(0xffff, 0xffffffff)),
      isNotEmpty,
    );
  });

  test('task command encodes only canonical action fields', () {
    final command = TaskEditCommand.add('new-task', 'text');
    final bytes = VersionedContentCodec.encodeTaskEdit(command);
    final reader = MessageReader.deserialize(
      bytes,
    ).getRoot(wire.taskEditFactory);
    expect(reader.version, 1);
    expect(reader.digest, contract.content_apiDigest);
    expect(reader.action, wire.TaskAction.add);
    expect(reader.taskId, 'new-task');
    expect(reader.text, 'text');
    expect(reader.order, isNull);
  });
}
