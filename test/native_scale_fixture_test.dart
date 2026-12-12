import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'support/native_scale_fixture.dart';

void main() {
  final env = Platform.environment;
  test(
    'Create and retain an isolated native card library and measure queries',
    () async {
      final fixture = NativeScaleFixture.fromEnvironment(env);
      final result = await fixture.run(
        (library) => RustWorkbench.open(
          executable: fixture.executable,
          package: fixture.package,
          supervisorExecutable: fixture.supervisor,
          directory: library,
        ),
        onCreated: (root) => stdout.writeln('C10 output: ${root.path}'),
      );
      expect(
        result['queries_passed'],
        isTrue,
        reason: 'Inspect scale.json for failed or incomplete queries. The library is retained.',
      );
    },
    skip: env.keys.any((key) => key.startsWith('MORROW_SCALE_')) ? false : 'Set MORROW_SCALE_PARENT and MORROW_SCALE_CARDS to create a new fixture.',
    timeout: const Timeout(Duration(hours: 12)),
  );
}
