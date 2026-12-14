import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Switches the desktop WorkbenchInspector from its default Studio tab to the
/// Appearance tab when mounted so Appearance-tab controls are rendered.
Future<void> openAppearanceTab(WidgetTester tester) async {
  final tab = find.byKey(const ValueKey('inspector-tab-appearance'));
  if (tab.evaluate().isNotEmpty) {
    await tester.tap(tab);
    await tester.pumpAndSettle();
  }
}
