import 'dart:convert';
import 'dart:io' show HttpDate, Platform;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Подпись входа на общем сервере Togetherly (17.12.2026). То же правило,
/// что в Togetherly (`lib/services/network/auth_signer.dart`) и на сервере
/// (`pocketbase/pb_hooks/auth_sign.js` репозитория Togetherly): заголовки
/// `X-TG-Sv`, `X-TG-Ts`, `X-TG-Sig` = HMAC-SHA256 (hex) ключом
/// [kAuthSignKey] от «2\nвремя\nМЕТОД\nпуть\nsha256(тело)\nsha256(Authorization)».
/// Wallet шлёт `X-TG-App: wallet-android | wallet-ios` — по счёту сервера его
/// видно отдельно от старых сборок Togetherly.
///
/// Ключ — из секрета GitHub `TG_SIGN_KEY` (`--dart-define`), в репозитории его
/// нет. Без ключа ничего не подписывается.
const String kAuthSignKey = String.fromEnvironment('TG_SIGN_KEY');

class AuthSigner {
  AuthSigner(this._key);

  final String _key;

  /// Сдвиг часов сервера против наших, мс — по заголовку `Date` ответов.
  int clockOffsetMs = 0;

  static const String version = '2';

  static const Set<String> _paths = {
    '/api/collections/users/auth-with-password',
    '/api/collections/users/auth-with-oauth2',
    '/api/collections/users/auth-refresh',
    '/api/collections/users/records',
    '/api/google/native',
    '/api/apple/native',
    '/api/restore-key/login',
    '/api/auth/partner-reset/complete',
  };

  static bool signs(String method, String path) => method == 'POST' && _paths.contains(path);

  Map<String, String> headersFor(String method, String path, List<int> body, {String authorization = '', int? nowMs}) {
    final ts = '${nowMs ?? DateTime.now().millisecondsSinceEpoch + clockOffsetMs}';
    final message = '$version\n$ts\n$method\n$path\n${sha256.convert(body)}\n${sha256.convert(utf8.encode(authorization))}';
    final sig = Hmac(sha256, utf8.encode(_key)).convert(utf8.encode(message));
    return {'X-TG-Sv': version, 'X-TG-Ts': ts, 'X-TG-Sig': '$sig'};
  }

  void noteServerDate(String? date, {int? nowMs}) {
    if (date == null || date.isEmpty) return;
    try {
      final server = HttpDate.parse(date).millisecondsSinceEpoch;
      final diff = server - (nowMs ?? DateTime.now().millisecondsSinceEpoch);
      clockOffsetMs = diff.abs() < 60000 ? 0 : diff;
    } catch (_) {}
  }
}

/// Общий подписчик Wallet: один на приложение, чтобы поправка часов
/// действовала и для сессии, и для входа через Google и Apple.
final AuthSigner? walletSigner = kAuthSignKey.isEmpty ? null : AuthSigner(kAuthSignKey);

/// Клиент, подписывающий входы. Остальные запросы — как есть.
class SignedHttpClient extends http.BaseClient {
  SignedHttpClient(this._inner, this._signer, {String? platform})
      : platform = platform ?? (Platform.isIOS ? 'wallet-ios' : 'wallet-android');

  final http.Client _inner;
  final AuthSigner? _signer;
  final String platform;

  static String? _build;
  static Future<String> _buildLabel() async {
    if (_build != null) return _build!;
    try {
      final info = await PackageInfo.fromPlatform();
      return _build = '${info.version}+${info.buildNumber} wallet';
    } catch (_) {
      return _build = '? wallet';
    }
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final signer = _signer;
    if (signer == null) return _inner.send(request);
    if (!AuthSigner.signs(request.method, request.url.path)) {
      final res = await _inner.send(request);
      signer.noteServerDate(res.headers['date']);
      return res;
    }
    final http.Request out;
    if (request is http.Request) {
      out = request;
    } else {
      final bytes = await request.finalize().toBytes();
      out = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection
        ..bodyBytes = bytes;
    }
    final auth = out.headers.entries.where((e) => e.key.toLowerCase() == 'authorization').map((e) => e.value).firstOrNull ?? '';
    out.headers.addAll(signer.headersFor(out.method, out.url.path, out.bodyBytes, authorization: auth));
    out.headers['X-TG-App'] = platform;
    out.headers['X-TG-Build'] = await _buildLabel();
    final res = await _inner.send(out);
    signer.noteServerDate(res.headers['date']);
    return res;
  }

  @override
  void close() => _inner.close();
}
