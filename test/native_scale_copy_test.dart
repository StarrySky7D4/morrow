import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'support/native_scale_fixture.dart';

void main() {
  final env = Platform.environment;
  test(
    'Measure four supervised queries on a new closed-fixture copy',
    () async {
      final fixture = NativeScaleFixture.fromEnvironment({
        ...env,
        'MORROW_SCALE_PARENT': env['MORROW_C10_COPY_OUTPUT']!,
        'MORROW_SCALE_CARDS': env['MORROW_C10_COPY_CARDS']!,
        'MORROW_SCALE_MIGRATIONS': '0',
      });
      final result = await fixture.runPreparedCopy(
        (library) => RustWorkbench.open(
          executable: fixture.executable,
          package: fixture.package,
          supervisorExecutable: fixture.supervisor,
          directory: library,
        ),
        ticket: env['MORROW_C10_COPY_TICKET']!,
      );
      expect(result['queries_passed'], isTrue, reason: 'Inspect scale.json');
    },
    skip: env.containsKey('MORROW_C10_COPY_TICKET')
        ? false
        : 'Run tool/profile_scale_queries.py on a closed synthetic fixture.',
    timeout: const Timeout(Duration(hours: 1)),
  );
}
