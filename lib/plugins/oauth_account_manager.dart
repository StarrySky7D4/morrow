import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'oauth_accounts.dart';
import 'oauth_service_form.dart';
import 'plugin_library.dart' show PluginLibraryEntry;

class OAuthAccountManager extends StatefulWidget {
  const OAuthAccountManager({
    super.key,
    required this.backend,
    required this.entries,
    required this.revision,
    this.openBrowser,
    this.onCatalogChanged,
  });
  final WorkbenchOAuthControl backend;
  final List<PluginLibraryEntry> entries;
  final BigInt revision;
  final Future<bool> Function(Uri)? openBrowser;
  final Future<void> Function()? onCatalogChanged;
  @override
  State<OAuthAccountManager> createState() => _OAuthManagerState();
}

class _PendingAccountAction {
  _PendingAccountAction(
    PluginLibraryEntry plugin,
    this.revision,
    this.service,
    this.key,
    this.withdrawal,
    this.accounts,
  ) : package = plugin.id,
      digest = accountHex(plugin.digest);
  final String package, digest;
  final OAuthService service;
  final List<OAuthEntry> accounts;
  final BigInt revision;
  final Uint8List key;
  final OAuthEntry? withdrawal;
  bool matches(PluginLibraryEntry plugin, BigInt current) =>
      revision == current &&
      package == plugin.id &&
      digest == accountHex(plugin.digest);
}

class _OAuthManagerState extends State<OAuthAccountManager> {
  static final _pending = Expando<_PendingAccountAction>(
    'pending Windows account request',
  );
  PluginLibraryEntry? _plugin;
  List<OAuthService> _services = [];
  OAuthService? _service;
  List<OAuthEntry> _accounts = [];
  Uint8List? _key;
  OAuthEntry? _withdrawing;
  int _generation = 0;
  bool _busy = false;
  String _message = '';
  String _serviceNotice = '';
  String t(String en, String zh) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;
  bool current(int g) => mounted && g == _generation;
  bool get active =>
      _plugin != null &&
      _plugin!.enabled &&
      ['http-request', 'credential-use'].every(_plugin!.approvedIo.contains);
  Future<OAuthResult> call(OAuthCommand command) =>
      widget.backend.accountControl(_plugin!, widget.revision, command);
  @override
  void initState() {
    super.initState();
    restoreOriginal();
  }

  void restoreOriginal() {
    final original = _pending[widget.backend];
    if (original == null) return;
    final plugin = widget.entries
        .where((e) => original.matches(e, widget.revision))
        .firstOrNull;
    if (plugin == null) {
      _pending[widget.backend] = null;
    } else {
      _plugin = plugin;
      _services = [original.service];
      _service = original.service;
      _key = original.key;
      _withdrawing = original.withdrawal;
      _accounts = original.accounts;
    }
  }

