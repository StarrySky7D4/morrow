import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'support/startup_native_profile.dart';

void main() {
  final env = Platform.environment;
  test(
    'Measure isolated native startup phases',
    () async {
      final request = NativeStartupProfile.fromEnvironment(env);
      await request.run(
        () => RustWorkbench.open(
          executable: request.executable,
          package: request.package,
          directory: request.library,
          supervisorExecutable: request.supervisor,
        ),
      );
    },
    skip: NativeStartupProfile.requested(env) ? false : 'Set MORROW_STARTUP_LIBRARY and MORROW_STARTUP_OUTPUT to profile an isolated copy.',
    timeout: const Timeout(Duration(minutes: 30)),
  );
}
