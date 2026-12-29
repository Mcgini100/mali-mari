import '../core/money/money.dart';

/// Shop: plan a list against a budget, tick things off in the store, and keep
/// what was paid. Pure functions and immutable models. The reference is
/// tool/shop_reference.js; both read test/fixtures/shop.json, so they agree on
/// what a typed or pasted line means.

/// Where a thing is found in a shop. Decides its colour and shape on the shelf.
enum Aisle {
  fresh,
  meat,
  dairy,
  bakery,
  home,
  care,
  drinks,
  pantry,
  other;

  static Aisle fromDb(String v) => Aisle.values.firstWhere((a) => a.name == v, orElse: () => Aisle.other);
}

/// A price for one of something, in the currency it was given in.
class Price {
  const Price(this.minor, this.currency);
  final int minor;
  final Currency currency;

  int inCurrency(Currency c, double rate) => Money.convert(minor, currency, c, rate);

  @override
  bool operator ==(Object other) => other is Price && other.minor == minor && other.currency == currency;

  @override
  int get hashCode => Object.hash(minor, currency);

  @override
  String toString() => Money.format(minor, currency);
}

/// Quantities are whole thousandths (1.5 kg is 1500), for the same reason
/// money is whole cents.
const int kOne = 1000;

class ShopItem {
  const ShopItem({
    required this.id,
    required this.name,
    this.qtyMilli = kOne,
    this.unit = '',
    this.aisle = Aisle.other,
    this.estimate,
    this.actual,
    this.done = false,
    this.canWait = false,
    this.aside = false,
  });

  final String id;
  final String name;
  final int qtyMilli;

  /// 'kg', 'l', 'g' for things sold by weight or volume, otherwise empty.
  final String unit;
  final Aisle aisle;

  /// What it was expected to cost, and what the shelf said.
  final Price? estimate;
  final Price? actual;

  /// In the basket.
  final bool done;

  /// The person said this one can wait if money is tight.
  final bool canWait;

  /// Left for next time: kept, but not counted.
  final bool aside;

  Price? get price => actual ?? estimate;

  int total(Currency c, double rate) => _times(price, c, rate);
  int planned(Currency c, double rate) => _times(estimate, c, rate);

  /// One rounding, at the end: weight times price times rate.
  int _times(Price? p, Currency c, double rate) {
    if (p == null) return 0;
    final m = p.minor * qtyMilli / kOne;
    if (p.currency == c) return m.round();
    if (rate <= 0) return 0;
    return (c == Currency.zig ? m * rate : m / rate).round();
  }

  ShopItem copyWith({
    String? id,
    String? name,
    int? qtyMilli,
    Aisle? aisle,
    Price? Function()? estimate,
    Price? Function()? actual,
    bool? done,
    bool? canWait,
    bool? aside,
  }) =>
      ShopItem(
        id: id ?? this.id,
        name: name ?? this.name,
        qtyMilli: qtyMilli ?? this.qtyMilli,
        unit: unit,
        aisle: aisle ?? this.aisle,
        estimate: estimate == null ? this.estimate : estimate(),
        actual: actual == null ? this.actual : actual(),
        done: done ?? this.done,
        canWait: canWait ?? this.canWait,
        aside: aside ?? this.aside,
      );
}

/// A list while it is open; a trip once [finishedAt] is set.
class ShopList {
  const ShopList({
    required this.id,
    required this.name,
    required this.budget,
    required this.createdAt,
    this.items = const [],
    this.finishedAt,
    this.shop = '',
    this.entryId,
  });

  final String id;
  final String name;
  final Price budget;
  final DateTime createdAt;
  final List<ShopItem> items;
  final DateTime? finishedAt;
  final String shop;

  /// The record this trip made in the month, if it had a total.
  final String? entryId;

  ShopList copyWith({String? id, String? name, Price? budget, DateTime? createdAt, List<ShopItem>? items}) => ShopList(
        id: id ?? this.id,
        name: name ?? this.name,
        budget: budget ?? this.budget,
        createdAt: createdAt ?? this.createdAt,
        items: items ?? this.items,
        finishedAt: finishedAt,
        shop: shop,
        entryId: entryId,
      );

