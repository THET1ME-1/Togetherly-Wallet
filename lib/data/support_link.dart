/// Ссылка в бота поддержки с контекстом: приложение, версия, телефон, аккаунт.
///
/// Бот общий с Togetherly (служба приёмной, `server/intake_rules.py` в
/// togetherly-support) и не спрашивает человека о том, что уже знает.
/// Telegram пускает в payload до 64 знаков `[A-Za-z0-9_-]`, части через `_`:
///
///     <app>_<version>_<platform>_<device>_<uid>
///     tw_1-0-0-34_a_samsung-SM-A525F_abc123def456ghi
///
/// Пустая часть — `x`. Правило зеркальное с разбором на сервере и с
/// `lib/models/support_link.dart` Togetherly.
library;

const String supportBotName = 'TogetherlyBugsBot';

const int _payloadLimit = 64;
const int _deviceLimit = 20;

String _platformLetter(String platform) => switch (platform) {
      'ios' => 'i',
      'android' => 'a',
      _ => 'w',
    };

/// Всё, кроме латиницы и цифр, — в дефис; повторы схлопываются.
String _clean(String value) => value
    .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

String supportStartPayload({
  String app = 'tw',
  required String version,
  required String build,
  required String platform,
  String? device,
  String? uid,
}) {
  // Версия: точки в дефисы, номер сборки четвёртым числом.
  final numbers =
      version.split(RegExp(r'[^0-9]+')).where((n) => n.isNotEmpty).toList();
  if (RegExp(r'^\d+$').hasMatch(build.trim())) numbers.add(build.trim());
  final versionPart = numbers.isEmpty ? '0' : numbers.join('-');

  var devicePart = _clean(device ?? '');
  if (devicePart.length > _deviceLimit) {
    devicePart =
        devicePart.substring(0, _deviceLimit).replaceAll(RegExp(r'-+$'), '');
  }
  if (devicePart.isEmpty) devicePart = 'x';

  var uidPart = (uid ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (uidPart.length > 30) uidPart = uidPart.substring(0, 30);
  if (uidPart.isEmpty) uidPart = 'x';

  String join() => [app, versionPart, _platformLetter(platform), devicePart, uidPart].join('_');

  // Не влезает в 64 знака — сперва жертвуем uid, потом моделью.
  var payload = join();
  if (payload.length > _payloadLimit) {
    uidPart = 'x';
    payload = join();
  }
  if (payload.length > _payloadLimit) {
    devicePart = 'x';
    payload = join();
  }
  return payload;
}

Uri supportBotUri(String payload) =>
    Uri.parse('https://t.me/$supportBotName?start=$payload');
