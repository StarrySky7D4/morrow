import 'dart:async';
import 'dart:typed_data';

import 'package:capnproto_dart/capnproto_dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/generated/host.capnp.dart' as host;
import 'package:morrow_studio/plugins/generated/content_api.capnp.dart'
    as content;
import 'package:morrow_studio/plugins/generated/identity.dart' as contract;
import 'package:morrow_studio/plugins/versioned_idea_view.dart';
import 'package:morrow_studio/plugins/workbench_channel.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

// A protocol peer independent of native process APIs. Fragmentation and exact
// revision checks run unchanged in the VM and actual Chrome.
final class Peer implements WorkbenchChannel {
  final frames = StreamController<List<int>>();
  final logs = StreamController<List<int>>();
  final exited = Completer<int>();
  BigInt revision = BigInt.parse('9007199254740993');
  BigInt? configured;
  int reads = 0, closes = 0;
  bool failSend = false;
  bool includeCard = false, deleted = false;
  void Function(content.CardBuilder)? configureCard;
  final actions = <host.Action>[];
  final chunks = <Uint8List>[];
  void Function(Uint8List)? onReply;

  void deliver(Uint8List chunk) {
    chunks.add(chunk);
    frames.add(chunk);
  }

  @override
  Stream<List<int>> get output => frames.stream;
  @override
  Stream<List<int>> get diagnostics => logs.stream;
  @override
  Future<int> get exitCode => exited.future;
  @override
  Future<void> send(Uint8List bytes) async {
    final request = MessageReader.deserialize(bytes)
        .getRoot(host.requestFactory);
    actions.add(request.action!);
    if (failSend) throw StateError('send outcome unknown');
    final message = MessageBuilder();
    final reply = message.initRoot(host.responseFactory);
    reply.version = 1;
    reply.digest = Uint8List.fromList(contract.hostDigest);
    switch (request.action) {
      case host.Action.pageVersioned:
        if (includeCard) reply.initIds(1)[0] = 'card';
        break;
      case host.Action.readVersioned:
        reads++;
        reply.revisionBigInt = revision;
        final inner = MessageBuilder();
        final envelope = inner.initRoot(content.envelopeFactory);
        envelope.version = 1;
        envelope.digest = Uint8List.fromList(contract.content_apiDigest);
        envelope.kind = content.EnvelopeKind.record;
        envelope.id = 'card';
        envelope.operation = '';
        envelope.revisionBigInt = revision;
        envelope.sourceRevisionBigInt = revision;
        final card = envelope.initRecord();
        card.id = 'card';
        card.title = '本地';
        card.formatVersion = 1;
        card.revisionBigInt = revision;
        card.description = '';
        card.category = '灵感';
        card.stage = '待整理';
        card.hypothesis = '';
        card.conclusion = '';
        card.projectedStage = '待整理';
        if (deleted) {
          card.deleted = true;
          card.deletedAtBigInt = BigInt.one;
        }
        configureCard?.call(card);
        reply.payload = inner.serialize();
      case host.Action.pluginState:
        reply.revisionBigInt = revision;
        reply.sha256 = Uint8List(32);
      case host.Action.pluginConfigure:
        configured = request.revisionBigInt;
        reply.revisionBigInt = request.revisionBigInt + BigInt.one;
        reply.sha256 = Uint8List(32);
      default:
        throw StateError('Unexpected action ${request.action}');
    }
    final body = message.serialize();
    final frame = Uint8List(body.length + 4);
    ByteData.sublistView(frame).setUint32(0, body.length, Endian.little);
    frame.setRange(4, frame.length, body);
    if (onReply case final sendReply?) {
      sendReply(frame);
      return;
    }
    // Splits the length header as well as the body across distinct deliveries.
    for (final bounds in [(0, 2), (2, 9), (9, frame.length)]) {
      deliver(frame.sublist(bounds.$1, bounds.$2));
    }
  }

  @override
  Future<void> closeInput() async {
    if (exited.isCompleted) return;
    closes++;
    exited.complete(0);
    unawaited(logs.close());
    unawaited(frames.close());
  }
}

