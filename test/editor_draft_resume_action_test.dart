import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/main.dart' show NewIdeaDialog;
import 'package:morrow_studio/plugins/editor_draft.dart';
import 'package:morrow_studio/plugins/editor_draft_resume.dart';
import 'package:morrow_studio/plugins/editor_draft_review.dart';

const _empty = EditorDraftTextValue(
  text: '',
  selectionBase: 0,
  selectionExtent: 0,
  affinity: 1,
  directional: false,
  composingStart: -1,
  composingEnd: -1,
);

EditorDraftWriteRequest _request(
  String draft,
  String save,
  String commit, {
  String card = 'card',
  String category = '灵感',
  String stage = '待整理',
}) => EditorDraftWriteRequest(
  cardId: card,
  draftId: draft,
  operation: save,
  commitOperation: commit,
  expectedGeneration: BigInt.zero,
  sourceRevision: BigInt.one,
  predecessorOperation: '',
  predecessorDigest: const [],
  values: EditorDraftValues(
    title: _empty,
    description: _empty,
    hypothesis: _empty,
    conclusion: _empty,
    todos: _empty,
    category: category,
    stage: stage,
  ),
  assets: const [],
);

final _review = _saved('灵感', '待整理');

EditorDraftReview _saved(String category, String stage) => EditorDraftReview(
  record: EditorDraftRecord(
    request: _request(
      'parent',
      'save',
      'business',
      category: category,
      stage: stage,
    ),
    generation: BigInt.one,
    currentGeneration: BigInt.one,
    active: true,
    currentActive: true,
    repeated: false,
    sourceFormat: 2,
    sourceRevision: BigInt.one,
    sourceSha256: List.filled(32, 1),
    predecessorRevision: BigInt.zero,
    predecessorSha256: const [],
    requestSha256: List.filled(32, 2),
    assets: const [],
  ),
  views: const [],
);

EditorDraftResumeRequest _proposal({
  String card = 'card',
  String parent = 'parent',
  String save = 'save',
  String business = 'business',
  int generation = 1,
  List<int>? digest,
}) => EditorDraftResumeRequest(
  request: _request('child', 'business', 'next', card: card),
  resumeLink: EditorDraftResumeLink(
    parentDraftId: parent,
    parentGeneration: BigInt.from(generation),
    parentSaveOperation: save,
    parentRequestSha256: digest ?? List.filled(32, 2),
    parentBusinessOperation: business,
    retirementOperation: 'retire',
  ),
);

void main() {
  test('a later task revision blocks fresh capture but allows the dispatched inspection', () async {
    expect(_review.mayStartResume(BigInt.two), isFalse);
    final pending = _proposal();
    final inspected = StateError('original successor still unconfirmed');
    var calls = 0;
    final action = pendingDraftResumeAction(
      _review,
      pending: () => pending,
      inspect: () async {
        calls++;
        throw inspected;
      },
    )!;
    expect(action.inspectOnly, isTrue);
    expect(calls, 0);
    await expectLater(action.run(), throwsA(same(inspected)));
    expect(calls, 1);
  });

  test(
    'missing dispatch or a changed parent identity cannot offer inspection',
    () {
      for (final pending in [
        null,
        _proposal(card: 'other-card'),
        _proposal(parent: 'other'),
        _proposal(generation: 2),
        _proposal(save: 'other-save'),
        _proposal(business: 'other-operation'),
        _proposal(digest: List.filled(32, 2)..last = 3),
      ]) {
        expect(
          pendingDraftResumeAction(
            _review,
            pending: () => pending,
            inspect: () => fail('unexpected inspection'),
          ),
          isNull,
        );
      }
    },
  );

  test(
    'an already displayed action cannot inspect an adopted or replaced attempt',
    () async {
      for (final replacement in [null, _proposal()]) {
        EditorDraftResumeRequest? pending = _proposal();
        final action = pendingDraftResumeAction(
          _review,
          pending: () => pending,
          inspect: () => fail('stale callback must not run'),
        )!;
        pending = replacement;
        await expectLater(action.run(), throwsStateError);
      }
    },
  );

  testWidgets('draft review shows editor labels and preserves raw metadata', (
    tester,
  ) async {
    for (final (category, stage) in [
      ('灵感', '待整理'),
      ('进行中', '推进中'),
      ('实验', '待验证'),
      ('Custom folder', 'Unlisted stage'),
    ]) {
      final review = _saved(category, stage);
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Scaffold(
              body: NewIdeaDialog(key: ObjectKey(review), savedDraft: review),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
          tester.element(find.byType(NewIdeaDialog)),
        )!;
        final (folder, status) = switch (category) {
          '灵感' => (l.mainPageInbox, l.mainStageUnsorted),
          '进行中' => (l.mainPageProjects, l.mainStageActive),
          '实验' => (l.mainPageLaboratory, l.mainStageUnverified),
          _ => (category, stage),
        };
        expect(
          find.text(
            '${l.mainCategoryPrompt}: $folder\n${l.mainTaskStagePrompt}: $status',
          ),
          findsOneWidget,
        );
        final values = review.record.request.values;
        expect((values.category, values.stage), (category, stage));
        expect(find.byKey(const ValueKey('idea-save')), findsNothing);
      }
    }
  });

  testWidgets('an inspection offers review and keeps business save hidden', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: NewIdeaDialog(
            savedDraft: _review,
            canResumeSavedDraft: true,
            inspectSavedDraftResume: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('idea-resume-live-draft'));
    final strings = AppLocalizations.of(tester.element(button))!;
    expect(
      find.descendant(
        of: button,
        matching: find.text(strings.mainDraftHandoffRecoveryInspect),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('idea-save')), findsNothing);
    expect(find.byType(TextField).evaluate().isNotEmpty, isTrue);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('idea-title')))
          .readOnly,
      isTrue,
    );
  });
}
