// Видеообзор приложения для App Review (15.11.2026).
//
// Apple просит запись работы приложения целиком. Мака нет, поэтому запись
// снимает CI: симулятор iPhone, `xcrun simctl io recordVideo`, а нажимает
// этот сценарий (`.github/workflows/ios-tour-video.yml`).
//
// Аккаунт не нужен: приложение работает и без входа («Пока без аккаунта»),
// база лежит файлом. Сценарий кладёт в этот файл демо-данные до запуска —
// счета, траты и доход за последний месяц, бюджет и цель, — чтобы экраны в
// записи были живыми, а не пустыми. Язык — системный язык симулятора
// (английский), валюта — доллары: запись смотрит ревьюер Apple.
//
// Каждый шаг обёрнут: если какой-то экран не нашёлся, сценарий пишет об этом
// в журнал и идёт дальше, а не обрывает запись на середине.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:togetherly_money/l10n/strings.dart';
import 'package:togetherly_money/main.dart' as app;

/// Дата `YYYY-MM-DD` за [daysAgo] дней до сегодня.
String day(int daysAgo) {
  final d = DateTime.now().subtract(Duration(days: daysAgo));
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Демо-база в том виде, что читает `Database.fromJson`.
Map<String, dynamic> demoDatabase() {
  var n = 0;
  Map<String, dynamic> tx(int daysAgo, String kind, String account, double amount,
      String category, String note) {
    n++;
    // Расход в базе хранится отрицательным числом: с плюсом трата
    // читалась доходом, и «Траты» на главной стояли нулём.
    if (kind == 'expense') amount = -amount;
    return {
      'id': 'demo$n',
      'date': day(daysAgo),
      'kind': kind,
      'account': account,
      'currency': 'USD',
      'amount': amount,
      'amountBase': amount,
      'category': category,
      'note': note,
    };
  }

  return {
    'baseCurrency': 'USD',
    'rates': {'USD': 1.0},
    'accounts': [
      {'name': 'Visa', 'currency': 'USD', 'last4': '4821', 'brand': 'visa'},
      {'name': 'Cash', 'currency': 'USD', 'kind': 'cash'},
      {'name': 'Savings', 'currency': 'USD', 'kind': 'savings'},
    ],
    'categories': [
      {'name': 'Groceries', 'kind': 'expense', 'icon': 'cart'},
      {'name': 'Cafe', 'kind': 'expense', 'icon': 'coffee'},
      {'name': 'Transport', 'kind': 'expense', 'icon': 'bus'},
      {'name': 'Home', 'kind': 'expense', 'icon': 'home'},
      {'name': 'Fun', 'kind': 'expense', 'icon': 'film'},
      {'name': 'Salary', 'kind': 'income', 'icon': 'wallet'},
    ],
    'transactions': [
      tx(0, 'opening', 'Savings', 1200, 'Salary', 'Starting balance'),
      tx(27, 'income', 'Visa', 2400, 'Salary', 'November salary'),
      tx(25, 'expense', 'Visa', 820, 'Home', 'Rent'),
      tx(21, 'expense', 'Visa', 86.40, 'Groceries', 'Weekly shop'),
      tx(18, 'expense', 'Cash', 12.50, 'Cafe', 'Coffee with Anna'),
      tx(16, 'expense', 'Visa', 34.00, 'Transport', 'Metro card'),
      tx(14, 'expense', 'Visa', 64.20, 'Groceries', 'Weekly shop'),
      tx(11, 'expense', 'Visa', 48.00, 'Fun', 'Cinema for two'),
      tx(9, 'expense', 'Cash', 9.80, 'Cafe', 'Breakfast'),
      tx(7, 'expense', 'Visa', 71.35, 'Groceries', 'Weekly shop'),
      tx(5, 'expense', 'Visa', 22.00, 'Transport', 'Taxi'),
      tx(3, 'expense', 'Cash', 15.60, 'Cafe', 'Lunch'),
      tx(2, 'expense', 'Visa', 58.90, 'Groceries', 'Weekly shop'),
      tx(1, 'expense', 'Visa', 35.00, 'Fun', 'Concert tickets'),
    ],
    'budgets': [
      {'category': 'Groceries', 'limit': 320.0, 'currency': 'USD', 'period': 'monthly'},
      {'category': 'Cafe', 'limit': 80.0, 'currency': 'USD', 'period': 'monthly'},
    ],
    'goals': [
      {'name': 'Trip to the sea', 'target': 3000.0, 'currency': 'USD'},
    ],
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Кадры рисуются в настоящем времени: иначе в записи анимации пролетают.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('обзор приложения', (tester) async {
    // Пауза, которую видно на записи: настоящие секунды. Кадры при
    // `fullyLive` рисуются сами; `pump` здесь сталкивался с соседними
    // вызовами тестера («Guarded function conflict»), и шаги срывались.
    Future<void> pause(double seconds) =>
        Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));

    // Плитка ниже края экрана ещё не построена: сперва докрутить до неё.
    Future<void> reveal(Finder target) async {
      final scrollables = find.byType(Scrollable);
      if (target.evaluate().isEmpty && scrollables.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(target, 240, scrollable: scrollables.first, maxScrolls: 20);
      }
      await pause(0.8);
    }

    Future<void> step(String name, Future<void> Function() body) async {
      try {
        await body();
        debugPrint('обзор: $name — ок');
      } catch (e) {
        debugPrint('обзор: $name — пропущен ($e)');
      }
    }

    Future<void> tapFirst(Finder finder) async {
      await tester.tap(finder.first, warnIfMissed: false);
      await pause(0.6);
    }

    // Медленная прокрутка: на записи видно, что ниже, а не прыжок.
    Future<void> scrollDown({int times = 3}) async {
      final scrollables = find.byType(Scrollable);
      if (scrollables.evaluate().isEmpty) return;
      for (var i = 0; i < times; i++) {
        await tester.drag(scrollables.first, const Offset(0, -260), warnIfMissed: false);
        await pause(0.9);
      }
      for (var i = 0; i < times; i++) {
        await tester.drag(scrollables.first, const Offset(0, 260), warnIfMissed: false);
        await pause(0.3);
      }
    }

    Future<void> back() async {
      final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
      await nav.maybePop();
      await pause(1);
    }

    // ── демо-данные до запуска ────────────────────────────────────────────
    final dir = await tester.runAsync(getApplicationDocumentsDirectory);
    await tester.runAsync(() => File('${dir!.path}/orbita.json')
        .writeAsString(jsonEncode(demoDatabase())));

    // Прогон включает запись, как только приложение запустилось на
    // симуляторе; эти секунды — запас, чтобы запись успела стартовать.
    debugPrint('TOUR_START');
    await pause(4);
    app.main();
    await pause(4);

    // ── вход без аккаунта ─────────────────────────────────────────────────
    await step('приветствие', () async {
      await pause(2);
      await tapFirst(find.text(tr('welcomeStart')));
      await pause(1.5);
      await tapFirst(find.text(tr('authSkip')));
      await pause(3);
    });

    // ── главная ───────────────────────────────────────────────────────────
    await step('главная', () async {
      await pause(2);
      await scrollDown(times: 3);
    });

    await step('бюджеты', () async {
      await reveal(find.text(tr('budgets')));
      await tapFirst(find.text(tr('budgets')));
      await pause(2.5);
      await scrollDown(times: 1);
      await back();
    });

    await step('цели', () async {
      await reveal(find.text(tr('goals')));
      await tapFirst(find.text(tr('goals')));
      await pause(2.5);
      await back();
    });

    // ── новая трата ───────────────────────────────────────────────────────
    await step('новая трата', () async {
      await tapFirst(find.byType(FloatingActionButton));
      await pause(1.5);
      for (final key in ['1', '8', '.', '5']) {
        final button = find.text(key);
        if (button.evaluate().isNotEmpty) await tapFirst(button);
      }
      await pause(1);
      await tapFirst(find.text(tr('opPickCategory')));
      await pause(1.2);
      await tapFirst(find.text('Cafe'));
      await pause(1.2);
      await tapFirst(find.text(tr('opSave')));
      await pause(2);
    });

    // ── разделы нижнего меню ──────────────────────────────────────────────
    for (final tab in ['navCategories', 'navStats', 'navLedger', 'navHome']) {
      await step('раздел $tab', () async {
        await tapFirst(find.text(tr(tab)));
        await pause(2.5);
        await scrollDown(times: 2);
      });
    }

    // ── настройки ─────────────────────────────────────────────────────────
    await step('настройки', () async {
      await tapFirst(find.byTooltip(tr('settings')));
      await pause(2);
      await scrollDown(times: 4);
      await back();
    });

    await pause(3);
    debugPrint('TOUR_END');
    await pause(2);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
