import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mari/app/providers.dart';
import 'package:mari/app/settings.dart';
import 'package:mari/core/money/money.dart';
import 'package:mari/data/db/database.dart';
import 'package:mari/data/repositories/catalog_repository.dart';
import 'package:mari/data/repositories/shop_repository.dart';
import 'package:mari/domain/shop.dart';

const _usd = Currency.usd;
const _zig = Currency.zig;
Price usd(int m) => Price(m, _usd);

Price? _price(dynamic j) => j == null ? null : Price((j as Map)['m'] as int, Currency.fromName(j['c'] as String));
void _same(ParsedLine? got, Map<String, dynamic> want) {
  expect(got, isNotNull);
  expect((got!.name, got.qtyMilli, got.unit, got.price), (want['name'], ((want['qty'] as num) * 1000).round(), want['unit'], _price(want['price'])));
}

ShopItem it(String name, {int qty = kOne, int? est, int? act, bool done = false, bool wait = false, bool aside = false}) => ShopItem(
      id: name,
      name: name,
      qtyMilli: qty,
      estimate: est == null ? null : usd(est),
      actual: act == null ? null : usd(act),
      done: done,
      canWait: wait,
      aside: aside,
    );

ShopList list(int budget, List<ShopItem> items, {String id = 'L'}) =>
    ShopList(id: id, name: 'Groceries', budget: usd(budget), createdAt: DateTime(2026, 10, 1), items: items);

final sample = list(1000, [
  it('A', qty: 2000, est: 150, act: 175, done: true),
  it('B', est: 400),
  it('C', est: 500, wait: true),
  it('D', est: 200, wait: true),
  it('E'),
  it('F', est: 9900, aside: true),
]);

ShopList trip(String id, int day, String shop, List<ShopItem> items) => finishList(list(1000, items, id: id), at: DateTime(2026, 9, day), shop: shop).trip;

