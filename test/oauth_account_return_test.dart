import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_studio/plugins/oauth_account_manager.dart';
import 'package:morrow_studio/plugins/oauth_accounts.dart';

import 'oauth_account_manager_test.dart' as account;

void main() {
  for (final logout in [false, true]) {
    testWidgets(
      'return to the account page and finish the original ${logout ? 'sign-out' : 'sign-in'}',
      (t) async {
        final backend = account.Accounts()..waitForSignOut = logout;
        if (logout) {
          backend.rows = [
            OAuthEntry(
              account.ref(5),
              BigInt.one,
              OAuthState.available,
              DateTime(2099).millisecondsSinceEpoch,
            ),
          ];
        }
        final opened = <Uri>[];
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (home) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(home).push(
                    MaterialPageRoute<void>(
                      builder: (page) => Scaffold(
                        appBar: AppBar(),
                        body: SingleChildScrollView(
                          child: OAuthAccountManager(
                            backend: backend,
                            entries: [account.plugin()],
                            revision: BigInt.one,
                            openBrowser: (uri) async {
                              opened.add(uri);
                              return true;
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Account settings'),
                ),
              ),
            ),
          ),
        );
        await account.tap(t, 'Account settings');
        await account.tap(t, 'Example plugin');
        await account.tap(t, 'Work account');
        await account.tap(t, logout ? 'Sign out' : 'Sign in');
        await account.tap(t, logout ? 'Sign out' : 'Open browser', last: true);
        final action = logout ? OAuthAction.logout : OAuthAction.login;
        final original = backend.calls.singleWhere((v) => v.action == action);
        await t.pageBack();
        await t.pumpAndSettle();
        final reads = backend.calls.length;
        await account.tap(t, 'Account settings');
        expect(backend.calls.length, reads);
        expect(find.text('Check status'), findsOneWidget);
        if (logout) expect(find.text('Cancel request'), findsNothing);
        await account.tap(t, 'Check status');
        expect(
          backend.calls.singleWhere((v) => v.action == OAuthAction.poll).key,
          orderedEquals(original.key!),
        );
        expect(backend.calls.where((v) => v.action == action), hasLength(1));
        expect(opened.length, logout ? 0 : 1);
        expect(
          find.text(logout ? 'Signed out' : 'Access available'),
          findsOneWidget,
        );
      },
    );
  }
}