  int total(Currency c, double rate) => items.fold(0, (s, i) => i.aside ? s : s + i.total(c, rate));
}

class ShopTotals {
  const ShopTotals({required this.budget, required this.basket, required this.toGet, required this.unpriced, required this.doneCount, required this.leftCount});

  final int budget;
  final int basket;
  final int toGet;

  /// Counted items with no price yet, so the total is known to be low.
  final int unpriced;
  final int doneCount;
  final int leftCount;

  int get total => basket + toGet;

  /// What is left if everything on the list is bought.
  int get left => budget - total;
  bool get isOver => left < 0;
}

ShopTotals shopTotals(ShopList list, Currency c, double rate) {
  var basket = 0, toGet = 0, unpriced = 0, done = 0, left = 0;
  for (final i in list.items) {
    if (i.aside) continue;
    if (i.done) {
      basket += i.total(c, rate);
      done++;
    } else {
      toGet += i.total(c, rate);
      left++;
    }
    if (i.price == null) unpriced++;
  }
  return ShopTotals(budget: list.budget.inCurrency(c, rate), basket: basket, toGet: toGet, unpriced: unpriced, doneCount: done, leftCount: left);
}

class ShopFit {
  const ShopFit(this.items, this.saves, this.enough);
  final List<ShopItem> items;
  final int saves;
  final bool enough;
}

/// The smallest set of "can wait" items that brings the list back under
/// budget, or null when it already is, or when nothing can wait.
ShopFit? fitToBudget(ShopList list, Currency c, double rate) {
  final over = -shopTotals(list, c, rate).left;
  if (over <= 0) return null;
  final cands = [
    for (final i in list.items)
      if (i.canWait && !i.done && !i.aside && i.total(c, rate) > 0) (i, i.total(c, rate)),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  for (final x in cands) {
    if (x.$2 >= over) return ShopFit([x.$1], x.$2, true);
  }
  final pick = <ShopItem>[];
  var sum = 0;
  for (final x in cands.reversed) {
    if (sum >= over) break;
    pick.add(x.$1);
    sum += x.$2;
  }
  return pick.isEmpty ? null : ShopFit(pick, sum, sum >= over);
}

// ------------------------------------------------------------------ typing

class ParsedLine {
  const ParsedLine({required this.name, this.qtyMilli = kOne, this.unit = '', this.price});
  final String name;
  final int qtyMilli;
  final String unit;
  final Price? price;
}

RegExp _re(String p) => RegExp(p, caseSensitive: false, unicode: true);

final _letter = _re(r'\p{L}');
const _units = 'kg|g|l|lt|ltr|ml|pack|pk|pcs|doz';

/// "1 234.50", "1,234.50", "2,5" or "US$2" in minor units, or null.
int? parseShopAmount(String input) {
  var t = input.replaceAll(_re(r'us\$|usd|zig|zwg|\$'), '').replaceAll(RegExp(r'\s'), '');
  t = RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(t) ? t.replaceAll(',', '') : t.replaceFirst(',', '.');
  if (!RegExp(r'^(\d+\.?\d*|\.\d+)$').hasMatch(t)) return null;
  final v = double.parse(t.startsWith('.') ? '0$t' : t.endsWith('.') ? '${t}0' : t);
  final minor = (v * 100).round();
  return minor <= 99999999 ? minor : null;
}

/// The form names are compared in: lower case, words and digits only.
String shopKey(String name) => name.toLowerCase().replaceAll(_re(r'[^\p{L}\p{N}]+'), ' ').trim();

String _tidy(String s) {
  final t = s
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s\-–•*,.:]+|[\s\-–,:=@]+$'), '')
      .trim();
  if (t.isEmpty) return '';
  final cut = t.length > 60 ? t.substring(0, 60) : t;
  return cut[0].toUpperCase() + cut.substring(1);
}

