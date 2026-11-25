import 'package:material_ui/material_ui.dart';

import 'oauth_accounts.dart';

class OAuthServiceForm extends StatefulWidget {
  const OAuthServiceForm({super.key});

  @override
  State<OAuthServiceForm> createState() => _OAuthServiceFormState();
}

class _OAuthServiceFormState extends State<OAuthServiceForm> {
  final _form = GlobalKey<FormState>();
  final _values = List.filled(7, '');
  static const _labels = [
    ('Service name', '服务名称'),
    ('Issuer', '签发方'),
    ('Authorization URL', '授权地址'),
    ('Token URL', '凭据交换地址'),
    ('Resource origin', '资源来源'),
    ('Public client ID', '公开客户端标识'),
    ('Scopes', '权限范围'),
  ];
  static const _limits = [100, 2048, 2048, 2048, 2048, 256, 512];
  String t(String en, String zh) =>
      Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

  String? validate(int field, String raw) {
    if (raw.isEmpty ||
        raw.trim() != raw ||
        raw.length > _limits[field] ||
        raw.codeUnits.any((u) => u < 32 || u == 127)) {
      return t('Enter a value within the field limit.', '请在长度限制内填写此项。');
    }
    if (field >= 1 && field <= 4) {
      final url = Uri.tryParse(raw);
      if (url == null ||
          url.scheme != 'https' ||
          url.host.isEmpty ||
          raw.contains('\\') ||
          raw.contains(RegExp(r'\s')) ||
          url.authority.contains('@') ||
          url.hasQuery ||
          url.hasFragment ||
          (field == 4 && url.path.isNotEmpty && url.path != '/')) {
        return t(
          'Enter a public HTTPS address for this field.',
          '请填写该项的公共 HTTPS 地址。',
        );
      }
    }
    if (field == 5 && raw.codeUnits.any((u) => u < 33 || u > 126)) {
      return t('Enter the public client ID.', '请填写公开的客户端标识。');
    }
    if (field == 6) {
      final scopes = raw.split(' ');
      if (scopes.length > 32 ||
          scopes.toSet().length != scopes.length ||
          scopes.any(
            (s) =>
                s.isEmpty ||
                s.length > 128 ||
                s.codeUnits.any((u) => u < 33 || u > 126 || u == 34 || u == 92),
          )) {
        return t('Separate each permission with one space.', '请用一个空格分隔各项权限。');
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Add an OAuth service', '添加 OAuth 服务')),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t(
                  'Use the public settings for a desktop client with PKCE and a loopback callback.',
                  '请填写支持 PKCE 和本机回调的桌面客户端公开配置。',
                ),
              ),
              for (var i = 0; i < _labels.length; i++)
                TextFormField(
                  key: ValueKey('oauth-service-field-$i'),
                  decoration: InputDecoration(
                    labelText: t(_labels[i].$1, _labels[i].$2),
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                  maxLength: _limits[i],
                  validator: (text) => validate(i, text ?? ''),
                  onSaved: (text) => _values[i] = text!,
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancel', '取消')),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          _form.currentState!.save();
          final scopes = _values[6].split(' ')..sort();
          Navigator.pop(
            context,
            OAuthServiceConfiguration(
              name: _values[0],
              issuer: _values[1],
              authorize: _values[2],
              token: _values[3],
              resource: _values[4],
              clientId: _values[5],
              scopes: scopes.join(' '),
            ),
          );
        },
        child: Text(t('Review service', '核对服务')),
      ),
    ],
  );
}
