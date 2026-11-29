import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'codex_read_tool.dart';

/// The installed Codex client owns sign-in. Only card text crosses stdin.
class CodexLogin {
  Process? _child;
  bool _cancelled = false, _begun = false, _sent = false;
  bool get sent => _sent;
  Future<void> cancel() async {
    _cancelled = true;
    _child?.kill();
  }

  static Future<String> _executable() async {
    if (!Platform.isWindows) throw StateError('codex_missing');
    final env = Platform.environment;
    // Explorer and the desktop app may have different PATHs. Prefer the
    // installed Windows package, whose executable is protected by Windows.
    final shell = File(
      '${env['SystemRoot']}/System32/WindowsPowerShell/v1.0/powershell.exe',
    );
    if (await shell.exists()) {
      final info = await Process.run(shell.path, const [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'(Get-AppxPackage -Name OpenAI.Codex | Where-Object PackageFamilyName -eq OpenAI.Codex_2p2nqsd0c76g0 | Select-Object -First 1).InstallLocation',
      ]).timeout(const Duration(seconds: 10));
      if (info.exitCode == 0) {
        final root = info.stdout.toString().trim();
        if (root.isNotEmpty && Directory(root).isAbsolute) {
          final f = File('$root/app/resources/codex.exe');
          if (await f.exists()) return f.path;
        }
      }
    }
    // A separately installed signed Codex CLI can also be available on PATH.
    final candidates = (env['PATH'] ?? '')
        .split(';')
        .map((p) => p.replaceAll('"', '').trim());
    for (final dir in candidates) {
      if (dir.isEmpty || !Directory(dir).isAbsolute) continue;
      final file = File('$dir/codex.exe');
      if (!await file.exists() || !await shell.exists()) continue;
      final verified = await Process.run(
        shell.path,
        const [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'$s=Get-AuthenticodeSignature -LiteralPath $env:MORROW_CODEX_EXECUTABLE; if($s.Status -eq "Valid" -and $s.SignerCertificate.Subject -match "(CN|O)=OpenAI(,| |$)"){exit 0};exit 1',
        ],
        environment: {'MORROW_CODEX_EXECUTABLE': file.absolute.path},
      ).timeout(const Duration(seconds: 12));
      if (verified.exitCode == 0) return file.absolute.path;
    }
    throw StateError('codex_missing');
  }

  Future<Process> _start(String exe, List<String> args, Directory cwd) async {
    if (_cancelled) throw StateError('cancelled');
    const inherited = {
      'SYSTEMROOT',
      'WINDIR',
      'SYSTEMDRIVE',
      'PATH',
      'PATHEXT',
      'COMSPEC',
      'USERNAME',
      'USERPROFILE',
      'LOCALAPPDATA',
      'APPDATA',
      'PROGRAMDATA',
      'PROGRAMFILES',
      'PROGRAMFILES(X86)',
      'TEMP',
      'TMP',
      'HOMEDRIVE',
      'HOMEPATH',
      'CODEX_HOME',
      'HTTPS_PROXY',
      'HTTP_PROXY',
      'NO_PROXY',
      'SSL_CERT_FILE',
    };
    final environment = {
      for (final e in Platform.environment.entries)
        if (inherited.contains(e.key.toUpperCase())) e.key: e.value,
    };
    final p = await Process.start(
      exe,
      args,
      workingDirectory: cwd.path,
      environment: environment,
      includeParentEnvironment: false,
    );
    _child = p;
    unawaited(p.stderr.drain<void>());
    if (_cancelled) {
      p.kill();
      throw StateError('cancelled');
    }
    return p;
  }

  static const _accountSettings = [
    '-c',
    'model_provider="openai"',
    '-c',
    'forced_login_method="chatgpt"',
  ];

