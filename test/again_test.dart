import 'package:flutter_test/flutter_test.dart';
import 'package:mari/app/settings.dart';
import 'package:mari/core/money/money.dart';
import 'package:mari/data/seed/default_categories.dart';
import 'package:mari/domain/again.dart';
import 'package:mari/domain/models.dart';
import 'package:mari/widgets/keypad.dart';

final cats = {for (final c in defaultCategories) c.id: c};
var _n = 0;

Entry pay(int day, double amount, String cat, String who,
    {Currency cur = Currency.usd, Direction dir = Direction.moneyOut, EntryStatus status = EntryStatus.confirmed}) {
  final minor = (amount * 100).round();
  final eq = Money.equivalents(minor, cur, 26.66);
  final at = DateTime(2026, 10, day, 8);
  return Entry(
    id: 'a${_n++}',
    amountMinor: minor,
    currency: cur,
    usdMinor: eq.usd,
    zigMinor: eq.zig,
    rateUsed: 26.66,
    direction: dir,
    categoryId: cat,
    note: '',
    counterparty: who,
    occurredAt: at,
    source: EntrySource.manual,
    rawSourceText: null,
    status: status,
    sourceRef: null,
    createdAt: at,
  );
}

void main() {
  test('Again offers repeat payments, most frequent first, then most recent', () {
    final items = againItems([
      pay(1, 2, 'transport', 'Kombi to town'),
      pay(3, 2, 'transport', 'kombi to town '),
      pay(8, 2, 'transport', 'Kombi to town'),
      pay(4, 30, 'airtime', 'Econet bundle', cur: Currency.zig),
      pay(9, 30, 'airtime', 'Econet bundle', cur: Currency.zig),
      pay(10, 41, 'groceries', 'OK Zimbabwe'),
    ], cats);
    expect(items.map((x) => x.categoryId), ['transport', 'airtime', 'groceries']);
    expect(items.first.times, 3, reason: 'case and spacing in the name do not split a payment');
    expect(items[1].currency, Currency.zig);
    expect(items.first.amountMinor, 200);
  });

  test('Again leaves out income, transfers, fee lines and records still to review', () {
    final items = againItems([
      pay(1, 850, 'salary', 'Salary', dir: Direction.moneyIn),
      pay(2, 50, 'cash_out', 'Agent'),
      pay(3, 0.5, 'fees', 'EcoCash fee'),
      pay(4, 12, 'groceries', 'Spar', status: EntryStatus.pendingReview),
    ], cats);
    expect(items, isEmpty);
  });

  test('Again keeps at most the limit', () {
    final items = againItems([for (var i = 1; i <= 10; i++) pay(i, i.toDouble(), 'groceries', 'Shop $i')], cats, limit: 4);
    expect(items, hasLength(4));
  });

  test('keypad: two decimals, one point, nine digits, no leading zero', () {
    var v = '';
    for (final k in ['0', '5', '.', '2', '5', '9']) {
      v = applyKey(v, k);
    }
    expect(v, '5.25');
    expect(applyKey('', '.'), '0.');
    expect(applyKey('5.2', '.'), '5.2');
    expect(applyKey('123456789', '1'), '123456789');
    expect(applyKey('12', 'del'), '1');
  });

  test('quiet days and the closed day survive a round trip through the store', () {
    final s = const AppSettings()
        .withQuietDay(DateTime(2026, 10, 22, 19, 5), quiet: true)
        .withQuietDay(DateTime(2026, 10, 3), quiet: true)
        .withQuietDay(DateTime(2026, 10, 3), quiet: true)
        .copyWith(closedDay: DateTime(2026, 10, 27, 18, 40));
    expect(s.quietDays, [DateTime(2026, 10, 22), DateTime(2026, 10, 3)]);
    final back = AppSettings.fromStore(s.toStore());
    expect(back.quietDays, s.quietDays);
    expect(back.closedDay, DateTime(2026, 10, 27));
    expect(back.withQuietDay(DateTime(2026, 10, 22), quiet: false).quietDays, [DateTime(2026, 10, 3)]);
    expect(AppSettings.fromStore(const {}).quietDays, isEmpty);
  });
}