/// One typed line. "2 bread 1.10", "bread x2 @ 1.10", "mealie meal 10kg 6.50",
/// "1.5kg tomatoes 1.20/kg", "sugar zig 45". Null when there is no name.
ParsedLine? parseShopLine(String text, Currency typing) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim().replaceFirst(RegExp(r'^[\s\-–•*]*(?:\[[ xX]?\]\s*)?(?=\S)'), '').trim();
  var s = ' $flat ';
  if (!_letter.hasMatch(s)) return null;

  var qty = 1.0;
  var hadQty = false;
  var unit = '';
  int? price;
  var currency = typing;
  double number(String v) => double.parse(v.replaceAll(',', '.'));

  // Price per unit, which also turns a weight into the quantity.
  var m = _re(r'(us\$|usd|zig|zwg|\$)?\s?(\d+(?:[.,]\d+)?)\s?(?:/|per )\s?(kg|l|g) ').firstMatch(s);
  if (m != null) {
    price = parseShopAmount(m[2]!);
    if (m[1] != null) currency = m[1]!.toLowerCase().contains('z') ? Currency.zig : Currency.usd;
    unit = m[3]!.toLowerCase();
    s = s.replaceFirst(m[0]!, ' ');
    final w = _re(' (\\d+(?:[.,]\\d+)?)\\s?$unit ').firstMatch(s);
    if (w != null) {
      qty = number(w[1]!);
      hadQty = true;
      s = s.replaceFirst(w[0]!, ' ');
    }
  }
  // "x2" or "2x".
  m = _re(r' (?:x|×)\s?(\d+(?:\.\d+)?) ').firstMatch(s) ?? _re(r' (\d+(?:\.\d+)?)\s?(?:x|×) ').firstMatch(s);
  if (!hadQty && m != null) {
    qty = number(m[1]!);
    hadQty = true;
    s = s.replaceFirst(m[0]!, ' ');
  }
  // A leading count, but not a size such as "10kg" or "2 l".
  m = _re('^ (\\d+(?:\\.\\d+)?) (?!(?:$_units) )(?=.*\\p{L})').firstMatch(s);
  if (!hadQty && m != null) {
    qty = number(m[1]!);
    hadQty = true;
    s = ' ${s.substring(m[0]!.length)}';
  }
  // A marked price anywhere, then a bare number at the end.
  if (price == null) {
    m = _re(r'(us\$|usd|zig|zwg|\$|@)\s?(us\$|zig|\$)?\s?(\d[\d,]*(?:\.\d+)?) ').firstMatch(s);
    if (m != null) {
      final mark = '${m[1]}${m[2] ?? ''}'.toLowerCase();
      if (mark.contains('z')) {
        currency = Currency.zig;
      } else if (mark.contains('u') || mark.contains(r'$')) {
        currency = Currency.usd;
      }
      price = parseShopAmount(m[3]!);
      s = s.replaceFirst(m[0]!, ' ');
    } else {
      m = RegExp(r' (\d[\d,]*(?:\.\d+)?) $').firstMatch(s);
      if (m != null) {
        price = parseShopAmount(m[1]!);
        s = '${s.substring(0, m.start)} ';
      }
    }
  }
  final name = _tidy(s);
  final milli = (qty * kOne).round();
  if (name.isEmpty || milli <= 0 || qty > 9999) return null;
  return ParsedLine(name: name, qtyMilli: milli, unit: unit, price: price == null ? null : Price(price, currency));
}

