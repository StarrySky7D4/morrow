import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> waitFor(WidgetTester t, bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 45));
  while (DateTime.now().isBefore(deadline)) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 50));
    final error = t.takeException();
    if (error != null) throw error;
    if (ready()) return;
  }
  expect(ready(), isTrue, reason: 'Native editor recovery UI did not settle');
}

/// Await host I/O here and run Flutter assertions after this future completes.
Future<T> native<T>(WidgetTester t, Future<T> Function() action) async {
  late T value;
  // Host work queued by a widget may await microtasks in Flutter's fake zone.
  // Keep pumping that zone while real process I/O progresses, instead of
  // waiting inside runAsync on work whose predecessor cannot advance.
  var done = false;
  Object? failure;
  StackTrace? stack;
  unawaited(
    Future.sync(action).then<void>(
      (result) {
        value = result;
        done = true;
      },
      onError: (Object error, StackTrace trace) {
        failure = error;
        stack = trace;
        done = true;
      },
    ),
  );
  await waitFor(t, () => done);
  if (failure != null) Error.throwWithStackTrace(failure!, stack!);
  return value;
}

Future<void> tapNative(WidgetTester t, String key) async {
  final target = find.byKey(ValueKey(key));
  // A retained detail can be visible while read-only refresh still owns the
  // coordinator. Click only when the real button is enabled, not after a fixed
  // sleep that varies with host startup and parallel test load.
  await waitFor(t, () {
    if (target.evaluate().length != 1) return false;
    final widget = t.widget(target);
    return widget is! ButtonStyleButton || widget.onPressed != null;
  });
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pump();
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pump(const Duration(milliseconds: 500));
}
