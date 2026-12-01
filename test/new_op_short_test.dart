import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:togetherly_money/l10n/strings.dart';
import 'package:togetherly_money/screens/operation_edit.dart';

import 'new_op_fit_test.dart' show storeOf, app, leftToScroll;
import 'tm_fonts.dart';

/// Клавиши записи на экранах любой высоты.
///
/// Ревью App Store 01.12.2026 (iPad Air 11", сборка 1.0.0 (34)): «the number
/// pad was compressed and difficult to use». Приложение только для iPhone, и
/// на iPad оно идёт окном 375×667. Форма сверху брала свою высоту целиком, а
/// клавиатуре доставался остаток: четыре ряда по 14 точек, цифры срезаны.
/// Тем же страдали iPhone SE и Android 360×740 (клавиша 30 точек).
void main() {
  setUpAll(loadTmFonts);

  // Клавиша не ниже минимума касания Apple. Сверху предела нет: свободное
  // место экрана отдаётся клавишам, а не пустоте под формой.
  const keyMin = 44.0;

  // (ширина, высота, статус-бар, нижняя полоса, имя, можно ли форме
  // прокручиваться). Прокрутка формы допустима только там, где её не избежать.
  const devices = [
    (375.0, 667.0, 20.0, 0.0, 'iPhone SE и iPad в режиме iPhone', false),
    (320.0, 568.0, 20.0, 0.0, 'iPhone SE первого поколения', true),
    (375.0, 812.0, 50.0, 34.0, 'iPhone 13 mini', false),
    (393.0, 852.0, 59.0, 34.0, 'iPhone 15', false),
    (430.0, 932.0, 59.0, 34.0, 'iPhone 15 Pro Max', false),
    (360.0, 740.0, 24.0, 0.0, 'Android 360×740', false),
    // Ниже iPhone SE на 30 точек: форма в паре уходит под прокрутку на пару
    // десятков точек, клавиши при этом целые.
    (360.0, 640.0, 24.0, 0.0, 'маленький Android', true),
    (393.0, 852.0, 0.0, 0.0, 'съёмка без системных полос', false),
  ];

  for (final (w, h, top, bottom, name, mayScroll) in devices) {
    for (final paired in [true, false]) {
      testWidgets('клавиши в полный рост: $name, ${paired ? 'пара' : 'одиночка'}',
          (tester) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3.0;
        tester.view.padding =
            FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding =
            FakeViewPadding(top: top * 3, bottom: bottom * 3);
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          app(OperationScreen(store: storeOf(paired: paired))),
        );
        await tester.pumpAndSettle();
        // Сумма набрана, под ней строка долей — самый высокий вид формы,
        // ровно как на снимке ревью.
        await tester.tap(find.text('8'));
        await tester.tap(find.text('2'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        Rect cellOf(String key) => tester.getRect(
              find
                  .ancestor(of: find.text(key), matching: find.byType(InkWell))
                  .first,
            );

        for (final key in ['1', '5', '9', '0', '+']) {
          final cell = cellOf(key);
          expect(cell.height, greaterThanOrEqualTo(keyMin),
              reason: 'клавиша «$key» сжата до ${cell.height.toStringAsFixed(1)}');
          expect(cell.bottom, lessThanOrEqualTo(h - bottom),
              reason: 'клавиша «$key» уехала за край');
        }
        // Цифра видна целиком, а не срезана рамкой клавиши.
        final one = tester.getRect(find.text('1'));
        final oneCell = cellOf('1');
        expect(oneCell.top <= one.top && oneCell.bottom >= one.bottom, isTrue,
            reason: 'цифра 1 срезана: $one в $oneCell');

        final save = tester.getRect(find.text(tr('opSave')));
        expect(save.bottom, lessThanOrEqualTo(h - bottom));

        if (!mayScroll) {
          expect(leftToScroll(tester), 0,
              reason: 'форма уехала под прокрутку на '
                  '${leftToScroll(tester).toStringAsFixed(1)} точки');
        }
        // Сумма видна всегда: её набирают этими самыми клавишами.
        final amount = tester.getRect(find.byKey(const ValueKey('op-amount')));
        expect(amount.top >= top && amount.bottom <= h, isTrue,
            reason: 'сумма за экраном: $amount');
      });
    }
  }

  // Следом за клавишами проверяющий открывает категории и счета, и им
  // достаётся тот же остаток под вкладками.
  for (final (w, h, name) in const [
    (375.0, 667.0, 'iPhone SE и iPad в режиме iPhone'),
    (320.0, 568.0, 'iPhone SE первого поколения'),
  ]) {
    testWidgets('категории и счета открываются целиком: $name', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3.0;
      tester.view.padding = const FakeViewPadding(top: 20 * 3);
      tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(OperationScreen(store: storeOf())));
      await tester.pumpAndSettle();

      await tester.tap(find.text(tr('opTabCategory')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final food = tester.getRect(find.text('Продукты').first);
      expect(food.bottom, lessThanOrEqualTo(h),
          reason: 'первая категория за краем: $food');

      // Поиск категории поднимает системную клавиатуру: форма прячется,
      // экран не ломается и плотность не меняется.
      final toolbar = tester.getRect(find.byType(AppBar)).height;
      await tester.tap(find.byType(TextField).first);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      tester.view.padding = const FakeViewPadding(top: 20 * 3);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(AppBar)).height, toolbar,
          reason: 'шапка прыгнула при открытой клавиатуре');
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      await tester.tap(find.text(tr('opTabWallet')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final cash = tester.getRect(find.text('Наличные').last);
      expect(cash.bottom, lessThanOrEqualTo(h),
          reason: 'счёт за краем: $cash');
    });
  }

  testWidgets('крупный системный шрифт не сжимает клавиши', (tester) async {
    tester.view.physicalSize = const Size(375 * 3, 667 * 3);
    tester.view.devicePixelRatio = 3.0;
    tester.view.padding = const FakeViewPadding(top: 20 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(app(OperationScreen(store: storeOf())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final cell = tester.getRect(
      find.ancestor(of: find.text('5'), matching: find.byType(InkWell)).first,
    );
    expect(cell.height, greaterThanOrEqualTo(keyMin));
  });
}