  Future<T> _withServer<T>(Future<T> Function(_CodexRpc, Directory) use) async {
    if (_begun) throw StateError('already_sent');
    _begun = true;
    final exe = await _executable();
    final cwd = await Directory.systemTemp.createTemp('morrow-codex-card-');
    StreamIterator<String>? it;
    try {
      final p = await _start(exe, [
        ..._accountSettings,
        for (final option in [
          'approval_policy="never"',
          'web_search="disabled"',
          'sandbox_mode="read-only"',
          'project_doc_max_bytes=0',
          'mcp_servers={}',
          'shell_environment_policy.inherit="none"',
        ]) ...['-c', option],
        for (final feature in [
          'shell_tool',
          'unified_exec',
          'apps',
          'plugins',
          'hooks',
          'image_generation',
          'multi_agent',
          'multi_agent_v2',
        ]) ...['--disable', feature],
        'app-server',
        '--listen',
        'stdio://',
      ], cwd);
      final lines = it = StreamIterator(
        p.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );
      final channel = _CodexRpc(p, lines, () => _cancelled);
      await channel
          .rpc('initialize', {
            'clientInfo': {'name': 'morrow_card', 'version': '2'},
            'capabilities': {'experimentalApi': true},
          })
          .timeout(const Duration(seconds: 20));
      await channel.send({'method': 'initialized'});
      final account = await channel
          .rpc('account/read', {'refreshToken': false})
          .timeout(const Duration(seconds: 20));
      if (account['account']?['type'] != 'chatgpt') {
        throw StateError('codex_sign_in');
      }
      return await use(channel, cwd);
    } on TimeoutException {
      throw StateError(
        _sent ? 'codex_turn_timeout' : 'codex_account_unavailable',
      );
    } finally {
      final child = _child;
      if (child != null) {
        try {
          await child.stdin.close();
        } on IOException {
          /* The stream closed with the client. */
        }
        try {
          await child.exitCode.timeout(const Duration(seconds: 2));
        } on TimeoutException {
          child.kill();
          await child.exitCode;
        }
        await it?.cancel();
        _child = null;
      }
      try {
        if (await cwd.exists() && await cwd.list().isEmpty) await cwd.delete();
      } on FileSystemException catch (e) {
        if (e.osError?.errorCode != 32) rethrow;
      }
    }
  }

  Future<List<CodexModelOption>> models() => _withServer((channel, _) async {
    final options = <String, CodexModelOption>{};
    final seen = <String>{};
    String? cursor;
    do {
      final reply = await channel
          .rpc('model/list', {
            'limit': 100,
            'includeHidden': false,
            'cursor': ?cursor,
          })
          .timeout(const Duration(seconds: 20));
      for (final m in reply['data'] as List) {
        final id = m['model'] as String;
        if (id.isNotEmpty && m['hidden'] != true) {
          options[id] = (
            id: id,
            label: m['displayName'] as String,
            isDefault: m['isDefault'] == true,
          );
        }
      }
      cursor = reply['nextCursor'] as String?;
      if (cursor != null && !seen.add(cursor)) {
        throw StateError('Invalid model cursor');
      }
    } while (cursor != null);
    return options.values.toList();
  });

