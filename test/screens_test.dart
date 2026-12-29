import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mari/app/app.dart';
import 'package:mari/app/settings.dart';
import 'package:mari/core/l10n/language.dart';
import 'package:mari/core/money/money.dart';
import 'package:mari/data/repositories/entry_repository.dart';
import 'package:mari/data/repositories/shop_repository.dart';
import 'package:mari/domain/models.dart';
import 'package:mari/domain/shop.dart';
import 'package:mari/features/shell/shell.dart';
import 'package:mari/features/tree/month_tree_view.dart';
import 'package:mari/widgets/budget_widgets.dart';
import 'package:mari/widgets/keypad.dart';

import 'support/sample_month.dart';

/// Runs the whole app on the sample month and walks the main screens in both
/// themes. Two jobs:
///
///  1. Any layout overflow or exception on a real phone size fails the test.
///  2. Each screen is saved to build/screens/*.png (CI uploads them), so a
///     change to the UI can be looked at without installing a build.
const _phone = Size(390, 844);
const _smallPhone = Size(360, 640);
const _pixelRatio = 2.0;

final _shot = GlobalKey();

/// Real glyphs instead of the test font's boxes, when the Flutter SDK's own
/// copies of Roboto and Material Icons can be found. Without them the test
/// still checks layout; only the pictures are less useful.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;

  Future<ByteData> bytes(File f) async => ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer);

  final roboto = FontLoader('Roboto');
  var any = false;
  for (final name in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    final f = File('${dir.path}/$name');
    if (f.existsSync()) {
      roboto.addFont(bytes(f));
      any = true;
    }
  }
  if (any) await roboto.load();

  // Mari's own display face, from the repo.
  final fraunces = FontLoader('Fraunces');
  for (final name in ['Fraunces-Medium.ttf', 'Fraunces-SemiBold.ttf']) {
    fraunces.addFont(bytes(File('assets/fonts/$name')));
  }
  await fraunces.load();

  final iconFile = File('${dir.path}/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons')..addFont(bytes(iconFile));
    await icons.load();
  }
}

