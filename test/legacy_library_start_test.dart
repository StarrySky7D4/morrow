import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/plugins/legacy_library_location.dart';
import 'package:morrow_studio/plugins/workbench_recovery.dart';

void main() {
  test(
    'legacy folder selection leaves the prior owner and its files intact',
    () async {
      final fixtures = await Directory.systemTemp.createTemp(
        'morrow-legacy-start-',
      );
      addTearDown(() => fixtures.delete(recursive: true));
      final original = await Directory('${fixtures.path}/old').create();
      final marker = File('${original.path}/.morrow-supervision-v1');
      final ledger = File('${original.path}/workbench-supervisor.sqlite');
      final nested = await Directory('${original.path}/recovered').create();
      final chosen = await Directory('${fixtures.path}/chosen').create();
      await marker.writeAsString('v1');
      await ledger.writeAsString('original receipt');
      expect(await hasLegacySupervisor(original), isTrue);
      expect(await hasLegacySupervisor(chosen), isFalse);
      for (final folder in [original, fixtures, nested]) {
        expect(
          await checkLibraryFolder(original, folder),
          LibraryFolderProblem.original,
        );
      }
      expect(await checkLibraryFolder(original, chosen), isNull);
      await File('${chosen.path}/personal.txt').writeAsString('keep');
      expect(
        await checkLibraryFolder(original, chosen),
        LibraryFolderProblem.unrelated,
      );
      await File('${chosen.path}/workbench.db').create();
      expect(
        await checkLibraryFolder(original, chosen),
        LibraryFolderProblem.unrelated,
      );
      await File('${chosen.path}/workbench.db.audit-key').create();
      expect(await checkLibraryFolder(original, chosen), isNull);
      await File('${chosen.path}/MIGRATION_INCOMPLETE.txt').create();
      expect(
        await checkLibraryFolder(original, chosen),
        LibraryFolderProblem.incomplete,
      );
      await File('${chosen.path}/.morrow-supervision-v1').create();
      expect(
        await checkLibraryFolder(original, chosen),
        LibraryFolderProblem.legacy,
      );
      expect(await marker.readAsString(), 'v1');
      expect(await ledger.readAsString(), 'original receipt');
      expect(await original.list().length, 3);
    },
  );

  testWidgets(
    'legacy startup offers a usable chooser after rejection or cancellation',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        WorkbenchRecovery(
          locale: const Locale('zh'),
          onChooseLibrary: () async =>
              ++calls == 1 ? LibraryFolderProblem.original : null,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('选择工作台卡库'), findsOneWidget);
      expect(find.text('重试打开'), findsNothing);
      expect(
        find.byKey(const ValueKey('preview-owner-recovery')),
        findsNothing,
      );
      final choose = find.text('选择卡库文件夹');
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.textContaining('旧卡库目录以外'), findsOneWidget);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.textContaining('旧卡库目录以外'), findsNothing);
      expect(choose, findsOneWidget);
      expect(calls, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