  Future<String> run(
    String instructions,
    String input,
    void Function(String) preview, {
    String model = '',
    FutureOr<CodexReadResult> Function(Object? arguments)? read,
  }) => _withServer((channel, cwd) async {
    final allowance = await channel
        .rpc('account/rateLimits/read', {})
        .timeout(const Duration(seconds: 20));
    if (allowance['ordinaryUsageAllowed'] != true) {
      throw StateError('codex_allowance');
    }
    final thread = await channel
        .rpc('thread/start', {
          'ephemeral': true,
          if (model.isNotEmpty) 'model': model,
          'cwd': cwd.path,
          'modelProvider': 'openai',
          'approvalPolicy': 'never',
          'sandbox': 'read-only',
          'allowProviderModelFallback': false,
          'baseInstructions': instructions,
          'selectedCapabilityRoots': [],
          'dynamicTools': [
            if (read != null)
              {
                'type': 'function',
                'name': morrowReadName,
                'description': morrowReadDescription,
                'inputSchema': morrowReadSchema,
                'deferLoading': false,
              },
          ],
        })
        .timeout(const Duration(seconds: 40));
    final threadId = thread['thread']?['id'];
    if (threadId is! String ||
        threadId.isEmpty ||
        thread['modelProvider'] != 'openai') {
      throw StateError('codex_account_unavailable');
    }
    if (model.isNotEmpty && thread['model'] != model) {
      throw StateError('codex_model_unavailable');
    }
    _sent = true;
    final turn = await channel
        .rpc('turn/start', {
          'threadId': threadId,
          'input': [
            {'type': 'text', 'text': input},
          ],
        })
        .timeout(const Duration(seconds: 45));
    final turnId = turn['turn']?['id'];
    if (turnId is! String || turnId.isEmpty) {
      throw StateError('codex_turn_failed');
    }
    final text = <String, String>{}, ignored = <String>{}, closed = <String>{};
    String visible() => text.values.where((v) => v.isNotEmpty).join('\n\n');
    while (true) {
      final m = channel.early.isNotEmpty
          ? channel.early.removeAt(0)
          : await channel.next().timeout(const Duration(minutes: 3));
      final method = m['method'], params = m['params'];
      if (params is! Map) continue;
      final ours = params['threadId'] == threadId && params['turnId'] == turnId;
      if (m.containsKey('id') && method != null) {
        if (ours &&
            method == 'item/tool/call' &&
            params['tool'] == morrowReadName &&
            read != null) {
          final value = await read(params['arguments']);
          await channel.send({
            'id': m['id'],
            'result': {
              'success': true,
              'contentItems': [
                {'type': 'inputText', 'text': value.text},
                if (value.image case final image?)
                  {'type': 'inputImage', 'imageUrl': image},
              ],
            },
          });
        } else {
          await channel.send({
            'id': m['id'],
            'error': {'code': -32601, 'message': 'Unsupported request'},
          });
        }
        continue;
      }
      if (method == 'turn/completed' &&
          params['threadId'] == threadId &&
          params['turn']?['id'] == turnId) {
        if (_cancelled ||
            params['turn']['status'] != 'completed' ||
            text.isEmpty ||
            !closed.containsAll(text.keys) ||
            visible().trim().isEmpty) {
          throw StateError('codex_turn_failed');
        }
        return visible();
      }
      if (!ours) continue;
      final item = params['item'];
      if ((method == 'item/started' || method == 'item/completed') &&
          item is Map &&
          item['type'] == 'agentMessage') {
        final id = item['id'] as String;
        if (item['phase'] == 'commentary') {
          ignored.add(id);
          text.remove(id);
          continue;
        }
        if (method == 'item/started') {
          text.putIfAbsent(id, () => '');
          continue;
        }
        final finalText = item['text'] as String;
        if (text[id]?.isNotEmpty == true && text[id] != finalText) {
          throw const FormatException('Inconsistent completed text');
        }
        text[id] = finalText;
        closed.add(id);
        preview(visible());
      } else if (method == 'item/agentMessage/delta') {
        final id = params['itemId'] as String;
        if (ignored.contains(id)) continue;
        if (closed.contains(id)) {
          throw const FormatException('Text after completion');
        }
        text[id] = (text[id] ?? '') + (params['delta'] as String);
        preview(visible());
      }
    }
  });
}

class _CodexRpc {
  _CodexRpc(this.process, this.lines, this.isCancelled);
  final Process process;
  final StreamIterator<String> lines;
  final bool Function() isCancelled;
  int seq = 0;
  final early = <Map>[];
  Future<void> send(Map value) async {
    if (isCancelled()) throw StateError('cancelled');
    process.stdin.writeln(jsonEncode(value));
    await process.stdin.flush();
  }

  Future<Map> next() async {
    if (!await lines.moveNext()) {
      throw StateError(isCancelled() ? 'cancelled' : 'codex_connection_closed');
    }
    final v = jsonDecode(lines.current);
    if (v is! Map) {
      throw const FormatException('Invalid Codex notification');
    }
    return v;
  }

  Future<Map> rpc(String method, Map params) async {
    final id = ++seq;
    await send({'id': id, 'method': method, 'params': params});
    while (true) {
      final m = await next();
      if (m['id'] == id && !m.containsKey('method')) {
        if (m['result'] is! Map) {
          throw StateError('Codex RPC failed: $method');
        }
        return m['result'] as Map;
      }
      if (m.containsKey('method')) {
        if (early.length >= 1024) {
          throw const FormatException('Too many early notifications');
        }
        early.add(m);
      }
    }
  }
}
