import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/plugins/plugin_library.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'external_plugin_native_test.dart'
    show entireCatalog, removeTestDirectory;
import 'plugin_tools_native_test.dart' show pumpHost;

void main() {
  final host = Platform.environment['MORROW_WORKBENCH_HOST'];
  final supervisor = Platform.environment['MORROW_WORKBENCH_SUPERVISOR'];
  final builtin = Platform.environment['MORROW_WORKBENCH_PACKAGE'];
  testWidgets(
    'a missing installed file cannot prevent explicit disable and removal',
    (tester) async {
      Directory? directory;
      RustWorkbench? backend;
      late PluginLibraryEntry active;
      late File installed;
      late File preserved;
      late BigInt before;

      Future<void> settled() async {
        await pumpHost(
          tester,
          () => find.byType(LinearProgressIndicator).evaluate().isEmpty,
        );
        await tester.pumpAndSettle();
      }

      Future<void> click(String key) async {
        final target = find.byKey(ValueKey(key));
        expect(target, findsOneWidget);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pump();
        await settled();
      }

      try {
        await tester.runAsync(() async {
          final root = await Directory.systemTemp.createTemp(
            'morrow-external-recovery-',
          );
          directory = root;
          final owner = await RustWorkbench.open(
            executable: host!,
            supervisorExecutable: supervisor!,
            package: builtin!,
            directory: root,
            managed: true,
          );
          backend = owner;
          final fixture = File('sdk/compat/guest-v1-rc1/rust-task.mplugin')
              .absolute;
          final preview = await owner.inspectPlugin(fixture.path);
          final entry = preview.entries.single;
          expect(entry.declared, isNotEmpty);
          await owner.importPlugin(
            fixture.path,
            entry.digest,
            preview.revision,
          );
          final imported = await entireCatalog(owner);
          await owner.configureExternal(
            entry,
            imported.revision,
            entry.declared,
            true,
          );
          final enabled = await entireCatalog(owner);
          active = enabled.entries.singleWhere((e) => e.id == entry.id);
          expect(active.enabled && active.available, isTrue);
          expect(active.approved, unorderedEquals(entry.declared));
          before = enabled.revision;

          // Only move the installed copy inside this test's fresh profile.
          final digest = sha256.convert(await fixture.readAsBytes());
          expect(active.digest, digest.bytes);
          installed = File(
            '${root.path}/plugin-manager/packages/$digest.morrowplugin',
          );
          expect(sha256.convert(await installed.readAsBytes()), digest);
          preserved = await installed.rename('${root.path}/held.morrowplugin');
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PluginLibrary(
                  backend: backend!,
                  onChanged: () {},
                  ink: Colors.black,
                  muted: Colors.grey,
                  line: Colors.grey,
                  radius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
        );
        await settled();
        final id = active.id;
        await click('plugin-entry-$id');
        final enable = find.byKey(ValueKey('plugin-approve-$id'));
        expect(tester.widget<OutlinedButton>(enable).onPressed, isNull);
        await click('plugin-disable-$id');
        await tester.runAsync(() async {
          final page = await entireCatalog(backend!);
          final disabled = page.entries.singleWhere((e) => e.id == id);
          expect(page.revision, greaterThan(before));
          expect(disabled.enabled, isFalse);
          expect(disabled.available, isFalse);
          expect(disabled.digest, active.digest);
          expect(disabled.approved, unorderedEquals(active.approved));
        });
        expect(tester.widget<OutlinedButton>(enable).onPressed, isNull);
        expect(find.byKey(ValueKey('plugin-disable-$id')), findsNothing);
        await click('plugin-remove-$id');
        expect(find.byKey(ValueKey('plugin-entry-$id')), findsNothing);
        await tester.runAsync(() async {
          final page = await entireCatalog(backend!);
          expect(page.entries.single.builtin, isTrue);
          expect((await backend!.pluginState()).writable, isTrue);
          expect(await installed.exists(), isFalse);
          expect(
            sha256.convert(await preserved.readAsBytes()).bytes,
            active.digest,
          );
        });
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          final owner = backend;
          if (owner != null) {
            await owner.close();
            expect(await owner.process.exitCode, 0);
          }
          if (directory != null) await removeTestDirectory(directory!);
        });
      }
    },
    skip:
        !Platform.isWindows ||
        host == null ||
        supervisor == null ||
        builtin == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