Future<void> _save(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final boundary = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('build/screens/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _settle(WidgetTester tester, [int ms = 2400]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _run(
  WidgetTester tester, {
  required Size size,
  required AppSettings settings,
  required Future<void> Function() body,
  bool withData = true,
  double textScale = 1,
  List<Entry> extra = const [],
  List<ShopList> shop = const [],
}) async {
  tester.view.physicalSize = size * _pixelRatio;
  tester.view.devicePixelRatio = _pixelRatio;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  final db = (await tester.runAsync(() async {
    final db = await openSampleDatabase(withData: withData);
    for (final e in extra) {
      await DriftEntryRepository(db).save(e);
    }
    for (final l in shop) {
      await DriftShopRepository(db).put(l);
    }
    return db;
  }))!;
  await tester.pumpWidget(RepaintBoundary(
    key: _shot,
    child: sampleScope(db, settings: settings, child: const MariApp()),
  ));
  await _settle(tester);
  expect(tester.takeException(), isNull);

  await body();
  expect(tester.takeException(), isNull);

  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 100));
  await db.close();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    muteDeepLinks();
    await _loadFonts();
  });

  testWidgets('light: home, its sheets and every tab', (tester) async {
    await _run(
      tester,
      size: _phone,
      settings: const AppSettings(onboarded: true, themeMode: ThemeMode.light),
      body: () async {
        // The number comes before the tree, and both are on the first screen.
        final hero = tester.getRect(find.text(Money.format(14882, Currency.usd)));
        final tree = tester.getRect(find.byType(MonthTreeView));
        expect(hero.bottom, lessThan(tree.top));
        expect(tree.bottom, lessThan(_phone.height - 80), reason: 'the tree must be visible without scrolling');
        expect(find.byType(PaceTrack), findsOneWidget);
        await _save(tester, 'home-light');

        await tester.tap(find.byIcon(Icons.info_outline_rounded));
        await _settle(tester, 800);
        expect(find.text('What the colours mean'), findsOneWidget);
        await _save(tester, 'leaf-key-light');
        await tester.tap(find.text('Done'));
        await _settle(tester, 800);

        // The bento: today's share and the rate, under the month card.
        expect(find.text('TODAY'), findsWidgets);
        expect(find.text('ZIG RATE'), findsOneWidget);
        await tester.tap(find.text('TODAY').first);
        await _settle(tester, 800);
        await _save(tester, 'day-light');
        await tester.tap(find.text('Done'));
        await _settle(tester, 800);

        await tester.tap(find.text('ZIG RATE'));
        await _settle(tester, 800);
        expect(find.text('Convert'), findsOneWidget);
        await _save(tester, 'convert-light');
        await tester.tap(find.text('Done'));
        await _settle(tester, 800);

        // 18:40 with a leaf today: the evening card asks if that's all.
        await tester.drag(find.byType(ListView).first, const Offset(0, -320));
        await _settle(tester, 600);
        expect(find.text('Close today'), findsOneWidget);
        await _save(tester, 'home-evening-light');
        await tester.tap(find.text("That's all"));
        await _settle(tester, 800);
        expect(find.text('Close today'), findsNothing);
        await tester.drag(find.byType(ListView).first, const Offset(0, 320));
        await _settle(tester, 600);

        // Add: the Again row offers the sample month's repeat payments.
        await tester.tap(find.descendant(of: find.byType(MariTabBar), matching: find.byIcon(Icons.add_rounded)));
        await _settle(tester, 800);
        expect(find.text('AGAIN'), findsOneWidget);
        await _save(tester, 'add-light');
        await tester.tap(find.text('Cancel'));
        await _settle(tester, 800);

        await tester.drag(find.byType(ListView).first, const Offset(0, -520));
        await _settle(tester, 600);
        await _save(tester, 'home-lists-light');

        await tester.drag(find.byType(ListView).first, const Offset(0, 900));
        await _settle(tester, 400);
        await tester.tap(find.byIcon(Icons.receipt_long_rounded));
        await _settle(tester, 800);
        await _save(tester, 'history-light');
        await tester.tap(find.byType(BackButton));
        await _settle(tester, 800);

        for (final tab in ['Budgets', 'Insights']) {
          await tester.tap(find.text(tab).last);
          await _settle(tester, 600);
          expect(tester.takeException(), isNull, reason: '$tab tab');
          await _save(tester, '${tab.toLowerCase()}-light');
        }

        // A finished month opens as its recap card.
        await tester.ensureVisible(find.text('September').last);
        await tester.tap(find.text('September').last);
        await _settle(tester, 600);
        await tester.ensureVisible(find.text('See this season'));
        await _settle(tester, 300);
        await tester.tap(find.text('See this season'));
        await _settle(tester, 900);
        expect(find.text("September's tree"), findsOneWidget);
        await _save(tester, 'season-recap-light');
        await tester.tap(find.text('Done'));
        await _settle(tester, 800);
      },
    );
  });

  testWidgets('dark: home and budgets', (tester) async {
    await _run(
      tester,
      size: _phone,
      settings: const AppSettings(onboarded: true, themeMode: ThemeMode.dark, displayCurrency: Currency.zig),
      body: () async {
        await _save(tester, 'home-dark-zig');
        await tester.tap(find.text('Budgets').last);
        await _settle(tester, 600);
        await _save(tester, 'budgets-dark-zig');
      },
    );
  });

  testWidgets('a first day with nothing logged', (tester) async {
    await _run(
      tester,
      size: _phone,
      withData: false,
      settings: const AppSettings(onboarded: true, themeMode: ThemeMode.light),
      body: () async {
        expect(find.byType(MonthTreeView), findsOneWidget);
        expect(find.byType(PaceTrack), findsNothing, reason: 'no budget, so nothing to pace against');
        await _save(tester, 'home-empty-light');
      },
    );
  });

  testWidgets('over budget: the figure turns copper and the sentence says by how much', (tester) async {
    await _run(
      tester,
      size: _phone,
      settings: const AppSettings(onboarded: true, themeMode: ThemeMode.light),
      extra: [sampleEntry(22, 14, 0, Direction.moneyOut, Currency.usd, 240, 'school', 'Exam fees')],
      body: () async {
        expect(find.text(Money.format(14882 - 24000, Currency.usd)), findsOneWidget);
        expect(find.textContaining('over this month'), findsOneWidget);
        await _save(tester, 'home-over-light');
      },
    );
  });

  Finder inTabs(String text) => find.descendant(of: find.byType(MariTabBar), matching: find.text(text));

  testWidgets('shop: from an empty tab to a finished trip in the month', (tester) async {
    await _run(
      tester,
      size: _phone,
      settings: const AppSettings(onboarded: true, themeMode: ThemeMode.light),
      body: () async {
        await tester.tap(inTabs('Shop'));
        await _settle(tester, 600);
        await _save(tester, 'shop-none-light');
        await tester.tap(find.text('New list'));
        await _settle(tester, 800);
        await _save(tester, 'shop-new-light');

        // No budget, no list.
        await tester.tap(find.text('Start with an empty list'));
        await _settle(tester, 400);
        expect(find.byType(TextField), findsNWidgets(2));
        await tester.enterText(find.byType(TextField).last, '20');
        await tester.tap(find.text('Start with an empty list'));
        await _settle(tester, 900);
        await _save(tester, 'shop-empty-light');

        final add = find.byType(TextField);
        for (final line in ['2 bread 1.10', '1.5kg tomatoes 1.20/kg', 'milk', 'Cooking oil 2L 4.20']) {
          await tester.enterText(add, line);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await _settle(tester, 300);
        }
        await _settle(tester, 700); // the figure counts down to its new value
        // 20.00 - 2.20 - 1.80 - 4.20
        expect(find.text(Money.format(1180, Currency.usd)), findsOneWidget);

        // The box finds what is already there.
        await tester.enterText(add, 'bre');
        await _settle(tester, 300);
        expect(find.text('Bread flour'), findsOneWidget);
        await _save(tester, 'shop-find-light');
        // With the keyboard up the box sits on top of it.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300 * _pixelRatio);
        await _settle(tester, 300);
        final box = tester.getRect(add);
        expect(box.bottom, inInclusiveRange(_phone.height - 340, _phone.height - 300));
        await _save(tester, 'shop-keyboard-light');
        tester.view.resetViewInsets();
        await tester.enterText(add, '');
        await _settle(tester, 300);

        await tester.tap(find.bySemanticsLabel('Bread').first);
        await _settle(tester, 500);
        expect(find.text('Finish shopping'), findsOneWidget);

        // Price it on the keypad and put it in the basket.
        await tester.tap(find.text('Milk'));
        await _settle(tester, 800);
        for (final k in ['1', '.', '5', '0']) {
          await tester.tap(find.descendant(of: find.byType(MariKeypad), matching: find.text(k)));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await _save(tester, 'shop-item-light');
        await tester.tap(find.text('Put in basket'));
        await _settle(tester, 1800);
        await _save(tester, 'shop-basket-light');
        expect(find.text(Money.format(1030, Currency.usd)), findsOneWidget);

        await tester.ensureVisible(find.text('Finish shopping'));
        await _settle(tester, 300);
        await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -120));
        await _settle(tester, 300);
        await tester.tap(find.text('Finish shopping'));
        await _settle(tester, 800);
        await _save(tester, 'shop-finish-light');
        await tester.tap(find.textContaining('Add to October'));
        await _settle(tester, 1600);
        await _save(tester, 'shop-done-light');
        await tester.tap(find.text('Done'));
        await _settle(tester, 800);

        // What wasn't bought is the next list, and the month has the trip.
        expect(find.text('Cooking oil 2L'), findsOneWidget);
        await tester.tap(inTabs('Home'));
        await _settle(tester, 800);
        expect(find.text(Money.format(14882 - 370, Currency.usd)), findsOneWidget);
      },
    );
  });

  final trip = ShopList(
    id: 'trip',
    name: 'Month end shop',
    budget: const Price(6000, Currency.usd),
    createdAt: DateTime(2026, 9, 25),
    finishedAt: DateTime(2026, 9, 26, 11),
    shop: 'OK Mart Avondale',
    items: const [
      ShopItem(id: 't1', name: 'Bread', qtyMilli: 2000, aisle: Aisle.bakery, actual: Price(100, Currency.usd), done: true),
      ShopItem(id: 't2', name: 'Rice 5kg', aisle: Aisle.pantry, actual: Price(720, Currency.usd), done: true),
    ],
  );
  final older = ShopList(
    id: 'older',
    name: 'Top up',
    budget: const Price(500, Currency.usd),
    createdAt: DateTime(2026, 9, 10),
    finishedAt: DateTime(2026, 9, 11, 9),
    items: const [ShopItem(id: 'o1', name: 'Bread', aisle: Aisle.bakery, actual: Price(110, Currency.usd), done: true)],
  );
  final open = ShopList(
    id: 'open',
    name: 'October groceries',
    budget: const Price(3000, Currency.usd),
    createdAt: DateTime(2026, 10, 26),
    items: const [
      ShopItem(id: 'i1', name: 'Mealie meal 10kg', aisle: Aisle.pantry, estimate: Price(650, Currency.usd), actual: Price(680, Currency.usd), done: true),
      ShopItem(id: 'i2', name: 'Cooking oil 2L', aisle: Aisle.pantry, estimate: Price(420, Currency.usd), done: true),
      ShopItem(id: 'i3', name: 'Chicken 2kg', aisle: Aisle.meat, estimate: Price(700, Currency.usd)),
      ShopItem(id: 'i4', name: 'Tomatoes', qtyMilli: 1500, unit: 'kg', aisle: Aisle.fresh, estimate: Price(120, Currency.usd)),
      ShopItem(id: 'i5', name: 'Bread', qtyMilli: 2000, aisle: Aisle.bakery, estimate: Price(110, Currency.usd)),
      ShopItem(id: 'i6', name: 'Washing powder', aisle: Aisle.home, estimate: Price(9000, Currency.zig)),
      ShopItem(id: 'i7', name: 'Chocolate', aisle: Aisle.pantry, estimate: Price(480, Currency.usd), canWait: true),
      ShopItem(id: 'i8', name: 'Mazoe', aisle: Aisle.drinks, estimate: Price(300, Currency.usd), aside: true),
      ShopItem(id: 'i9', name: 'Milk 1L', aisle: Aisle.dairy),
    ],
  );

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('shop, ${mode.name}: over budget, leave one, undo, prices and trips', (tester) async {
      await _run(
        tester,
        size: _phone,
        settings: AppSettings(onboarded: true, themeMode: mode),
        shop: [older, trip, open],
        body: () async {
          await tester.tap(inTabs('Shop'));
          await _settle(tester, 800);
          expect(find.text('Leave for next time'), findsOneWidget);
          await _save(tester, 'shop-over-${mode.name}');
          await tester.tap(find.text('Leave for next time'));
          await _settle(tester, 600);
          expect(find.text('Leave for next time'), findsNothing);
          await _save(tester, 'shop-fits-${mode.name}');
          // The message offers Undo, clear of the add box, and goes by itself.
          final undo = tester.getRect(find.text('Undo'));
          expect(undo.bottom, lessThan(tester.getRect(find.byType(TextField)).top));
          await _settle(tester, 7000);
          expect(find.text('Undo'), findsNothing);

          await tester.tap(find.byIcon(Icons.sell_outlined));
          await _settle(tester, 800);
          expect(find.text('Rice 5kg'), findsOneWidget);
          await _save(tester, 'shop-prices-${mode.name}');
          await tester.tap(find.text('Bread'));
          await _settle(tester, 800);
          await _save(tester, 'shop-price-${mode.name}');
          await tester.tap(find.text('Done'));
          await _settle(tester, 800);

          await tester.tap(find.text('Compare'));
          await _settle(tester, 400);
          final f = find.byType(TextField);
          for (final (i, v) in ['4.20', '2', '6.00', '4'].indexed) {
            await tester.enterText(f.at(i), v);
          }
          await _settle(tester, 400);
          expect(find.textContaining('29%'), findsOneWidget);
          await _save(tester, 'shop-compare-${mode.name}');

          await tester.tap(find.text('Trips'));
          await _settle(tester, 400);
          await _save(tester, 'shop-trips-${mode.name}');
          await tester.tap(find.text('Month end shop'));
          await _settle(tester, 800);
          await _save(tester, 'shop-trip-${mode.name}');
          await tester.tap(find.text('Shop this again'));
          await _settle(tester, 1200);
          expect(find.text('Month end shop'), findsOneWidget);
          expect(find.text('Rice 5kg'), findsOneWidget);
        },
      );
    });
  }

  testWidgets('shop: small phone, largest text, every sheet', (tester) async {
    await _run(
      tester,
      size: _smallPhone,
      textScale: 2,
      settings: const AppSettings(onboarded: true, themeMode: ThemeMode.light, displayCurrency: Currency.zig),
      shop: [older, trip, open],
      body: () async {
        void ok(String what) => expect(tester.takeException(), isNull, reason: what);
        await tester.tap(inTabs('Shop'));
        await _settle(tester, 800);
        await _save(tester, 'shop-small-large-text');
        ok('list');
        await tester.enterText(find.byType(TextField), '2 bread 30');
        await _settle(tester, 300);
        await _save(tester, 'shop-small-find');
        ok('find');
        await tester.enterText(find.byType(TextField), '');
        await _settle(tester, 300);
        for (final (label, name) in [('Trips and prices', 'prices'), ('List options', 'options')]) {
          final icon = name == 'prices' ? Icons.sell_outlined : Icons.more_horiz_rounded;
          await tester.tap(find.byIcon(icon));
          await _settle(tester, 800);
          ok(label);
          if (name == 'prices') {
            for (final t in ['Trips', 'Compare']) {
              await tester.tap(find.text(t));
              await _settle(tester, 400);
              ok(t);
            }
            await _save(tester, 'shop-small-compare');
            await tester.tap(find.byType(BackButton));
          } else {
            await _save(tester, 'shop-small-options');
            await tester.tap(find.text('Edit list'));
            await _settle(tester, 800);
            ok('edit');
            await tester.tap(find.text('Cancel').last);
          }
          await _settle(tester, 800);
        }
        await tester.tap(find.text('October groceries'));
        await _settle(tester, 800);
        ok('lists');
        await tester.tap(find.text('New list'));
        await _settle(tester, 900);
        ok('new');
        await _save(tester, 'shop-small-new');
        await tester.tap(find.text('Cancel'));
        await _settle(tester, 800);

        await tester.ensureVisible(find.text('Chicken 2kg'));
        await _settle(tester, 300);
        await tester.tap(find.text('Chicken 2kg'));
        await _settle(tester, 800);
        ok('item');
        await _save(tester, 'shop-small-item');
        await tester.tap(find.text('Cancel'));
        await _settle(tester, 800);
        await tester.ensureVisible(find.text('Finish shopping'));
        await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -140));
        await _settle(tester, 400);
        await _save(tester, 'shop-small-rows');
        await tester.tap(find.text('Finish shopping'));
        await _settle(tester, 800);
        ok('finish');
        await _save(tester, 'shop-small-finish');
      },
    );
  });

  for (final lang in AppLanguage.values) {
    testWidgets('small phone, largest text, ${lang.name}: nothing overflows', (tester) async {
      await _run(
        tester,
        size: _smallPhone,
        textScale: 2, // the app clamps this to kMaxTextScale
        settings: AppSettings(onboarded: true, themeMode: ThemeMode.light, language: lang, displayCurrency: Currency.zig),
        body: () async {
          await _save(tester, 'home-small-large-text-${lang.name}');
          await tester.drag(find.byType(ListView).first, const Offset(0, -600));
          await _settle(tester, 400);
          expect(tester.takeException(), isNull, reason: 'home lists');
          for (final icon in [Icons.shopping_basket_outlined, Icons.pie_chart_outline_rounded, Icons.insights_outlined]) {
            await tester.tap(find.byIcon(icon).last);
            await _settle(tester, 600);
            expect(tester.takeException(), isNull, reason: 'tab $icon');
          }
        },
      );
    });
  }
}
