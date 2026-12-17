import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:togetherly_money/services/auth_signer.dart';

/// Подпись входа на общем сервере: вектор тот же, что у сервера Togetherly
/// (pocketbase/pb_hooks/auth_sign.test.js), посчитан в Python.
void main() {
  test('вектор продления совпадает с сервером', () {
    final h = AuthSigner('test-key').headersFor('POST', '/api/collections/users/auth-refresh', utf8.encode('{}'),
        authorization: 'Bearer tok123', nowMs: 1797465600000);
    expect(h['X-TG-Sig'], '0c488a54ce2466cd9bc2860c630b7515cf3d3e8e6ad04bc2fc79fcb371e536c4');
  });

  test('подписываются только входы', () {
    expect(AuthSigner.signs('POST', '/api/collections/users/auth-with-password'), isTrue);
    expect(AuthSigner.signs('PATCH', '/api/collections/users/records/x'), isFalse);
  });
}
