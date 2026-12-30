import '../core/money/money.dart';
import 'models.dart';

/// A payment people make again and again (the kombi, the bundle, the Spar
/// run), offered on the add sheet so a whole record is one tap away.
class AgainItem {
  const AgainItem({
    required this.categoryId,
    required this.amountMinor,
    required this.currency,
    required this.counterparty,
    required this.times,
  });

  final String categoryId;
  final int amountMinor;
  final Currency currency;
  final String counterparty;

  /// How often this exact payment appears in the records looked at.
  final int times;
}

/// Up to [limit] repeat payments, most frequent first, ties broken by how
/// recently they happened. Only confirmed spending counts: income, transfers
/// and fee lines (which come with their payment) are left out, and a
/// payment must have happened at least [minTimes] times to be offered.
List<AgainItem> againItems(
  Iterable<Entry> entries,
  Map<String, Category> cats, {
  int limit = 6,
  int minTimes = 1,
  String feesCategoryId = 'fees',
}) {
  final byKey = <String, ({Entry latest, int times})>{};
  for (final e in entries) {
    if (e.status != EntryStatus.confirmed || e.direction != Direction.moneyOut) continue;
    final cat = e.categoryId == null ? null : cats[e.categoryId];
    if (cat == null || cat.kind != CategoryKind.expense || cat.id == feesCategoryId) continue;
    final key = '${cat.id}|${e.amountMinor}|${e.currency.name}|${e.counterparty.trim().toLowerCase()}';
    final seen = byKey[key];
    if (seen == null) {
      byKey[key] = (latest: e, times: 1);
    } else {
      byKey[key] = (latest: e.occurredAt.isAfter(seen.latest.occurredAt) ? e : seen.latest, times: seen.times + 1);
    }
  }
  final ranked = byKey.values.where((v) => v.times >= minTimes).toList()
    ..sort((a, b) {
      final byTimes = b.times.compareTo(a.times);
      return byTimes != 0 ? byTimes : b.latest.occurredAt.compareTo(a.latest.occurredAt);
    });
  return [
    for (final v in ranked.take(limit))
      AgainItem(
        categoryId: v.latest.categoryId!,
        amountMinor: v.latest.amountMinor,
        currency: v.latest.currency,
        counterparty: v.latest.counterparty.trim(),
        times: v.times,
      ),
  ];
}
