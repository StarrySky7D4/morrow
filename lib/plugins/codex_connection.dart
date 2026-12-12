import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'codex_assist.dart';
import 'codex_session_files.dart';
import 'credential_manager.dart';
import 'endpoint_control.dart';

enum CodexApi {
  responses('Responses', 'responses'),
  chat('Chat Completions', 'chat/completions');

  const CodexApi(this.label, this.suffix);
  final String label, suffix;
}

class CodexAddress {
  const CodexAddress(this.origin, this.target, this.api, this.profile);
  final String origin, target;
  final CodexApi api;
  final int profile;

  static CodexAddress parse(String value, CodexApi preferred) {
    final raw = value.trim();
    final u = Uri.tryParse(raw);
    if (u == null ||
        !u.hasAuthority ||
        !{'http', 'https'}.contains(u.scheme) ||
        u.host.isEmpty ||
        u.authority.contains('@') ||
        u.hasQuery ||
        u.hasFragment ||
        raw.contains(RegExp(r'[\s\\%]')) ||
        raw.contains(RegExp(r'/\.{1,2}(?:/|$)')) ||
        u.port < 1 ||
        u.port > 65535) {
      throw const FormatException('address');
    }
    final host = u.host.toLowerCase();
    final octets = host.split('.');
    final local =
        host == 'localhost' ||
        host == '::1' ||
        host == '0:0:0:0:0:0:0:1' ||
        octets.length == 4 &&
            octets.first == '127' &&
            octets.every(
              (s) => RegExp(r'^\d{1,3}$').hasMatch(s) && int.parse(s) <= 255,
            );
    if (!local && u.scheme != 'https') throw const FormatException('https');
    final path = u.path.replaceFirst(RegExp(r'/$'), '');
    if (path.length > 1800 ||
        !RegExp(r'^(?:/[A-Za-z0-9._~-]+)*$').hasMatch(path)) {
      throw const FormatException('address');
    }
    final exact = CodexApi.values
        .where((e) => path.endsWith('/${e.suffix}'))
        .firstOrNull;
    final target = exact == null
        ? '${path.isEmpty ? '/v1' : path}/${preferred.suffix}'
        : path;
    return CodexAddress(
      u.origin,
      target,
      exact ?? preferred,
      local ? (u.scheme == 'http' ? 2 : 3) : 1,
    );
  }
}

class CodexConnection {
  const CodexConnection({
    this.subscription = true,
    this.reference = '',
    this.url = '',
    this.model = '',
    this.api = CodexApi.responses,
    this.disableThinking = false,
  });
  String get modelKey => subscription
      ? 'codex'
      : jsonEncode([reference, Uri.tryParse(url)?.authority ?? url]);
  final bool subscription;
  final String reference, url, model;
  final CodexApi api;
  final bool disableThinking;
  CodexConnection useLogin() => CodexConnection(
    subscription: true,
    reference: reference,
    url: url,
    model: model,
    api: api,
  );
  static String key(String? library) =>
      'morrow.codex-connection.v1:${Uri.encodeComponent(library ?? 'default')}';
  static String ref(StoredEndpoint entry) => base64UrlEncode(entry.reference);
  static Future<CodexConnection> load(
    String? library, {
    CodexSessionFiles? androidFiles,
  }) async {
    final Map? data;
    if (androidFiles != null) {
      data = await androidFiles.read('connection');
      if (data == null || data['subscription'] == true) {
        return const CodexConnection(subscription: false);
      }
    } else {
      final raw = (await SharedPreferences.getInstance()).getString(
        key(library),
      );
      data = raw == null ? null : jsonDecode(raw) as Map;
      if (data == null) return const CodexConnection();
    }
    return CodexConnection(
      subscription: data['subscription'] as bool,
      reference: data['reference'] as String,
      url: data['url'] as String,
      model: data['model'] as String,
      api: CodexApi.values.byName(data['api'] as String),
      disableThinking:
          androidFiles != null &&
          data['api'] == CodexApi.chat.name &&
          data['disableThinking'] == true,
    );
  }

  Future<void> save(String? library, {CodexSessionFiles? androidFiles}) async {
    final data = <String, dynamic>{
      'subscription': subscription,
      'reference': reference,
      'url': url,
      'model': model,
      'api': api.name,
    };
    if (androidFiles != null) {
      if (subscription) throw StateError('Android requires an API connection');
      if (api == CodexApi.chat && disableThinking) {
        data['disableThinking'] = true;
      }
      await androidFiles.write('connection', data);
      return;
    }
    final ok = await (await SharedPreferences.getInstance()).setString(
      key(library),
      jsonEncode(data),
    );
    if (!ok) throw StateError('Could not save model connection');
  }
}

Future<StoredEndpoint> approveCodexEndpoint(
  CodexAssist assist,
  CodexCatalog catalog,
  CodexAddress address,
  String key,
  WorkbenchCredentialControl? vault,
) async {
  final transport = catalog.find(codexTransportId)!;
  if (key.isNotEmpty &&
      (vault == null || !transport.approvedIo.contains('credential-use'))) {
    throw StateError('API key storage unavailable');
  }
  final existing = await assist.choices(catalog);
  if (key.isEmpty) {
    final same = existing
        .where(
          (v) =>
              v.policy.origin == address.origin &&
              v.policy.credentialReference.isEmpty,
        )
        .firstOrNull;
    if (same != null) return same;
  }
  final credential = key.isEmpty
      ? null
      : await vault!.saveCredential(
          reference: Uint8List(0),
          expectedRevision: BigInt.zero,
          headerName: 'authorization',
          headerValue: 'Bearer $key',
          lifetimeDays: 30,
        );
  final policy = EndpointPolicy(
    packageId: transport.id,
    packageDigest: transport.digest,
    origin: address.origin,
    profile: address.profile,
    methods: const ['GET', 'POST'],
    credentialReference: credential?.reference ?? Uint8List(0),
    rootCertificate: Uint8List(0),
    maxRequestBytes: 65536,
    maxResponseBytes: 65536,
    maxHeaderBytes: 16384,
    maxConcurrent: 1,
    timeoutMs: 30000,
    maxFrameBytes: 131072,
  );
  bool matches(StoredEndpoint e) =>
      e.policy.origin == address.origin &&
      listEquals(e.policy.credentialReference, policy.credentialReference) &&
      listEquals(e.policy.packageDigest, transport.digest);
  try {
    assist.check();
    final saved = await assist.endpoints.saveEndpoint(
      reference: Uint8List(0),
      expectedRevision: BigInt.zero,
      registryRevision: catalog.revision,
      lifetimeDays: 29,
      policy: policy,
    );
    if (!matches(saved)) throw StateError('Endpoint approval not confirmed');
    return saved;
  } catch (_) {
    final matched = (await assist.choices(await assist.catalog()))
        .where(matches)
        .toList();
    if (matched.length == 1) return matched.single;
    if (credential != null && matched.isEmpty) {
      await vault!.disableCredential(credential);
    }
    rethrow;
  }
}
