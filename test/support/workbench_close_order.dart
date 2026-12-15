part of '../workbench_startup_quarantine_test.dart';

Map<String, dynamic> _normalRelease() => _terminal()
  ..remove('abnormal_resource_closure_prepared')
  ..['phase'] = 'Released'
  ..['owner_phase'] = 'Released'
  ..['normal_shutdown'] = true
  ..['child_exit_code'] = 0;

void _closeOrderTests() {
  for (final fault in [
    'none',
    'missing',
    'different owner',
    'nonzero exit',
    'truncated frame',
    'read error',
    'other write error',
  ]) {
    test('heartbeat pipe fails before final status, fault = $fault', () async {
      final control = _FlushControl(skipFlushes: 1);
      final f = _Fixture(
        qualification: false,
        transport: _MemoryProcess(flushControl: control),
      );
      var settled = false;
      unawaited(
        f.channel.exitCode.then<void>(
          (_) => settled = true,
          onError: (Object _) => settled = true,
        ),
      );
      try {
        f.emit(_state());
        await f.channel.closeInput();
        await control.entered.future.timeout(const Duration(seconds: 5));
        expect(f.commands.map((c) => c.kind), [3, 2]);
        if (fault == 'other write error') {
          control.fail();
        } else {
          control.gate.completeError(const SocketException('Pipe closed'));
        }
        await _tick();
        expect(f.channel.supportsPrivateControl, isFalse);
        await expectLater(
          f.channel.send(Uint8List.fromList([1])),
          throwsA(isA<WorkbenchSupervisionUnconfirmed>()),
        );
        f.process.exited.complete(fault == 'nonzero exit' ? 2 : 0);
        await f.process.err.close();
        await _tick();
        expect(settled, isFalse);
        if (fault != 'missing') {
          final state = _normalRelease();
          if (fault == 'different owner') state['generation'] = 2;
          f.emit(state);
        }
        if (fault == 'truncated frame') f.process.out.add([1, 0]);
        if (fault == 'read error') {
          f.process.out.addError(const SocketException('Lost stdout'));
        }
        await _tick();
        expect(settled, isFalse);
        await f.process.out.close();
        if (fault == 'none') {
          expect(await f.channel.exitCode, 0);
          expect(f.outputErrors, isEmpty);
          expect(f.channel.supervision.value?.released, isTrue);
        } else {
          await expectLater(
            f.channel.exitCode,
            throwsA(isA<WorkbenchSupervisionUnconfirmed>()),
          );
        }
        expect(f.commands.map((c) => c.kind), [3, 2]);
      } finally {
        control.succeed();
        await f.finish();
      }
    });
  }

  test(
    'a failed heartbeat before the ordered close cannot authorize release',
    () async {
      final control = _FlushControl();
      final f = _Fixture(
        qualification: false,
        transport: _MemoryProcess(flushControl: control),
      );
      try {
        f.emit(_state());
        await control.entered.future.timeout(const Duration(seconds: 5));
        final closing = f.channel.closeInput();
        final failed = expectLater(
          closing,
          throwsA(isA<WorkbenchSupervisionUnconfirmed>()),
        );
        control.gate.completeError(const SocketException('Lost while running'));
        await failed;
        await _tick();
        f.emit(_normalRelease());
        await f.finish(code: 0);
        await expectLater(
          f.channel.exitCode,
          throwsA(isA<WorkbenchSupervisionUnconfirmed>()),
        );
        expect(f.commands.map((c) => c.kind), [2]);
        expect(f.outputErrors, isNotEmpty);
      } finally {
        control.succeed();
        await f.finish();
      }
    },
  );

  for (final released in [true, false]) {
    test(
      'late heartbeat pipe closure with release proof = $released',
      () async {
        // Deliver the orderly-close command, then hold the following heartbeat.
        final control = _FlushControl(skipFlushes: 1);
        final f = _Fixture(
          qualification: false,
          transport: _MemoryProcess(flushControl: control),
        );
        try {
          f.emit(_state());
          await f.channel.closeInput();
          await control.entered.future.timeout(const Duration(seconds: 5));
          expect(f.commands.map((command) => command.kind), [3, 2]);
          if (released) {
            f.emit(_normalRelease());
          }
          await f.process.out.close();
          await f.process.err.close();
          control.gate.completeError(const SocketException('Pipe is closing'));
          await _tick();
          f.process.exited.complete(0);
          if (released) {
            expect(await f.channel.exitCode, 0);
          } else {
            await expectLater(
              f.channel.exitCode,
              throwsA(isA<WorkbenchSupervisionUnconfirmed>()),
            );
          }
        } finally {
          control.succeed();
          await f.finish(code: 0);
        }
      },
    );
  }
}
