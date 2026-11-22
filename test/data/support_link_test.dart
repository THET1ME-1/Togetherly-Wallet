import 'package:flutter_test/flutter_test.dart';
import 'package:togetherly_money/data/support_link.dart';

void main() {
  group('ссылка в бота поддержки', () {
    test('контекст Wallet с номером сборки', () {
      expect(
        supportStartPayload(
          version: '1.0.0',
          build: '34',
          platform: 'android',
          device: 'samsung SM-A525F',
          uid: 'abc123def456ghi',
        ),
        'tw_1-0-0-34_a_samsung-SM-A525F_abc123def456ghi',
      );
    });

    test('пустые части — x', () {
      expect(supportStartPayload(version: '1.0.0', build: '', platform: 'ios'), 'tw_1-0-0_i_x_x');
    });

    test('за 64 знака сначала уходит uid', () {
      final payload = supportStartPayload(
        version: '1.0.0',
        build: '34',
        platform: 'android',
        device: 'SM-S918BSM-S918BSM-S',
        uid: 'abcdefghijklmnopqrstuvwxyz1234',
      );
      expect(payload.length, lessThanOrEqualTo(64));
      expect(payload.endsWith('_x'), isTrue);
    });

    test('только разрешённые Telegram знаки', () {
      final payload = supportStartPayload(
        version: '1.0.0',
        build: '34',
        platform: 'ios',
        device: 'iPad13,1 (Wi‑Fi)',
        uid: 'ab_c-d!',
      );
      expect(RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(payload), isTrue);
      expect(payload.split('_').length, 5);
    });

    test('ссылка открывает бота с payload', () {
      expect(
        supportBotUri('tw_1-0-0_a_x_x').toString(),
        'https://t.me/TogetherlyBugsBot?start=tw_1-0-0_a_x_x',
      );
    });
  });
}