  @override
  void didUpdateWidget(covariant OAuthAccountManager old) {
    super.didUpdateWidget(old);
    if (old.backend != widget.backend || old.revision != widget.revision) {
      final previous = _plugin;
      final original = _pending[widget.backend];
      if (original != null && original.revision != widget.revision)
        _pending[widget.backend] = null;
      _generation++;
      _plugin = null;
      _service = null;
      _key = null;
      _withdrawing = null;
      _accounts = [];
      _services = [];
      _busy = false;
      _message = '';
      restoreOriginal();
      if (old.backend != widget.backend ||
          previous == null ||
          !widget.entries.any(
            (p) =>
                p.id == previous.id &&
                accountHex(p.digest) == accountHex(previous.digest),
          )) {
        _serviceNotice = '';
      }
      if (_key == null && old.backend == widget.backend && previous != null) {
        final retained = widget.entries
            .where(
              (p) =>
                  p.id == previous.id &&
                  accountHex(p.digest) == accountHex(previous.digest),
            )
            .firstOrNull;
        final g = _generation;
        if (retained != null)
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (current(g)) selectPlugin(retained);
          });
      }
    }
  }

  Future<void> selectPlugin(PluginLibraryEntry row) async {
    final g = ++_generation;
    setState(() {
      if (_plugin != null &&
          (_plugin!.id != row.id ||
              accountHex(_plugin!.digest) != accountHex(row.digest))) {
        _serviceNotice = '';
      }
      _plugin = row;
      _services = [];
      _service = null;
      _accounts = [];
      _busy = true;
      _message = '';
    });
    try {
      final result = await call(const OAuthCommand(OAuthAction.services));
      if (current(g))
        setState(() {
          _services = result.services;
          _message = result.services.isEmpty
              ? t('No approved services for this plugin.', '此插件尚无已批准的服务。')
              : '';
        });
    } catch (_) {
      if (current(g))
        setState(
          () =>
              _message = t('Could not load approved services.', '未能读取已批准的服务。'),
        );
    } finally {
      if (current(g)) setState(() => _busy = false);
    }
  }

  Future<void> loadAccounts(int g, OAuthService s) async {
    final rows = await readOAuthAccounts(
      widget.backend,
      _plugin!,
      widget.revision,
      s,
      () => current(g),
    );
    if (current(g)) setState(() => _accounts = rows);
  }

  Future<void> selectService(OAuthService s) async {
    final g = ++_generation;
    setState(() {
      _service = s;
      _accounts = [];
      _busy = true;
      _message = '';
    });
    try {
      await loadAccounts(g, s);
    } catch (_) {
      if (current(g))
        setState(() => _message = t('Could not load accounts.', '未能读取账户。'));
    } finally {
      if (current(g)) setState(() => _busy = false);
    }
  }

  Future<bool> review(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Cancel', '取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> editService({OAuthService? remove}) async {
    if (_busy || _key != null || _plugin == null) return;
    final g = _generation, plugin = _plugin!;
    setState(() {
      _busy = true;
      _serviceNotice = '';
    });
    var submitted = false;
    try {
      final pluginReview = [plugin.name, plugin.id, accountHex(plugin.digest)];
      late OAuthCommand command;
      if (remove == null) {
        final c = await showDialog<OAuthServiceConfiguration>(
          context: context,
          builder: (_) => const OAuthServiceForm(),
        );
        if (c == null || !current(g)) return;
        final details = [
          ...pluginReview,
          c.name,
          '${t('Issuer', '签发方')} ${c.issuer}',
          '${t('Browser destination', '浏览器地址')} ${c.authorize}',
          '${t('Token exchange', '凭据交换地址')} ${c.token}',
          '${t('Resource', '访问目标')} ${c.resource}',
          '${t('Client ID', '客户端标识')} ${c.clientId}',
          '${t('Permissions', '权限')} ${c.scopes}',
        ];
        if (!await review(
              t('Approve this service for this plugin?', '为此插件批准该服务？'),
              details.join('\n'),
              t('Approve service', '批准服务'),
            ) ||
            !current(g))
          return;
        command = OAuthCommand(OAuthAction.approveService, configuration: c);
      } else {
        if (!await review(
              t('Remove this service approval?', '移除此服务的批准？'),
              [
                ...pluginReview,
                remove.name,
                remove.issuer.toString(),
                accountHex(remove.key),
              ].join('\n'),
              t('Remove approval', '移除批准'),
            ) ||
            !current(g))
          return;
        command = OAuthCommand(OAuthAction.removeService, service: remove.key);
      }
      submitted = true;
      await call(command);
      if (current(g))
        setState(
          () => _serviceNotice = remove == null
              ? t('Service approved.', '服务已批准。')
              : t('Approval removed.', '已移除批准。'),
        );
    } catch (_) {
      if (current(g))
        setState(
          () => _serviceNotice = t(
            'Service change unconfirmed. Check the listed services and public settings.',
            '服务变更待核对。请查看服务列表和公开配置。',
          ),
        );
    } finally {
      if (current(g)) {
        setState(() => _busy = false);
        if (submitted) {
          if (widget.onCatalogChanged == null) {
            await selectPlugin(plugin);
          } else {
            await widget.onCatalogChanged!();
            if (current(g)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (current(g)) selectPlugin(plugin);
              });
            }
          }
        }
      }
    }
  }

  Future<void> perform(OAuthAction op, [OAuthEntry? row]) async {
    final g = _generation, s = _service;
    if (s == null || _busy) return;
    final name = _plugin!.name;
    setState(() => _busy = true);
    try {
      if (op == OAuthAction.login) {
        final body = [
          name,
          s.name,
          t('Issuer', '签发方') + ' ' + s.issuer.toString(),
          t('Browser destination', '浏览器地址') + ' ' + s.authorize.toString(),
          t('Token exchange', '凭据交换地址') + ' ' + s.tokenEndpoint.toString(),
          t('Client ID', '客户端标识') + ' ' + s.clientId,
          t('Resource', '访问目标') + ' ' + s.resource.toString(),
          t('Permissions', '权限') + ' ' + s.scopes,
          t('Local approval lasts 7 days.', '本机批准有效期为 7 天。'),
        ].join('\n');
        if (!await review(
              t('Review account sign-in', '确认账户登录'),
              body,
              t('Open browser', '打开浏览器'),
            ) ||
            !current(g))
          return;
      }
      if (op == OAuthAction.logout &&
          (!await review(
                t('Sign out this account?', '退出此账户？'),
                [name, s.name, accountHex(row!.reference)].join('\n'),
                t('Sign out', '退出账户'),
              ) ||
              !current(g)))
        return;
      if (op == OAuthAction.login ||
          op == OAuthAction.refresh ||
          op == OAuthAction.logout) {
        setState(() {
          _key = newOAuthKey();
          _withdrawing = op == OAuthAction.logout ? row : null;
          _pending[widget.backend] = _PendingAccountAction(
            _plugin!,
            widget.revision,
            s,
            _key!,
            _withdrawing,
            List.unmodifiable(_accounts),
          );
        });
      }
      final cmd = OAuthCommand(
        op,
        service: s.key,
        account: row?.reference,
        revision: row?.revision,
        key: _key,
        days: op == OAuthAction.login ? 7 : 0,
      );
      final view = await call(cmd);
      if (!current(g)) return;
      if (op == OAuthAction.login) {
        final uri = s.browser(view.browser);
        final opened =
            await (widget.openBrowser?.call(uri) ??
                launchUrl(uri, mode: LaunchMode.externalApplication));
        if (!current(g)) return;
        if (!opened) {
          setState(
            () => _message = t(
              'Browser did not open. Cancel this sign-in before starting again.',
              '浏览器未打开。请先取消此次登录。',
            ),
          );
          return;
        }
      }
      if (view.phase == OAuthPhase.waiting) {
        setState(
          () => _message = _withdrawing != null
              ? t(
                  'Sign-out submitted. Check status for the result.',
                  '退出请求已提交。请查看状态以确认结果。',
                )
              : t(
                  'Waiting for the original request. Check status when ready.',
                  '正在等待本次请求。完成后请查看状态。',
                ),
        );
      } else {
        final original = _withdrawing;
        if (original != null && view.phase == OAuthPhase.done) {
          final confirmed = view.accounts.single;
          if (confirmed.state != OAuthState.signedOut ||
              accountHex(confirmed.reference) !=
                  accountHex(original.reference) ||
              confirmed.revision != original.revision + BigInt.one) {
            throw const FormatException('Unexpected sign-out receipt');
          }
          setState(() {
            _accounts = [
              if (!_accounts.any(
                (item) =>
                    accountHex(item.reference) ==
                    accountHex(original.reference),
              ))
                confirmed,
              for (final item in _accounts)
                if (accountHex(item.reference) ==
                    accountHex(original.reference))
                  confirmed
                else
                  item,
            ];
            _key = null;
            _withdrawing = null;
            _pending[widget.backend] = null;
            _message = t('Signed out of this account.', '已退出此账户。');
          });
          return;
        }
        final message = switch (view.phase) {
          OAuthPhase.unconfirmed => t(
            'Outcome unconfirmed. Review the account before signing in again.',
            '结果待核对。请查看账户状态后再登录。',
          ),
          OAuthPhase.signInRequired => t(
            'Sign in again to authorize this account.',
            '此账户需要重新登录授权。',
          ),
          OAuthPhase.cancelled => t('Cancelled.', '已取消。'),
          _ => t('Completed.', '已完成。'),
        };
        setState(() {
          _key = null;
          _withdrawing = null;
          _pending[widget.backend] = null;
          _message = message;
        });
        await loadAccounts(g, s);
      }
    } catch (_) {
      if (current(g))
        setState(
          () => _message = t(
            'Outcome unconfirmed. Check the original request or reload accounts.',
            '结果待核对。请查看本次请求或重新读取账户。',
          ),
        );
    } finally {
      if (current(g)) setState(() => _busy = false);
    }
  }

  String state(OAuthEntry row) => switch (row.state) {
    OAuthState.available =>
      row.accessExpiresMs > DateTime.now().millisecondsSinceEpoch
          ? t('Access available', '可访问')
          : t('Access expired', '访问已到期'),
    OAuthState.refreshing => t(
      'Refresh outcome pending. Check the original request or sign out.',
      '刷新结果待核对。请查看原请求或退出账户。',
    ),
    OAuthState.signInRequired => t('Sign-in required', '需要登录'),
    OAuthState.signedOut => t('Signed out', '已退出'),
  };
  @override
  Widget build(BuildContext context) {
    final plugins = widget.entries
        .where(
          (e) =>
              e.declaredIo.contains('http-request') &&
              e.declaredIo.contains('credential-use'),
        )
        .toList();
    if (plugins.isEmpty) return const SizedBox.shrink();
    final locked = _busy || _key != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Service accounts', '服务账户'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final e in plugins)
              TextButton(
                onPressed: locked ? null : () => selectPlugin(e),
                child: Text(e.name),
              ),
          ],
        ),
        if (_plugin != null)
          Wrap(
            spacing: 8,
            children: [
              if (active)
                TextButton(
                  onPressed: locked ? null : () => editService(),
                  child: Text(t('Add OAuth service', '添加 OAuth 服务')),
                ),
              for (final s in _services)
                OutlinedButton(
                  onPressed: locked ? null : () => selectService(s),
                  child: Text(s.name),
                ),
            ],
          ),
        if (_service != null) ...[
          Text(_service!.issuer.toString()),
          if (_key == null)
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: !active || _busy
                      ? null
                      : () => perform(OAuthAction.login),
                  child: Text(t('Sign in', '登录账户')),
                ),
                TextButton(
                  onPressed: _busy ? null : () => selectService(_service!),
                  child: Text(t('Reload accounts', '重新读取账户')),
                ),
                if (_accounts.every((row) => row.state == OAuthState.signedOut))
                  TextButton(
                    onPressed: locked
                        ? null
                        : () => editService(remove: _service!),
                    child: Text(t('Remove service approval', '移除服务批准')),
                  )
                else
                  Text(
                    t(
                      'Sign out of each account to remove this service.',
                      '请先退出此服务下的每个账户，再移除批准。',
                    ),
                  ),
              ],
            ),
          if (_key != null)
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => perform(OAuthAction.poll),
                  child: Text(t('Check status', '查看状态')),
                ),
                if (_withdrawing == null)
                  TextButton(
                    onPressed: _busy ? null : () => perform(OAuthAction.cancel),
                    child: Text(t('Cancel request', '取消请求')),
                  ),
              ],
            ),
          for (final row in _accounts)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(accountHex(row.reference)),
                  Text(state(row)),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (row.state == OAuthState.available)
                        TextButton(
                          onPressed: locked || !active
                              ? null
                              : () => perform(OAuthAction.refresh, row),
                          child: Text(t('Refresh access', '刷新授权')),
                        ),
                      if (row.state != OAuthState.signedOut)
                        TextButton(
                          onPressed: locked
                              ? null
                              : () => perform(OAuthAction.logout, row),
                          child: Text(t('Sign out', '退出账户')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
        if (_message.isNotEmpty) Text(_message),
        if (_serviceNotice.isNotEmpty) Text(_serviceNotice),
      ],
    );
  }
}
