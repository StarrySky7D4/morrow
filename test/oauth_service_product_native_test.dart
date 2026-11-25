import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/plugins/endpoint_control.dart';
import 'package:morrow_studio/plugins/oauth_accounts.dart';
import 'package:morrow_studio/plugins/plugin_library.dart';
import 'package:morrow_studio/plugins/workbench_native.dart';

import 'changes_cursor_product_native_test.dart' show closeOwner, install;
import 'external_plugin_native_test.dart' show entireCatalog;
import 'oauth_service_review_test.dart' show fillServiceReview;
import 'plugin_tools_native_test.dart' show pumpHost;

void main() {
  final env = Platform.environment;
  final root = env['MORROW_SERVICE_APPROVAL_EVIDENCE'],
      host = env['MORROW_WORKBENCH_HOST'],
      supervisor = env['MORROW_WORKBENCH_SUPERVISOR'],
      builtin = env['MORROW_WORKBENCH_PACKAGE'];
  final unavailable =
      !Platform.isWindows || [root, host, supervisor, builtin].contains(null);
  if (!unavailable) {
    // This page exchanges real IPC messages with the packaged Windows host.
    LiveTestWidgetsFlutterBinding().framePolicy =
        LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  }
  Future<RustWorkbench> open(Directory dir) => RustWorkbench.open(
    executable: host!,
    supervisorExecutable: supervisor!,
    package: builtin!,
    directory: dir,
    managed: true,
  );
  final plugin = File('sdk/compat/transport-v1-rc1/rust-io.mplugin')
      .absolute
      .path;
  const config = OAuthServiceConfiguration(
    name: 'Acceptance account',
    issuer: 'https://issuer.example.org',
    authorize: 'https://issuer.example.org/authorize',
    token: 'https://issuer.example.org/token',
    resource: 'https://resource.example.org',
    clientId: 'morrow-public',
    scopes: 'cards.read',
  );
  const approve = OAuthCommand(
    OAuthAction.approveService,
    configuration: config,
  );
  testWidgets(
    'workbench I/O settings review one service and show its removal on the packaged host',
    (t) async {
      RustWorkbench? desk;
      late PluginLibraryEntry pluginEntry;
      final directory = Directory('$root/workbench-ui');
      // Keep the real host's response timers on their original deadline.
      Future<void> press(String label) async {
        final target = find.text(label).last;
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pump();
        await t.pump(const Duration(milliseconds: 250));
      }

      try {
        await t.runAsync(() async {
          expect(directory.existsSync(), isFalse);
          await directory.create(recursive: true);
          desk = await open(directory);
          pluginEntry = await install(desk!, plugin, []);
          await desk!.configureExternalIo(
            pluginEntry,
            (await entireCatalog(desk!)).revision,
            ['http-request', 'credential-use'],
          );
        });
        await t.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: PluginLibrary(
                  mode: PluginLibraryMode.io,
                  backend: desk!,
                  onChanged: () {},
                  ink: Colors.black,
                  muted: Colors.grey,
                  line: Colors.grey,
                  radius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        );
        final group = find.byKey(
          const ValueKey('io-group:OAuthAccountManager'),
        );
        final choose = find.descendant(
          of: group,
          matching: find.text(pluginEntry.name),
        );
        await pumpHost(t, () => choose.evaluate().isNotEmpty);
        await t.ensureVisible(choose);
        await t.tap(choose);
        await pumpHost(
          t,
          () => find
              .text('No approved services for this plugin.')
              .evaluate()
              .isNotEmpty,
        );
        await fillServiceReview(t, press: press);
        await press('Cancel');
        await t.runAsync(() async {
          final catalog = await entireCatalog(desk!);
          expect(
            (await desk!.accountControl(
              pluginEntry,
              catalog.revision,
              const OAuthCommand(OAuthAction.services),
            )).services,
            isEmpty,
          );
        });
        await fillServiceReview(t, press: press);
        await press('Approve service');
        final name = find.descendant(
          of: group,
          matching: find.text('Workbench test service'),
        );
        await pumpHost(t, () => name.evaluate().isNotEmpty);
        await t.ensureVisible(name);
        await t.tap(name);
        final remove = find.text('Remove service approval');
        await pumpHost(
          t,
          () =>
              remove.evaluate().isNotEmpty &&
              t
                      .widget<TextButton>(
                        find
                            .ancestor(
                              of: remove,
                              matching: find.byType(TextButton),
                            )
                            .first,
                      )
                      .onPressed !=
                  null,
        );
        await press('Remove service approval');
        await press('Remove approval');
        await pumpHost(
          t,
          () => find
              .text('No approved services for this plugin.')
              .evaluate()
              .isNotEmpty,
        );
        await t.runAsync(() async {
          final catalog = await entireCatalog(desk!);
          expect(
            (await desk!.accountControl(
              pluginEntry,
              catalog.revision,
              const OAuthCommand(OAuthAction.services),
            )).services,
            isEmpty,
          );
        });
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        if (desk != null) {
          await t.runAsync(() async {
            await closeOwner(desk!);
          });
        }
      }
    },
    skip: unavailable,
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'reviewed service survives restart, stays bound to its library and can be removed independently',
    () async {
      final keys = <String>[];
      for (final name in ['first-library', 'second-library']) {
        final dir = Directory('$root/$name');
        expect(dir.existsSync(), isFalse);
        await dir.create(recursive: true);
        RustWorkbench? owner;
        try {
          var desk = owner = await open(dir);
          final pkg = await install(desk, plugin, []);
          var catalog = await entireCatalog(desk);
          Future<OAuthResult> call(OAuthCommand cmd) => desk.accountControl(
            catalog.entries.singleWhere((e) => e.id == pkg.id),
            catalog.revision,
            cmd,
          );
          Future<void> refresh() async {
            catalog = await entireCatalog(desk);
          }

          expect(
            (await call(const OAuthCommand(OAuthAction.services))).services,
            isEmpty,
          );
          await expectLater(call(approve), throwsA(anything));
          await desk.configureExternalIo(pkg, catalog.revision, [
            'http-request',
            'credential-use',
          ]);
          await refresh();
          final originalRevision = catalog.revision;
          final key = (await call(approve)).key!;
          keys.add(accountHex(key));
          await expectLater(call(approve), throwsA(anything));
          await refresh();
          expect(catalog.revision, originalRevision + BigInt.one);
          expect((await call(approve)).key, orderedEquals(key));
          expect((await entireCatalog(desk)).revision, catalog.revision);
          final unknown = newOAuthKey();
          await expectLater(
            call(OAuthCommand(OAuthAction.accounts, service: unknown)),
            throwsA(anything),
          );
          await closeOwner(desk);
          owner = null;
          desk = owner = await open(dir);
          await refresh();
          final service = (await call(const OAuthCommand(OAuthAction.services)))
              .services
              .single;
          expect(service.key, orderedEquals(key));
          expect(service.name, config.name);
          expect(service.issuer.toString(), config.issuer);
          expect(service.authorize.toString(), config.authorize);
          expect(service.tokenEndpoint.toString(), config.token);
          expect(service.resource.origin, config.resource);
          expect(service.clientId, config.clientId);
          expect(service.scopes, config.scopes);
          expect(
            (await call(OAuthCommand(OAuthAction.accounts, service: key)))
                .accounts,
            isEmpty,
          );
          final nonce = newOAuthKey();
          final start = await call(
            OAuthCommand(OAuthAction.login, service: key, key: nonce, days: 1),
          );
          expect(
            service.browser(start.browser).origin,
            service.authorize.origin,
          );
          await expectLater(
            call(OAuthCommand(OAuthAction.removeService, service: key)),
            throwsA(anything),
          );
          expect(
            (await call(
              OAuthCommand(OAuthAction.cancel, service: key, key: nonce),
            )).phase,
            OAuthPhase.cancelled,
          );
          expect(
            (await call(OAuthCommand(OAuthAction.removeService, service: key)))
                .key,
            orderedEquals(key),
          );
          await refresh();
          expect(
            (await call(const OAuthCommand(OAuthAction.services))).services,
            isEmpty,
          );
          await closeOwner(desk);
          owner = null;
          desk = owner = await open(dir);
          await refresh();
          expect(
            (await call(const OAuthCommand(OAuthAction.services))).services,
            isEmpty,
          );
          await expectLater(
            call(
              OAuthCommand(
                OAuthAction.login,
                service: key,
                key: newOAuthKey(),
                days: 1,
              ),
            ),
            throwsA(anything),
          );
        } finally {
          if (owner != null) await closeOwner(owner);
        }
      }
      expect(keys.toSet(), hasLength(2));
    },
    skip: unavailable,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'Windows protects a sample Bearer credential for the DeepSeek API origin across restart',
    () async {
      final dir = Directory('$root/api-key');
      expect(dir.existsSync(), isFalse);
      await dir.create(recursive: true);
      RustWorkbench? owner;
      try {
        var desk = owner = await open(dir);
        final pkg = await install(desk, plugin, []);
        var catalog = await entireCatalog(desk);
        await desk.configureExternalIo(pkg, catalog.revision, [
          'http-request',
          'credential-use',
        ]);
        catalog = await entireCatalog(desk);
        final cred = await desk.saveCredential(
          reference: Uint8List(0),
          expectedRevision: BigInt.zero,
          headerName: 'authorization',
          headerValue: 'Bearer local-test-value',
          lifetimeDays: 3,
        );
        final saved = await desk.saveEndpoint(
          reference: Uint8List(0),
          expectedRevision: BigInt.zero,
          registryRevision: catalog.revision,
          lifetimeDays: 1,
          policy: EndpointPolicy(
            packageId: pkg.id,
            packageDigest: pkg.digest,
            origin: 'https://api.deepseek.com',
            profile: 1,
            methods: ['GET'],
            credentialReference: cred.reference,
            rootCertificate: Uint8List(0),
            maxRequestBytes: 32768,
            maxResponseBytes: 49152,
            maxHeaderBytes: 8192,
            maxConcurrent: 1,
            timeoutMs: 9000,
            maxFrameBytes: 98304,
          ),
        );
        await closeOwner(desk);
        owner = null;
        desk = owner = await open(dir);
        final policy = (await desk.endpointPage()).entries.single;
        expect(policy.reference, orderedEquals(saved.reference));
        expect(policy.policy.origin, 'https://api.deepseek.com');
        expect(
          policy.policy.credentialReference,
          orderedEquals(cred.reference),
        );
        final credential = (await desk.credentialPage()).entries.single;
        expect(credential.reference, orderedEquals(cred.reference));
        expect(credential.disabled, isFalse);
        expect((await desk.disableCredential(credential)).disabled, isTrue);
        expect((await desk.disableEndpoint(policy)).disabled, isTrue);
      } finally {
        if (owner != null) await closeOwner(owner);
      }
    },
    skip: unavailable,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
