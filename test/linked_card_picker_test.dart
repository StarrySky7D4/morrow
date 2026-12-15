import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/main.dart';
import 'package:morrow_studio/storage.dart';
import 'package:morrow_studio/ui/countdown_widget_card.dart';
import 'package:morrow_studio/ui/linked_card_picker.dart';
import 'package:morrow_studio/ui/schedule_calendar_panel.dart'
    show WorkbenchScheduleCard;
import 'package:morrow_studio/ui/timer_widget_card.dart';
import 'package:morrow_studio/widgets_suite/countdown_store.dart';
import 'package:morrow_studio/widgets_suite/timer_controller.dart';

const _palette = Palette(StudioTheme.white, GlassMode.frosted);
const _timer = ValueKey('timer-card-picker');
const _input = ValueKey('linked-card-search');

ScheduleCardOption _card(int i) => ScheduleCardOption(
  id: 'ref-$i',
  title: i >= 99998 ? '同名卡片' : 'Idea $i',
  categoryLabel: i >= 99998 ? '实验' : 'Project',
  icon: Icons.note,
  color: Colors.blue,
);

// Count item reads instead of depending on the test machine's frame rate.
class _Cards extends ListBase<ScheduleCardOption> {
  @override
  final int length;
  int reads = 0;
  _Cards(this.length);
  @override
  ScheduleCardOption operator [](int index) {
    RangeError.checkValidIndex(index, this);
    reads++;
    return _card(index);
  }

  @override
  set length(int value) => throw UnsupportedError('fixed');
  @override
  void operator []=(int index, ScheduleCardOption value) =>
      throw UnsupportedError('fixed');
}

Widget _host(Widget body) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: L10n.supportedLocales,
  localizationsDelegates: const [
    L10n.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: Scaffold(
    body: SingleChildScrollView(child: SizedBox(width: 350, child: body)),
  ),
);

Future<void> _open(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  test('agenda collects only linked cards and stops once all are found', () {
    final list = _Cards(100000);
    expect(linkedCardDetails(list, [null, null]), isEmpty);
    expect(list.reads, 0);
    final cards = linkedCardDetails(list, ['ref-4', null, 'ref-1', 'ref-4']);
    expect(cards.keys, unorderedEquals(['ref-1', 'ref-4']));
    expect(list.reads, 5);
    expect(linkedCardDetails([_card(2)], ['removed']), isEmpty);
  });

  testWidgets('inspector widgets share one snapshot across timer ticks', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    final timer = TimerController(MemoryTimerStore());
    addTearDown(timer.dispose);
    await tester.pumpWidget(
      MorrowApp(
        storage: MemoryStorage(),
        timerController: timer,
        initialLocale: const Locale('zh'),
      ),
    );
    await tester.pumpAndSettle();
    List<ScheduleCardOption> timerCards() => tester
        .widget<WorkbenchTimerCard>(find.byType(WorkbenchTimerCard))
        .cards;
    final initial = timerCards();
    expect(initial, isNotEmpty);
    final oldCount = initial.length;
    expect(
      tester
          .widget<WorkbenchScheduleCard>(find.byType(WorkbenchScheduleCard))
          .cards,
      same(initial),
    );
    expect(
      tester
          .widget<WorkbenchCountdownCard>(find.byType(WorkbenchCountdownCard))
          .cards,
      same(initial),
    );
    timer.start();
    await tester.pump(const Duration(seconds: 2));
    timer.pause();
    await tester.pumpAndSettle();
    expect(timerCards(), same(initial));
    final hint = L10n.forLocale(const Locale('zh')).mainQuickHint;
    final input = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint,
    );
    await tester.enterText(input, 'Newly linked idea');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(timerCards().first.title, 'Newly linked idea');
    expect(timerCards().length, oldCount + 1);
    expect(initial, hasLength(oldCount));
  });

  testWidgets('100k timer picker builds visible rows and selects the last ID', (
    tester,
  ) async {
    final timer = TimerController(MemoryTimerStore());
    addTearDown(timer.dispose);
    final list = _Cards(100000);
    await tester.pumpWidget(
      _host(
        ListenableBuilder(
          listenable: timer,
          builder: (_, _) => WorkbenchTimerCard(
            palette: _palette,
            controller: timer,
            cards: list,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(list.reads, 0);
    await _open(tester, _timer);
    expect(list.reads, inInclusiveRange(1, 60));
    expect(find.text('ref-99999'), findsNothing);
    await tester.enterText(find.byKey(_input), '同名');
    await tester.pumpAndSettle();
    list.reads = 0;
    await tester.enterText(find.byKey(_input), '同名卡');
    await tester.pumpAndSettle();
    expect(list.reads, 0);
    await tester.enterText(find.byKey(_input), '实验');
    await tester.pumpAndSettle();
    expect(find.text('同名卡片'), findsNWidgets(2));
    await tester.tap(find.text('ref-99999'));
    await tester.pumpAndSettle();
    expect(timer.linkedCardId, 'ref-99999');
    expect(timer.linkedLabel, '同名卡片');
    list.reads = 0;
    timer.start();
    for (var i = 0; i < 60; i++) {
      timer.tickOneSecond();
    }
    timer.pause();
    await tester.pumpAndSettle();
    expect(list.reads, 0);
    expect(find.text('同名卡片 (1m)'), findsOneWidget);
    await _open(tester, _timer);
    await tester.enterText(find.byKey(_input), ' REF-99999 ');
    await tester.pumpAndSettle();
    expect(find.text('ref-99999'), findsOneWidget);
    expect(find.text('ref-99998'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(timer.linkedCardId, 'ref-99999');
    await _open(tester, _timer);
    await tester.tap(find.byKey(const ValueKey('linked-card-none')));
    await tester.pumpAndSettle();
    expect(timer.linkedCardId, isNull);
    expect(timer.focusMinutesForCard('ref-99999'), 1);
  });

  testWidgets('a removed candidate or an externally changed link is ignored', (
    tester,
  ) async {
    final changes = <String?>[];
    var options = [_card(1), _card(2)];
    var selected = 'ref-1';
    late StateSetter update;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (_, refresh) {
            update = refresh;
            return LinkedCardPicker(
              key: _timer,
              cards: options,
              selectedId: selected,
              onChanged: (card) => changes.add(card?.id),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _open(tester, _timer);
    update(() => options = [_card(1), _card(3)]);
    await tester.pump();
    await tester.tap(find.text('ref-2'));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    await _open(tester, _timer);
    update(() => selected = 'ref-3');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('linked-card-none')));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(find.text('[Project] Idea 3'), findsOneWidget);
  });

  testWidgets(
    'countdown searches a title, handles no matches and saves the ID',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(520, 860);
      addTearDown(tester.view.reset);
      CountdownItem? saved;
      final list = _Cards(100);
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showCountdownDialog(
                  context: context,
                  palette: _palette,
                  cards: list,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('countdown-title-input')),
        'Milestone',
      );
      await _open(tester, const ValueKey('countdown-card-picker'));
      await tester.enterText(find.byKey(_input), 'Missing item');
      await tester.pumpAndSettle();
      expect(find.text('No matching cards'), findsOneWidget);
      expect(find.byKey(const ValueKey('linked-card-none')), findsNothing);
      await tester.enterText(find.byKey(_input), 'iDeA 92');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('[Project] Idea 92'), findsOneWidget);
      await _open(tester, const ValueKey('countdown-save-button'));
      expect(saved?.linkedCardId, 'ref-92');
    },
  );
}
