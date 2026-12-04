import 'dart:convert';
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
import 'package:mari/domain/models.dart';
import 'package:mari/features/shell/shell.dart';
import 'package:mari/features/tree/month_tree_view.dart';
import 'package:mari/widgets/budget_widgets.dart';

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
    // TEMP(v4 review): small copy in the log, since artifacts can't be fetched from the review machine.
    final small = await boundary.toImage(pixelRatio: 1);
    final sd = await small.toByteData(format: ui.ImageByteFormat.png);
    small.dispose();
    stdout.writeln('SCREENSHOT $name ${base64Encode(sd!.buffer.asUint8List())}');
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

        for (final tab in ['History', 'Budgets', 'Insights']) {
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
          for (final icon in [Icons.receipt_long_outlined, Icons.pie_chart_outline_rounded, Icons.insights_outlined]) {
            await tester.tap(find.byIcon(icon).last);
            await _settle(tester, 600);
            expect(tester.takeException(), isNull, reason: 'tab $icon');
          }
        },
      );
    });
  }
}
