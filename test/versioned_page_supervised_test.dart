import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_backend.dart';
import 'package:morrow_studio/plugins/workbench_channel_supervised.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

void main() {
  final env = Platform.environment;
  final root = env['MORROW_PAGE_SCAN_EVIDENCE'];
  final host = env['MORROW_WORKBENCH_HOST'];
  final supervisor = env['MORROW_WORKBENCH_SUPERVISOR'];
  final package = env['MORROW_WORKBENCH_PACKAGE'];
  test(
    'supervised workspace reopens mixed records across oversized and partial pages',
    () async {
      // Keep the synthetic library for inspection, never reuse an old run.
      final directory = await Directory(root!).createTemp('scan-');
      Future<RustWorkbench> open() => RustWorkbench.open(
        directory: directory,
        executable: host!,
        supervisorExecutable: supervisor!,
        package: package!,
      );
      Future<void> close(RustWorkbench owner) async {
        final channel = owner.channel as SupervisedWorkbenchChannel;
        await owner.close();
        expect(await owner.process.exitCode, 0);
        expect(channel.supervision.value?.released, isTrue);
      }

      String id(int i) => 'page-${i.toString().padLeft(3, '0')}';
      String body(int i) => 'record-$i ${'x' * (i < 64 ? 2304 : 12)}';
      final writer = await open();
      try {
        for (var i = 0; i < 129; i++) {
          await writer.apply(
            PluginAction.create,
            Idea(
              'Card ${id(i)}',
              body(i),
              '进行中',
              Idea.icons.first,
              const Color(0xff8866aa),
              id: id(i),
              stage: '计划中',
              todos: const ['one', 'two'],
              completed: const {'one'},
            ),
          );
        }
        for (final i in [1, 100, 128]) {
          final plan = await writer.versionedContent.planMigration(id(i));
          await writer.versionedContent.migrate(plan);
        }
      } finally {
        await close(writer);
      }
      final reader = await open();
      try {
        final content = reader.versionedContent as NativeVersionedContent;
        expect(content.debugDecodedPageRecords, 0);
        final storage = await RustStudioStorage.open(reader);
        final inline = content.debugDecodedPageRecords;
        if (env['MORROW_PAGE_SCAN_LEGACY'] == '1') {
          expect(inline, 0);
        } else {
          // The first page exceeds 128 KiB. Check both the prefix and the
          // individual suffix instead of accepting an ID-only response.
          expect(inline, inInclusiveRange(2, 128));
        }
        final ideas = (storage.read()['workspaceIdeas'] as List).cast<Idea>();
        expect(ideas.map((row) => row.id), List.generate(129, id).reversed);
        for (var i = 0; i < 129; i++) {
          final row = ideas[128 - i];
          expect(row.description, body(i));
          expect(row.title, 'Card ${id(i)}');
          expect(
            row.versioned?.formatVersion,
            [1, 100, 128].contains(i) ? 2 : null,
          );
        }
        // The public ID-only page remains available after the workspace scan.
        final first = await reader.versionedContent.page(limit: 1);
        expect(first.ids, [id(0)]);
        expect(content.debugDecodedPageRecords, inline);
      } finally {
        await close(reader);
      }
    },
    skip:
        !Platform.isWindows ||
        root == null ||
        host == null ||
        supervisor == null ||
        package == null,
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