/// Rows from a note or a spreadsheet: name, then quantity, price and total in
/// whichever of the usual orders. Headings and totals are skipped.
List<ParsedLine> parseShopPaste(String text, Currency typing) {
  final out = <ParsedLine>[];
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('=') || _re(r'^(grand |sub ?)?total\b').hasMatch(line)) continue;
    final List<String> split;
    if (line.contains('\t')) {
      split = line.split('\t');
    } else if (line.contains(';')) {
      split = line.split(';');
    } else if (_re(r'\p{L}[^,]*,').hasMatch(line)) {
      split = line.split(RegExp(r',(?!\d{3}\b)'));
    } else {
      split = [line];
    }
    final cells = [for (final x in split) if (x.trim().isNotEmpty) x.trim()];
    if (cells.length == 1) {
      final p = parseShopLine(line, typing);
      if (p != null) out.add(p);
      continue;
    }
    final at = cells.indexWhere((x) => _letter.hasMatch(x) && parseShopAmount(x) == null);
    if (at < 0) continue;
    final nums = <({int minor, Currency currency, bool marked})>[];
    for (var i = 0; i < cells.length; i++) {
      if (i == at) continue;
      final minor = parseShopAmount(cells[i]);
      if (minor == null) continue;
      nums.add((
        minor: minor,
        currency: _re('zig|zwg').hasMatch(cells[i]) ? Currency.zig : (_re(r'\$|usd').hasMatch(cells[i]) ? Currency.usd : typing),
        marked: _re(r'[$.]|zig|usd').hasMatch(cells[i]),
      ));
    }
    final name = _tidy(cells[at]);
    if (name.isEmpty) continue;
    if (nums.isEmpty) {
      if (!_re('^(item|name|product|description)').hasMatch(cells[at])) out.add(ParsedLine(name: name));
      continue;
    }
    var milli = kOne;
    var price = nums.first;
    if (nums.length > 1) {
      final flip = nums[0].marked && !nums[1].marked;
      milli = (flip ? nums[1] : nums[0]).minor * 10;
      price = flip ? nums[0] : nums[1];
    }
    if (milli > 0) out.add(ParsedLine(name: name, qtyMilli: milli, price: Price(price.minor, price.currency)));
  }
  return out;
}

