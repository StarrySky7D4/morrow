import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/editor_draft_import_recovery_dialog.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_import.dart';
import 'package:morrow_studio/plugins/studio_storage.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'fixtures/editor_native_widget.dart';

final _host = Platform.environment['MORROW_WORKBENCH_HOST'];
final _package = Platform.environment['MORROW_WORKBENCH_PACKAGE'];
const _card = 'inactive-recovery-ui-card';
const _draft = 'inactive-recovery-ui-draft';
const _op = 'inactive-ui-abandon';
EditorDraftTextValue _text() => const EditorDraftTextValue(
  text: '',
  selectionBase: -1,
  selectionExtent: -1,
  affinity: 0,
  directional: false,
  composingStart: -1,
  composingEnd: -1,
);
void main() {
  testWidgets(
    'workspace recovery menu discovers discarded draft after reopen and cancels only on confirmation',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1180, 850);
      addTearDown(t.view.reset);
      Directory? directory;
      RustWorkbench? backend;
      RustStudioStorage? storage;
      final intent = EditorDraftImportAbandon(
        cardId: _card,
        draftId: _draft,
        importOperation: 'inactive-ui-import',
        operation: _op,
        currentGeneration: BigInt.one,
      );
      try {
        await t.runAsync(() async {
          directory = await Directory.systemTemp.createTemp(
            'morrow-import-recovery-ui-',
          );
          backend = await RustWorkbench.open(
            executable: _host!,
            package: _package!,
            directory: directory!,
          );
          await backend!.editorDrafts.save(
            EditorDraftWriteRequest(
              cardId: _card,
              draftId: _draft,
              operation: 'inactive-ui-draft',
              sourceKind: EditorDraftSourceKind.newCard,
              sourceRevision: BigInt.zero,
              expectedGeneration: BigInt.zero,
              predecessorOperation: '',
              predecessorDigest: [],
              values: EditorDraftValues(
                title: _text(),
                description: _text(),
                hypothesis: _text(),
                conclusion: _text(),
                todos: _text(),
                category: '',
                stage: '',
              ),
              assets: [],
            ),
          );
          final source = File('${directory!.path}/original.txt');
          const bytes = [65, 66, 67];
          await source.writeAsBytes(bytes);
          await backend!.editorDraftImports.complete(
            EditorDraftImportRequest(
              cardId: _card,
              draftId: _draft,
              operation: intent.importOperation,
              expectedGeneration: BigInt.one,
              name: 'Recovered attachment.txt',
              kind: 'file',
              bytes: BigInt.from(bytes.length),
              sha256: sha256.convert(bytes).bytes,
            ),
            selectedPath: source.path,
          );
          await source.delete();
          await backend!.editorDraftImports.prepareDecision(intent);
          await backend!.editorDrafts.discard(
            _card,
            _draft,
            BigInt.one,
            'inactive-ui-discard',
          );
          await backend!.close();
          backend = await RustWorkbench.open(
            executable: _host!,
            package: _package!,
            directory: directory!,
          );
          expect(await backend!.editorDrafts.list(), isEmpty);
          storage = await RustStudioStorage.open(backend!);
        });
        await t.pumpWidget(
          MorrowApp(
            storage: storage,
            workbench: backend,
            initialLocale: const Locale('en'),
          ),
        );
        await waitFor(
          t,
          () => find
              .byKey(const ValueKey('editor-recovery-open'))
              .evaluate()
              .isNotEmpty,
        );
        await tapNative(t, 'editor-recovery-open');
        expect(
          find.byKey(const ValueKey('editor-recovery-menu-edits')),
          findsOneWidget,
        );
        await tapNative(t, 'editor-recovery-menu-imports');
        await waitFor(
          t,
          () => find.text('Recovered attachment.txt').evaluate().isNotEmpty,
        );
        expect(find.byType(EditorDraftImportRecoveryDialog), findsOneWidget);
        expect(t.takeException(), isNull);
        Future<EditorDraftImportSnapshot> inspect() => native(
          t,
          () => backend!.editorDraftImports.inspectDecision(intent),
        );
        final first = await inspect();
        expect(
          first.decision!.status,
          EditorDraftImportDecisionStatus.conflict,
        );
        expect(first.decision!.decisionRevision, BigInt.one);
        // Dismissing the review does not cancel or replay any decision.
        Navigator.of(t.element(find.byType(EditorDraftImportRecoveryDialog)))
            .pop();
        await waitFor(
          t,
          () => find.byType(EditorDraftImportRecoveryDialog).evaluate().isEmpty,
        );
        expect(
          (await inspect()).decision!.status,
          EditorDraftImportDecisionStatus.conflict,
        );
        await tapNative(t, 'editor-recovery-open');
        await tapNative(t, 'editor-recovery-menu-imports');
        await waitFor(
          t,
          () => find.text('Recovered attachment.txt').evaluate().isNotEmpty,
        );
        final cancel = find.byKey(
          const ValueKey('draft-import-recovery-cancel-$_op'),
        );
        await tapNative(t, 'draft-import-recovery-cancel-$_op');
        expect(
          find.byKey(const ValueKey('draft-import-recovery-cancel-confirm')),
          findsOneWidget,
        );
        expect(
          (await inspect()).decision!.status,
          EditorDraftImportDecisionStatus.conflict,
        );
        await tapNative(t, 'draft-import-recovery-cancel-confirm');
        await waitFor(t, () => cancel.evaluate().isEmpty);
        final confirmed = await inspect();
        expect(
          confirmed.decision!.status,
          EditorDraftImportDecisionStatus.cancelled,
        );
        expect(confirmed.decision!.decisionRevision, BigInt.two);
        await expectLater(
          native(t, () => backend!.editorDraftImports.abandon(intent)),
          throwsA(isA<EditorDraftImportFailure>()),
        );
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox());
        if (backend != null) await native(t, () => backend!.close());
        if (directory != null) {
          await t.runAsync(() => directory!.delete(recursive: true));
        }
      }
    },
    skip: !Platform.isWindows || _host == null || _package == null,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