void main() {
  final fx = jsonDecode(File('test/fixtures/shop.json').readAsStringSync()) as Map<String, dynamic>;

  group('typed and pasted lines mean the same as in the prototype', () {
    for (final j in (fx['lines'] as List).cast<Map<String, dynamic>>()) {
      test('line: ${j['text']}', () => _same(parseShopLine(j['text'] as String, _usd), j));
    }
    test('not items', () {
      for (final t in (fx['notItems'] as List).cast<String>()) {
        expect(parseShopLine(t, _usd), isNull, reason: t);
      }
    });
    test('pastes', () {
      for (final j in (fx['pastes'] as List).cast<Map<String, dynamic>>()) {
        final got = parseShopPaste(j['text'] as String, _usd);
        final want = (j['items'] as List).cast<Map<String, dynamic>>();
        expect(got.length, want.length, reason: j['text'] as String);
        for (final (i, w) in want.indexed) {
          _same(got[i], w);
        }
      }
    });
    test('amounts and aisles', () {
      (fx['amounts'] as Map<String, dynamic>).forEach((k, v) => expect(parseShopAmount(k), v, reason: k));
      (fx['aisles'] as Map<String, dynamic>).forEach((k, v) => expect(aisleOf(k).name, v, reason: k));
    });
    test('an unmarked price is in the currency being used', () => expect(parseShopLine('sugar 45', _zig)!.price, const Price(4500, _zig)));
  });

  group('sums', () {
    test('totals leave out what is set aside', () {
      final t = shopTotals(sample, _usd, 25);
      expect((t.budget, t.basket, t.toGet, t.total, t.left, t.unpriced, t.doneCount, t.leftCount), (1000, 350, 1100, 1450, -450, 1, 1, 4));
    });
    test('mixed currencies meet at the rate', () {
      final l = ShopList(id: 'm', name: 'm', budget: usd(1000), createdAt: DateTime(2026), items: [
        const ShopItem(id: 'a', name: 'A', estimate: Price(2500, _zig)),
        it('B', est: 100),
      ]);
      expect(shopTotals(l, _usd, 25).total, 200);
      expect(shopTotals(l, _zig, 25).total, 5000);
    });
    test('weights round once, to the cent', () => expect(it('A', qty: 1255, est: 199).total(_usd, 25), 250));
    test('quantities read cleanly', () => expect([formatQty(1000), formatQty(1500), formatQty(250), formatQty(10000)], ['1', '1.5', '0.25', '10']));
  });

  group('back under budget', () {
    test('one item that is enough beats two', () {
      final f = fitToBudget(sample, _usd, 25)!;
      expect((f.items.single.name, f.saves, f.enough), ('C', 500, true));
    });
    test('otherwise they add up', () => expect(fitToBudget(sample.copyWith(budget: usd(800)), _usd, 25)!.items.map((i) => i.name), ['C', 'D']));
    test('says when it is not enough', () => expect(fitToBudget(sample.copyWith(budget: usd(100)), _usd, 25)!.enough, isFalse));
    test('nothing to do under budget', () => expect(fitToBudget(sample.copyWith(budget: usd(9000)), _usd, 25), isNull));
  });

  group('price memory, search and packs', () {
    final book = priceBook([
      trip('t1', 1, 'Spar', [it('Bread', est: 100, done: true), it('Milk 1L', est: 150, done: true)]),
      trip('t2', 9, 'OK', [it('Bread', est: 100, act: 120, done: true), it('Brown bread', est: 140, done: true)]),
    ]);
    test('newest price first, lowest known', () {
      final b = book['bread']!;
      expect((b.last.price, b.last.shop, b.lowest(25).shop, b.log.length), (usd(120), 'OK', 'Spar', 2));
    });
    test('looks on the list, then past prices, then common groceries', () {
      final l = list(1000, [it('Bread', est: 110)]);
      final f = findInShop(l, book, '2 bread 1.10');
      expect([f.on.single.name, f.past.single.name, ...f.common], ['Bread', 'Brown bread', 'Bread flour']);
      expect(findInShop(l, book, 'milk').common, isEmpty);
      expect(findInShop(l, book, 'b').on, isEmpty);
    });
    test('adding uses the last price and tops up what is there', () {
      var n = 0;
      String id() => 'n${n++}';
      var l = addToList(list(1000, const []), const ParsedLine(name: 'bread'), book, id).list;
      expect(l.items.single.estimate, usd(120));
      l = addToList(l, ParsedLine(name: 'Bread', qtyMilli: 2000, price: usd(90)), book, id).list;
      expect((l.items.single.qtyMilli, l.items.single.price), (3000, usd(90)));
    });
    test('packs compare across units, never across kinds', () {
      final r = comparePacks((minor: 420, size: 2, unit: PackUnit.l), (minor: 180, size: 750, unit: PackUnit.ml))!;
      expect((r.best, r.unit, r.percent, r.per), (0, PackUnit.l, 13, (210, 240)));
      expect(comparePacks((minor: 1, size: 1, unit: PackUnit.kg), (minor: 1, size: 1, unit: PackUnit.l)), isNull);
    });
    test('a copied list pastes back as the same items', () {
      final text = listAsText(sample, _usd, 25);
      expect(text, contains('[x] 2 A ${Money.format(175, _usd)}'));
      expect(text, isNot(contains('F ')));
      final back = parseShopPaste(text.split('\n').skip(1).join('\n'), _usd);
      expect([for (final l in back) (l.name, l.qtyMilli, l.price)],
          [('A', 2000, usd(175)), ('B', 1000, usd(400)), ('C', 1000, usd(500)), ('D', 1000, usd(200)), ('E', 1000, null)]);
    });
  });

  group('saved on the phone', () {
    late MariDatabase db;
    late ProviderContainer box;
    late ShopController shop;

    setUp(() {
      db = MariDatabase(NativeDatabase.memory());
      box = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings(onboarded: true)),
        clockProvider.overrideWithValue(() => DateTime(2026, 10, 27, 18, 40)),
      ]);
      box.listen(openListsProvider, (_, __) {});
      box.listen(tripsProvider, (_, __) {});
      shop = box.read(shopControllerProvider);
    });
    tearDown(() async {
      box.dispose();
      await db.close();
    });

    Future<List<ShopList>> open() => DriftShopRepository(db).watchOpen().first;
    Future<List<ShopList>> trips() => DriftShopRepository(db).watchTrips().first;
    Future<int> entries() async => (await db.customSelect('SELECT count(*) c FROM entries').getSingle()).read<int>('c');
    Future<void> quiet() => Future<void>.delayed(const Duration(milliseconds: 60));

    test('a list comes back exactly as it was saved', () async {
      await DriftShopRepository(db).put(sample);
      final got = (await open()).single;
      expect((got.id, got.name, got.budget), (sample.id, sample.name, sample.budget));
      for (final (i, w) in sample.items.indexed) {
        final g = got.items[i];
        expect((g.id, g.name, g.qtyMilli, g.unit, g.aisle, g.estimate, g.actual, g.done, g.canWait, g.aside),
            (w.id, w.name, w.qtyMilli, w.unit, w.aisle, w.estimate, w.actual, w.done, w.canWait, w.aside));
      }
    });

    test('adding quickly loses nothing', () async {
      final l = await shop.create(name: 'x', budget: usd(1000));
      await Future.wait([for (final n in ['a', 'b', 'c', 'd']) shop.add(l.id, [ParsedLine(name: 'Item $n')])]);
      expect((await open()).single.items.length, 4);
    });

    test('undoing a removal keeps what was ticked in the meantime', () async {
      await DriftShopRepository(db).put(sample);
      final undo = await shop.removeItem('L', 'B');
      expect((await open()).single.items.map((i) => i.name), isNot(contains('B')));
      await shop.updateItem((await open()).single.items.firstWhere((i) => i.id == 'C').copyWith(done: true));
      undo();
      await quiet();
      final items = (await open()).single.items;
      expect(items.map((i) => i.name), ['A', 'B', 'C', 'D', 'E', 'F']);
      expect(items[2].done, isTrue);
    });

    test('a late undo cannot bring a finished trip back', () async {
      await DriftShopRepository(db).put(sample);
      final undo = await shop.setAside('L', ['C']);
      await shop.finish((await open()).single, shop: '', categoryId: kShopCategory);
      undo();
      await quiet();
      expect(await open(), isEmpty);
    });

    test('finishing makes one record, a trip, and a list of the rest; undo reverses all three', () async {
      await DriftShopRepository(db).put(sample);
      final undo = await shop.finish(sample, shop: 'Spar', categoryId: kShopCategory, restName: 'Next time');
      final t = (await trips()).single;
      expect((t.shop, t.items.single.name, t.entryId != null), ('Spar', 'A', true));
      final e = await db.customSelect('SELECT * FROM entries WHERE id = ?', variables: [Variable.withString(t.entryId!)]).getSingle();
      expect((e.read<int>('amount_minor'), e.read<String>('category_id'), e.read<String>('counterparty')), (350, 'groceries', 'Spar'));
      final rest = (await open()).single;
      expect((rest.name, rest.items.length, rest.items.any((i) => i.aside)), ('Next time', 5, false));

      undo();
      await quiet();
      expect(await entries(), 0);
      expect(await trips(), isEmpty);
      final back = (await open()).single;
      expect((back.id, back.items.length, back.items.last.aside), ('L', 6, true));
    });

    test('an empty basket makes no record', () async {
      final l = list(1000, [it('B', est: 400)]);
      await DriftShopRepository(db).put(l);
      await shop.finish(l, shop: '', categoryId: kShopCategory);
      expect(await entries(), 0);
    });

    test('deleting a list can be undone; deleting all data takes lists too', () async {
      await DriftShopRepository(db).put(sample);
      final undo = await shop.deleteList(sample);
      expect(await open(), isEmpty);
      undo();
      await quiet();
      expect((await open()).single.items.length, 6);
      await db.wipeEverything();
      expect(await open(), isEmpty);
    });
  });

  test('a v2 database gains the shop tables and keeps its records', () async {
    // Build the real tables, then take them back to how v2 left them.
    final dir = Directory.systemTemp.createTempSync('mari');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/v2.sqlite');
    final v2 = MariDatabase(NativeDatabase(file));
    await v2.customStatement("INSERT INTO settings VALUES ('onboarded', 'true')");
    await v2.customStatement('DROP TABLE shop_items');
    await v2.customStatement('DROP TABLE shop_lists');
    await v2.customStatement('PRAGMA user_version = 2');
    await v2.close();

    final db = MariDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect((await SettingsStore(db).readAll())['onboarded'], 'true');
    await DriftShopRepository(db).put(sample);
    expect((await DriftShopRepository(db).watchOpen().first).single.items.length, 6);
  });
}
