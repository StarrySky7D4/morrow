import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/plugins/oauth_account_manager.dart';
import 'package:morrow_studio/plugins/oauth_accounts.dart';

import 'oauth_account_manager_test.dart' as account;

Future<void> fillServiceReview(
  WidgetTester t, {
  Future<void> Function(String)? press,
}) async {
  final tap = press ?? (String label) => account.tap(t, label);
  await tap('Add OAuth service');
  final values = [
    'Workbench test service',
    'https://issuer.example.org',
    'https://issuer.example.org/authorize',
    'https://issuer.example.org/token',
    'https://resource.example.org',
    'desktop-client',
    'cards.write cards.read',
  ];
  for (var i = 0; i < values.length; i++) {
    final field = find.byKey(ValueKey('oauth-service-field-$i'));
    await t.ensureVisible(field);
    await t.enterText(field, values[i]);
  }
  await tap('Review service');
  for (final value in [...values.take(6), 'cards.read cards.write']) {
    expect(find.textContaining(value), findsWidgets);
  }
}

void main() {
  testWidgets(
    'only the final confirmation records the public configuration for the chosen plugin',
    (t) async {
      final backend = account.Accounts(), opened = <Uri>[];
      await account.mount(t, backend, opened);
      await account.tap(t, 'Add OAuth service');
      await account.tap(t, 'Cancel');
      await fillServiceReview(t);
      expect(
        find.textContaining(accountHex(account.plugin().digest)),
        findsOneWidget,
      );
      await account.tap(t, 'Cancel');
      expect(
        backend.calls.where((c) => c.action == OAuthAction.approveService),
        isEmpty,
      );
      await fillServiceReview(t);
      await account.tap(t, 'Approve service');
      final approved = backend.calls
          .singleWhere((c) => c.action == OAuthAction.approveService)
          .configuration!;
      expect(approved.token, 'https://issuer.example.org/token');
      expect(approved.scopes, 'cards.read cards.write');
      await account.tap(t, 'Work account');
      await account.tap(t, 'Remove service approval');
      await account.tap(t, 'Cancel');
      expect(
        backend.calls.where((c) => c.action == OAuthAction.removeService),
        isEmpty,
      );
      await account.tap(t, 'Remove service approval');
      await account.tap(t, 'Remove approval');
      expect(
        backend.calls
            .singleWhere((c) => c.action == OAuthAction.removeService)
            .service,
        orderedEquals(account.service.key),
      );
      expect(opened, isEmpty);
    },
  );
  testWidgets('a changed selection invalidates the open confirmation', (
    t,
  ) async {
    final backend = account.Accounts();
    var revision = BigInt.one;
    late StateSetter update;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (ctx, set) {
            update = set;
            return Scaffold(
              body: SingleChildScrollView(
                child: OAuthAccountManager(
                  backend: backend,
                  entries: [account.plugin()],
                  revision: revision,
                ),
              ),
            );
          },
        ),
      ),
    );
    await account.tap(t, 'Example plugin');
    await fillServiceReview(t);
    update(() => revision = BigInt.two);
    await t.pumpAndSettle();
    await account.tap(t, 'Approve service');
    expect(
      backend.calls.where((c) => c.action == OAuthAction.approveService),
      isEmpty,
    );
  });
}