void main() {
  test('split headers, whole replies and split bodies release input', () async {
    final peer = Peer();
    final owner = await RustWorkbench.connect(peer);
    try {
      peer.onReply = peer.deliver;
      expect((await owner.pluginState()).revision, peer.revision);
      peer.onReply = (frame) {
        peer.deliver(Uint8List.sublistView(frame, 0, 4));
        peer.deliver(Uint8List.sublistView(frame, 4, 5));
        peer.deliver(Uint8List.sublistView(frame, 5));
      };
      final record = await owner.versionedContent.read('card');
      expect(record.revision, peer.revision);
      expect(peer.chunks, hasLength(7));
      expect(peer.chunks, everyElement(everyElement(0)));
    } finally {
      await owner.close();
    }
  });

  void rejectReply(
    String name,
    void Function(Peer, Uint8List) deliver, {
    Matcher? error,
  }) {
    test('$name fences the channel without replay', () async {
      final peer = Peer();
      final owner = await RustWorkbench.connect(peer);
      peer.onReply = (frame) => deliver(peer, frame);
      try {
        for (var i = 0; i < 2; i++) {
          await expectLater(
            owner.versionedContent.read('card'),
            error ?? throwsFormatException,
          );
        }
        expect(owner.knownContentRevision('card'), isNull);
        expect(peer.actions, [
          host.Action.pageVersioned,
          host.Action.readVersioned,
        ]);
        expect(peer.chunks, everyElement(everyElement(0)));
      } finally {
        await owner.close();
      }
      expect(peer.closes, 1);
    });
  }

  rejectReply('trailing data', (peer, frame) {
    peer.deliver(Uint8List.fromList([...frame, 1]));
  });
  rejectReply('oversized length', (peer, _) {
    // 256 KiB + 1, split before the high bytes.
    peer.deliver(Uint8List.fromList([1, 0]));
    peer.deliver(Uint8List.fromList([4, 0]));
  });
  rejectReply('zero length', (peer, _) => peer.deliver(Uint8List(4)));
  rejectReply('mid-body EOF', (peer, frame) {
    peer.deliver(frame.sublist(0, frame.length - 1));
    unawaited(peer.closeInput());
  }, error: throwsStateError);

  for (final partial in [true, false]) {
    final label = partial ? 'header byte' : 'frame';
    test('unsolicited $label fences before the next send', () async {
      final peer = Peer();
      late Uint8List extra;
      peer.onReply = (frame) {
        extra = partial ? Uint8List.fromList([1]) : frame.sublist(0);
        peer.deliver(frame);
      };
      final owner = await RustWorkbench.connect(peer);
      try {
        peer.deliver(extra);
        // Drain the idle output delivery before scheduling the next request.
        await Future<void>.delayed(Duration.zero);
        await expectLater(owner.pluginState(), throwsFormatException);
        expect(peer.actions, [host.Action.pageVersioned]);
        expect(peer.chunks, everyElement(everyElement(0)));
      } finally {
        await owner.close();
      }
    });
  }

  test('workspace retains legacy labels and switches to TaskIds', () async {
    final peer = Peer();
    final owner = await RustWorkbench.connect(peer);
    try {
      peer.includeCard = true;
      peer.configureCard = (card) {
        final todos = card.initTodos(3);
        todos[0] = todos[1] = 'same';
        todos[2] = 'pending';
        card.initCompleted(1)[0] = 'same';
        card.completeCount = 2;
        card.incompleteCount = 1;
      };
      final legacy = (await owner.loadWorkspaceContent()).single;
      expect(legacy.contentRevision, peer.revision);
      expect(legacy.versioned, isNull);
      expect(legacy.todos, ['same', 'same', 'pending']);
      expect(legacy.completed, {'same'});
      expect(legacy.legacyCompletedCount, 2);
      legacy.completed.add('pending');
      expect(legacy.legacyAllComplete, isTrue);
      legacy.attachments.clear();

      peer.revision += BigInt.one;
      peer.configureCard = (card) {
        card.formatVersion = 2;
        final task = card.initTasks(1)[0];
        task.id = 'new-id';
        task.text = 'same';
        task.completion = 2;
        card.ambiguousCount = 1;
      };
      final modern = (await owner.loadWorkspaceContent()).single;
      expect(modern.contentRevision, peer.revision);
      expect(modern.todos, isEmpty);
      expect(modern.completed, isEmpty);
      final task = modern.versioned!.tasks.single as IdentifiedIdeaTaskView;
      expect(task.taskId, 'new-id');
      expect(task.needsExplicitDecision, isTrue);
      expect(modern.attachments, isNot(same(legacy.attachments)));
      modern.attachments.clear();
      expect(peer.reads, 2);
    } finally {
      await owner.close();
    }
  });

  test(
    'workspace rejects invalid assets before export in both formats',
    () async {
      final peer = Peer();
      final owner = await RustWorkbench.connect(peer);
      try {
        peer.includeCard = true;
        for (final format in [1, 2]) {
          peer.revision += BigInt.one;
          peer.configureCard = (card) {
            card.formatVersion = format;
            final asset = card.initAssets(1)[0];
            asset.id = 'asset';
            asset.name = '';
            asset.kind = 'file';
          };
          await expectLater(
            owner.loadWorkspaceContent(),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                'Invalid versioned card asset',
              ),
            ),
          );
        }
        expect(peer.reads, 2);
        expect(peer.actions, isNot(contains(host.Action.exportFile)));
      } finally {
        await owner.close();
      }
    },
  );

  test(
    'stable workspace revisions publish once and preserve tombstones',
    () async {
      final peer = Peer();
      final owner = await RustWorkbench.connect(peer);
      try {
        peer.includeCard = true;
        final rows = await owner.loadWorkspaceContent();
        expect(rows.single.id, 'card');
        expect(rows.single.contentRevision, peer.revision);
        expect(() => rows.clear(), throwsUnsupportedError);
        expect(peer.reads, 1);
        peer.revision += BigInt.one;
        peer.deleted = true;
        expect(await owner.loadWorkspaceContent(), isEmpty);
        expect(owner.knownContentRevision('card'), peer.revision);
        expect(owner.knownContentDeleted('card'), isTrue);
        expect(peer.reads, 2);
      } finally {
        await owner.close();
      }
      expect(peer.closes, 1);
    },
  );

  test(
    'shared controller keeps exact revisions and never publishes an older read',
    () async {
      final peer = Peer();
      final owner = await RustWorkbench.connect(peer);
      try {
        final first = await owner.versionedContent.read('card');
        expect(first.revision, BigInt.parse('9007199254740993'));
        peer.revision = (BigInt.one << 64) - BigInt.from(2);
        final second = await owner.versionedContent.read('card');
        expect(owner.knownContentRevision('card'), second.revision);
        peer.revision -= BigInt.one;
        final before = peer.reads;
        await expectLater(
          owner.versionedContent.read('card'),
          throwsStateError,
        );
        expect(peer.reads - before, 3);
        expect(owner.knownContentRevision('card'), second.revision);
        peer.revision = BigInt.parse('9007199254740993');
        final state = await owner.pluginState();
        final updated = await owner.configurePlugin(state, true);
        expect(peer.configured, state.revision);
        expect(updated.revision, state.revision + BigInt.one);
      } finally {
        await owner.close();
      }
      expect(await peer.exitCode, 0);
      expect(peer.closes, 1);
    },
  );
  test(
    'uncertain send fences the channel without automatically replaying it',
    () async {
      final peer = Peer();
      final owner = await RustWorkbench.connect(peer);
      peer.failSend = true;
      await expectLater(owner.versionedContent.read('card'), throwsStateError);
      await owner.close();
      expect(peer.actions, [
        host.Action.pageVersioned,
        host.Action.readVersioned,
      ]);
      expect(peer.closes, 1);
      await expectLater(owner.versionedContent.read('card'), throwsStateError);
      expect(peer.actions.length, 2);
    },
  );
}
