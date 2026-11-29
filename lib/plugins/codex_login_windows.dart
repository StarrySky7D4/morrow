import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  Future<void> _checkAccount(String exe, Directory cwd) async {
    final p = await _start(exe, [
      ..._accountSettings,
      'app-server',
      '--listen',
      'stdio://',
    ], cwd);
    final it = StreamIterator(
      p.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    Future<Map> rpc(int id, String method, Map<String, Object?> params) async {
      p.stdin.writeln(
        jsonEncode({'id': id, 'method': method, 'params': params}),
      );
      await p.stdin.flush();
      while (await it.moveNext()) {
        final m = jsonDecode(it.current);
        if (m is Map && m['id'] == id) {
          if (m['result'] is! Map) {
            throw StateError('codex_account_unavailable');
          }
          return m['result'] as Map;
        }
      }
      throw StateError('codex_account_unavailable');
    }

    try {
      await rpc(1, 'initialize', {
        'clientInfo': {'name': 'morrow_card', 'version': '1'},
      }).timeout(const Duration(seconds: 15));
      p.stdin.writeln('{"method":"initialized"}');
      final account = await rpc(2, 'account/read', {
        'refreshToken': false,
      }).timeout(const Duration(seconds: 15));
      if (account['account']?['type'] != 'chatgpt') {
        throw StateError('codex_sign_in');
      }
      final usage = await rpc(
        3,
        'account/rateLimits/read',
        {},
      ).timeout(const Duration(seconds: 15));
      if (usage['ordinaryUsageAllowed'] != true) {
        throw StateError('codex_allowance');
      }
    } on TimeoutException {
      throw StateError('codex_account_unavailable');
    } finally {
      p.kill();
      await it.cancel();
      await p.exitCode;
      if (identical(_child, p)) _child = null;
    }
  }

  Future<String> run(
    String instructions,
    String input,
    void Function(String) preview,
  ) async {
    if (_begun) throw StateError('already_sent');
    _begun = true;
    final exe = await _executable();
    final cwd = await Directory.systemTemp.createTemp('morrow-codex-card-');
    try {
      await _checkAccount(exe, cwd);
      final p = await _start(exe, [
        ..._accountSettings,
        'exec',
        '--json',
        '--ephemeral',
        '--ignore-user-config',
        '--ignore-rules',
        '--skip-git-repo-check',
        '--sandbox',
        'read-only',
        '-c',
        'approval_policy="never"',
        '-c',
        'web_search="disabled"',
        '-c',
        'project_doc_max_bytes=0',
        '-c',
        'shell_environment_policy.inherit="none"',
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
        '-',
      ], cwd);
      _sent = true;
      String? answer;
      var finished = false;
      Future<void> consume() async {
        await for (final line
            in p.stdout
                .transform(utf8.decoder)
                .transform(const LineSplitter())) {
          if (line.trim().isEmpty) continue;
          final event = jsonDecode(line);
          if (event is! Map) throw const FormatException('Invalid Codex event');
          final item = event['item'];
          if (event['type'] == 'item.completed' &&
              item is Map &&
              item['type'] == 'agent_message') {
            final text = item['text'];
            if (text is! String || utf8.encode(text).length > 32768) {
              throw StateError('codex_answer_limit');
            }
            answer = text;
            preview(text);
          }
          if (event['type'] == 'turn.failed' || event['type'] == 'error') {
            throw StateError('codex_turn_failed');
          }
          if (event['type'] == 'turn.completed') finished = true;
        }
      }

      final finishedOutput = consume();
      // Observe both the output and stdin write concurrently if the process exits early.
      await Future.wait<void>([
        finishedOutput,
        () async {
          p.stdin.add(utf8.encode('$instructions\n\n$input'));
          await p.stdin.close();
        }(),
      ], eagerError: true).timeout(const Duration(minutes: 3));
      if (await p.exitCode != 0 ||
          _cancelled ||
          !finished ||
          answer == null ||
          answer!.trim().isEmpty) {
        throw StateError('codex_turn_failed');
      }
      return answer!;
    } finally {
      final p = _child;
      if (p != null) {
        p.kill();
        await p.exitCode;
        _child = null;
      }
      if (await cwd.exists() && await cwd.list().isEmpty) await cwd.delete();
    }
  }
}
