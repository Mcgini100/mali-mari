import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../capture/capture_service.dart' show newId;
import '../../core/money/money.dart';
import '../../domain/models.dart';
import '../../domain/shop.dart';
import 'data_providers.dart';
import 'ledger_providers.dart';
import 'rate_providers.dart';
import 'settings_providers.dart';
import 'time_providers.dart';

/// The category a trip lands in unless the person picks another.
const String kShopCategory = 'groceries';

final openListsProvider = StreamProvider<List<ShopList>>((ref) => ref.watch(shopRepositoryProvider).watchOpen());
final tripsProvider = StreamProvider<List<ShopList>>((ref) => ref.watch(shopRepositoryProvider).watchTrips());

/// What was paid for each thing before.
final priceBookProvider = Provider<Map<String, PriceMemory>>((ref) => priceBook(ref.watch(tripsProvider).asData?.value ?? const []));

/// The list the person last opened, by id.
class OpenListId extends Notifier<String?> {
  @override
  String? build() => null;
  void open(String? id) => state = id;
}

final openListIdProvider = NotifierProvider<OpenListId, String?>(OpenListId.new);

/// The list on screen: the one last opened, otherwise the newest.
final currentListProvider = Provider<ShopList?>((ref) {
  final lists = ref.watch(openListsProvider).asData?.value ?? const <ShopList>[];
  final id = ref.watch(openListIdProvider);
  return lists.where((l) => l.id == id).firstOrNull ?? lists.lastOrNull;
});

/// What is left this month for groceries, or null when there is no limit.
final groceriesLeftProvider = Provider<int?>((ref) {
  final lines = ref.watch(budgetLinesProvider(ref.watch(currentMonthProvider)));
  final line = lines?.where((l) => l.category.id == kShopCategory).firstOrNull;
  if (line == null) return null;
  return Money.convert(line.remaining, line.budget.currency, ref.watch(displayCurrencyProvider), ref.watch(currentRateProvider));
});

/// Everything the Shop screens can do. Actions that take something away
/// return a function that puts it back.
class ShopController {
  ShopController(this.ref);
  final Ref ref;

  Future<void> _last = Future.value();

  /// One change at a time, each starting from what the last one left. Quick
  /// taps would otherwise overwrite each other's list.
  Future<T> _queue<T>(Future<T> Function() work) {
    final next = _last.then((_) => work());
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<ShopList> create({required String name, required Price budget, List<ShopItem> items = const []}) async {
    final list = ShopList(id: newId(), name: name, budget: budget, createdAt: ref.read(clockProvider)(), items: items);
    await _queue(() => ref.read(shopRepositoryProvider).put(list));
    ref.read(openListIdProvider.notifier).open(list.id);
    return list;
  }

  /// A new list with the same things as [trip], at the prices last paid.
  Future<ShopList> shopAgain(ShopList trip, {Price? budget, String? name}) =>
      create(name: name ?? trip.name, budget: budget ?? trip.budget, items: toBuyAgain(trip, newId));

  /// Applies [change] to the list as it is now. Does nothing once it is gone
  /// or finished, so a late undo can't bring a finished trip back.
  Future<void> _change(String listId, ShopList Function(ShopList) change) => _queue(() async {
        final now = await ref.read(shopRepositoryProvider).openList(listId);
        if (now != null) await ref.read(shopRepositoryProvider).put(change(now));
      });

  Future<void> add(String listId, List<ParsedLine> lines) {
    final book = ref.read(priceBookProvider);
    return _change(listId, (l) => lines.fold(l, (acc, line) => addToList(acc, line, book, newId).list));
  }

  Future<void> editList(String listId, {String? name, Price? budget}) => _change(listId, (l) => l.copyWith(name: name, budget: budget));

  // Undo reverses only its own change: whatever was ticked or added in the
  // meantime stays.
  Future<void Function()> removeItem(String listId, String itemId) async {
    ShopItem? gone;
    var at = 0;
    await _change(listId, (l) {
      at = l.items.indexWhere((i) => i.id == itemId);
      if (at < 0) return l;
      gone = l.items[at];
      return l.copyWith(items: [...l.items]..removeAt(at));
    });
    return () {
      final item = gone;
      if (item == null) return;
      _change(listId, (l) => l.items.any((i) => i.id == itemId) ? l : l.copyWith(items: [...l.items]..insert(at.clamp(0, l.items.length), item)));
    };
  }

  Future<void Function()> setAside(String listId, Iterable<String> itemIds, {bool aside = true}) async {
    final ids = itemIds.toSet();
    ShopList mark(ShopList l, bool v) => l.copyWith(items: [for (final i in l.items) ids.contains(i.id) ? i.copyWith(aside: v) : i]);
    await _change(listId, (l) => mark(l, aside));
    return () => _change(listId, (l) => mark(l, !aside));
  }

  Future<void> updateItem(ShopItem item) => _queue(() => ref.read(shopRepositoryProvider).updateItem(item));

  Future<void Function()> deleteList(ShopList list) async {
    await _queue(() => ref.read(shopRepositoryProvider).delete(list.id));
    return () => _queue(() => ref.read(shopRepositoryProvider).put(list));
  }

  /// Ends the trip: one record in the month, prices remembered, and the rest
  /// kept as a new list when [restName] is given.
  Future<void Function()> finish(ShopList list, {required String shop, required String categoryId, String? restName}) async {
    final repo = ref.read(shopRepositoryProvider);
    final now = ref.read(clockProvider)();
    final currency = ref.read(displayCurrencyProvider);
    final rate = ref.read(currentRateProvider);
    final paid = shopTotals(list, currency, rate).basket;
    final entryId = paid > 0 ? newId() : null;
    final done = finishList(list, at: now, shop: shop, entryId: entryId);
    final eq = Money.equivalents(paid, currency, rate);
    final entry = entryId == null
        ? null
        : Entry(
            id: entryId,
            amountMinor: paid,
            currency: currency,
            usdMinor: eq.usd,
            zigMinor: eq.zig,
            rateUsed: rate,
            direction: Direction.moneyOut,
            categoryId: categoryId,
            note: shop.isEmpty ? '' : list.name,
            counterparty: shop.isEmpty ? list.name : shop,
            occurredAt: now,
            source: EntrySource.manual,
            rawSourceText: null,
            status: EntryStatus.confirmed,
            sourceRef: null,
            createdAt: now,
          );
    final rest = restName == null || done.rest.isEmpty
        ? null
        : ShopList(id: newId(), name: restName, budget: list.budget, createdAt: now, items: done.rest);
    await _queue(() => repo.finish(trip: done.trip, entry: entry, rest: rest));
    ref.read(openListIdProvider.notifier).open(rest?.id);
    return () {
      _queue(() => repo.undoFinish(original: list, entryId: entryId, restId: rest?.id));
      ref.read(openListIdProvider.notifier).open(list.id);
    };
  }
}

final shopControllerProvider = Provider<ShopController>((ref) => ShopController(ref));