/// "2", "1.5": a quantity with no trailing zeros.
String formatQty(int milli) {
  final s = (milli / kOne).toStringAsFixed(3);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

final List<(Aisle, RegExp)> _aisles = [
  (Aisle.fresh, _re(r'tomato|onion|potato|cabbage|covo|rape|veg|fruit|banana|apple|orange|avocado|carrot|garlic|lemon|spinach|pepper\b|butternut|greens')),
  (Aisle.meat, _re(r'beef|chicken|pork|fish|kapenta|matemba|mince|sausage|boerewors|meat|bacon|liver|polony')),
  (Aisle.dairy, _re(r'milk|egg|cheese|yog|(?<!peanut )butter\b|margarine|lacto|cream')),
  (Aisle.bakery, _re(r'bread|bun|roll|cake|scone|loaf|biscuit')),
  (Aisle.home, _re(r'soap|washing|bleach|candle|detergent|sponge|bin bag|battery|bulb|foil|polish|toilet|tissue|cleaner')),
  (Aisle.care, _re(r'toothpaste|shampoo|lotion|deodorant|pads|nappies|diaper|vaseline|razor|sunscreen')),
  (Aisle.drinks, _re(r'juice|water|coke|cola|drink|mazoe|beer|wine|tea\b|coffee|cocoa|soda')),
  (Aisle.pantry, _re(r'meal|rice|sugar|salt|oil|flour|pasta|spaghetti|beans|peanut|cereal|oats|sauce|spice|jam|soup|samp|matches|sweets|chocolate|crisps|snack|honey')),
];

Aisle aisleOf(String name) {
  for (final (aisle, re) in _aisles) {
    if (re.hasMatch(name)) return aisle;
  }
  return Aisle.other;
}

// ------------------------------------------------------------ price memory

class PricePoint {
  const PricePoint({required this.price, required this.at, required this.shop});
  final Price price;
  final DateTime at;
  final String shop;
}

class PriceMemory {
  const PriceMemory({required this.name, required this.aisle, required this.log});
  final String name;
  final Aisle aisle;

  /// Newest first, never empty.
  final List<PricePoint> log;
  PricePoint get last => log.first;

  PricePoint lowest(double rate) =>
      log.reduce((a, b) => b.price.inCurrency(Currency.usd, rate) < a.price.inCurrency(Currency.usd, rate) ? b : a);
}

/// What was paid for each thing, from finished trips. Keyed by [shopKey].
Map<String, PriceMemory> priceBook(Iterable<ShopList> trips) {
  final sorted = trips.where((t) => t.finishedAt != null).toList()..sort((a, b) => b.finishedAt!.compareTo(a.finishedAt!));
  final logs = <String, List<PricePoint>>{};
  final newest = <String, ShopItem>{};
  for (final t in sorted) {
    for (final i in t.items) {
      final p = i.price;
      if (p == null) continue;
      final k = shopKey(i.name);
      newest.putIfAbsent(k, () => i);
      logs.putIfAbsent(k, () => []).add(PricePoint(price: p, at: t.finishedAt!, shop: t.shop));
    }
  }
  return {for (final e in logs.entries) e.key: PriceMemory(name: newest[e.key]!.name, aisle: newest[e.key]!.aisle, log: e.value)};
}

/// Common groceries, so search works before there is any history. Names only.
const List<String> kCommonGroceries = [
  'Apples', 'Avocados', 'Baby wipes', 'Bacon', 'Baked beans', 'Bananas', 'Batteries', 'Beef', 'Biscuits', 'Bleach', //
  'Boerewors', 'Bread', 'Bread flour', 'Buns', 'Butter', 'Butternut', 'Cabbage', 'Candles', 'Carrots', 'Cereal', //
  'Cheese', 'Chicken', 'Chocolate', 'Coffee', 'Cooking oil', 'Covo', 'Crisps', 'Deodorant', 'Dish soap', 'Dried beans', //
  'Eggs', 'Fish', 'Garlic', 'Green peppers', 'Honey', 'Jam', 'Kapenta', 'Lemons', 'Light bulbs', 'Lotion', //
  'Margarine', 'Matches', 'Matemba', 'Mazoe', 'Mealie meal', 'Milk', 'Mince', 'Nappies', 'Oats', 'Onions', //
  'Orange juice', 'Oranges', 'Pasta', 'Peanut butter', 'Polony', 'Pork', 'Potatoes', 'Rape', 'Rice', 'Salt', //
  'Sanitary pads', 'Sausages', 'Shampoo', 'Soap', 'Soup', 'Spinach', 'Sugar', 'Sweets', 'Tea bags', 'Tinned fish', //
  'Toilet paper', 'Tomato sauce', 'Tomatoes', 'Toothpaste', 'Washing powder', 'Water', 'Yoghurt',
];

class ShopMatches {
  const ShopMatches({this.on = const [], this.past = const [], this.common = const []});
  final List<ShopItem> on;
  final List<PriceMemory> past;
  final List<String> common;
}

String _term(String q) =>
    shopKey(q.replaceAll(RegExp(r'\d+([.,]\d+)?'), ' ').replaceAll(_re(r'\bzig\b|us\$|\$|@|\bx\b'), ' '));

int? _rank(String name, String k) {
  final t = shopKey(name);
  if (t.startsWith(k)) return 0;
  return t.contains(' $k') ? 1 : null;
}

/// One search, three places: this list, things bought before, common
/// groceries. No name appears twice.
ShopMatches findInShop(ShopList list, Map<String, PriceMemory> book, String query, {int limit = 3}) {
  final k = _term(query);
  if (k.length < 2) return const ShopMatches();

  List<T> ranked<T>(Iterable<T> all, String Function(T) name, [int Function(T, T)? then]) {
    final hits = [
      for (final (n, x) in all.indexed)
        if (_rank(name(x), k) case final r?) (r, n, x),
    ]..sort((a, b) {
        final byRank = a.$1.compareTo(b.$1);
        if (byRank != 0) return byRank;
        final other = then?.call(a.$3, b.$3) ?? 0;
        return other != 0 ? other : a.$2.compareTo(b.$2);
      });
    return [for (final h in hits) h.$3];
  }

  final here = {for (final i in list.items) shopKey(i.name)};
  final on = ranked(list.items, (i) => i.name).take(limit).toList();
  final past = ranked(book.values.where((p) => !here.contains(shopKey(p.name))), (p) => p.name, (a, b) {
    final byCount = b.log.length.compareTo(a.log.length);
    return byCount != 0 ? byCount : a.name.compareTo(b.name);
  }).take(limit).toList();
  final seen = {...here, ...book.keys};
  bool known(String n) => seen.any((s) => s == shopKey(n) || s.startsWith('${shopKey(n)} '));
  final room = limit + 1 - on.length - past.length;
  final common = ranked(kCommonGroceries.where((n) => !known(n)), (n) => n).take(room < 0 ? 0 : room).toList();
  return ShopMatches(on: on, past: past, common: common);
}

// ------------------------------------------------------------ changing lists

/// [list] with [line] on it. The same thing still to get is topped up; with
/// no price typed, the last one paid is used.
({ShopList list, ShopItem item}) addToList(ShopList list, ParsedLine line, Map<String, PriceMemory> book, String Function() newId) {
  final k = shopKey(line.name);
  final at = list.items.indexWhere((i) => shopKey(i.name) == k && !i.done && !i.aside && i.unit == line.unit);
  if (at >= 0) {
    final old = list.items[at];
    final merged = old.copyWith(
      qtyMilli: old.qtyMilli + line.qtyMilli,
      estimate: line.price == null ? null : () => line.price,
      actual: line.price == null ? null : () => null,
    );
    return (list: list.copyWith(items: [...list.items]..[at] = merged), item: merged);
  }
  final known = book[k];
  final item = ShopItem(
    id: newId(),
    name: line.name,
    qtyMilli: line.qtyMilli,
    unit: line.unit,
    aisle: known?.aisle ?? aisleOf(line.name),
    estimate: line.price ?? known?.last.price,
  );
  return (list: list.copyWith(items: [item, ...list.items]), item: item);
}

/// What a finished trip bought, as a fresh list to get again.
List<ShopItem> toBuyAgain(ShopList trip, String Function() newId) => [
      for (final i in trip.items)
        ShopItem(id: newId(), name: i.name, qtyMilli: i.qtyMilli, unit: i.unit, aisle: i.aisle, estimate: i.price),
    ];

/// The finished trip (only what was bought) and what is left over.
({ShopList trip, List<ShopItem> rest}) finishList(ShopList list, {required DateTime at, required String shop, String? entryId}) => (
      trip: ShopList(
        id: list.id,
        name: list.name,
        budget: list.budget,
        createdAt: list.createdAt,
        items: [for (final i in list.items) if (i.done && !i.aside) i],
        finishedAt: at,
        shop: shop,
        entryId: entryId,
      ),
      rest: [for (final i in list.items) if (!i.done || i.aside) i.copyWith(aside: false)],
    );

/// The list as text, for WhatsApp or a note.
String listAsText(ShopList list, Currency c, double rate) {
  final b = StringBuffer()..writeln('${list.name} (${Money.format(list.budget.inCurrency(c, rate), c)})');
  for (final i in list.items) {
    if (i.aside) continue;
    final qty = i.qtyMilli == kOne && i.unit.isEmpty ? '' : '${formatQty(i.qtyMilli)}${i.unit} ';
    final p = i.price;
    b.writeln('${i.done ? '[x]' : '[ ]'} $qty${i.name}${p == null ? '' : ' ${Money.format(p.inCurrency(c, rate), c)}'}');
  }
  b.write('= ${Money.format(list.total(c, rate), c)}');
  return b.toString();
}

// ------------------------------------------------------------- pack sizes

enum PackUnit {
  kg,
  g,
  l,
  ml,
  each;

  (PackUnit, double) get base => switch (this) {
        PackUnit.g => (PackUnit.kg, 0.001),
        PackUnit.ml => (PackUnit.l, 0.001),
        _ => (this, 1),
      };
}

class PackResult {
  const PackResult({required this.unit, required this.per, required this.best, required this.percent});
  final PackUnit unit;

  /// Minor units per [unit], for each pack.
  final (int, int) per;

  /// 0, 1, or -1 when they are the same value.
  final int best;
  final int percent;
}

/// Which of two packs is better value, or null when they can't be compared.
PackResult? comparePacks(({int minor, double size, PackUnit unit}) a, ({int minor, double size, PackUnit unit}) b) {
  if (a.minor <= 0 || b.minor <= 0 || a.size <= 0 || b.size <= 0) return null;
  final (ua, fa) = a.unit.base;
  final (ub, fb) = b.unit.base;
  if (ua != ub) return null;
  final p = a.minor / (a.size * fa), q = b.minor / (b.size * fb);
  final hi = p > q ? p : q;
  return PackResult(
    unit: ua,
    per: (p.round(), q.round()),
    best: (p - q).abs() < 1e-9 ? -1 : (p < q ? 0 : 1),
    percent: ((p - q).abs() / hi * 100).round(),
  );
}
