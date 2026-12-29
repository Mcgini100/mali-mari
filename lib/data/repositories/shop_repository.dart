import 'package:drift/drift.dart';

import '../../core/money/money.dart';
import '../../domain/models.dart';
import '../../domain/shop.dart';
import '../db/database.dart';
import 'entry_repository.dart';

/// Shopping lists and finished trips. Anything that touches more than one row
/// is one transaction, so a list is never half saved.
abstract class ShopRepository {
  /// Lists still open, oldest first.
  Stream<List<ShopList>> watchOpen();

  /// One open list as it is saved now, or null.
  Future<ShopList?> openList(String id);

  /// Finished trips, newest first.
  Stream<List<ShopList>> watchTrips();

  /// Saves [list] exactly as given: items not on it are removed.
  Future<void> put(ShopList list);

  /// Saves changes to one item already on a list. Does nothing if it is gone.
  Future<void> updateItem(ShopItem item);

  Future<void> delete(String listId);

  /// Turns the list into [trip], adds [entry] to the month and keeps what was
  /// not bought in [rest].
  Future<void> finish({required ShopList trip, Entry? entry, ShopList? rest});

  /// Puts everything [finish] changed back as it was.
  Future<void> undoFinish({required ShopList original, String? entryId, String? restId});
}

class DriftShopRepository implements ShopRepository {
  DriftShopRepository(this._db);
  final MariDatabase _db;

  static Price? _price(int? minor, String? currency) => minor == null ? null : Price(minor, Currency.fromName(currency));

  static ShopItem _item(ShopItemRow r) => ShopItem(
        id: r.id,
        name: r.name,
        qtyMilli: r.qtyMilli,
        unit: r.unit,
        aisle: Aisle.fromDb(r.aisle),
        estimate: _price(r.estimateMinor, r.estimateCurrency),
        actual: _price(r.actualMinor, r.actualCurrency),
        done: r.done,
        canWait: r.canWait,
        aside: r.aside,
      );

  /// Everything about an item except where it sits, so one can be updated in place.
  static ShopItemsCompanion _fields(ShopItem i) => ShopItemsCompanion(
        name: Value(i.name),
        qtyMilli: Value(i.qtyMilli),
        unit: Value(i.unit),
        aisle: Value(i.aisle.name),
        estimateMinor: Value(i.estimate?.minor),
        estimateCurrency: Value(i.estimate?.currency.name),
        actualMinor: Value(i.actual?.minor),
        actualCurrency: Value(i.actual?.currency.name),
        done: Value(i.done),
        canWait: Value(i.canWait),
        aside: Value(i.aside),
      );

  JoinedSelectStatement<HasResultSet, dynamic> _query({required bool open, String? id}) {
    final l = _db.shopLists, i = _db.shopItems;
    final q = _db.select(l).join([leftOuterJoin(i, i.listId.equalsExp(l.id))])
      ..where(open ? l.finishedAt.isNull() : l.finishedAt.isNotNull())
      ..orderBy([
        open ? OrderingTerm.asc(l.createdAt) : OrderingTerm.desc(l.finishedAt),
        OrderingTerm.asc(l.id),
        OrderingTerm.asc(i.position),
      ]);
    if (id != null) q.where(l.id.equals(id));
    return q;
  }

  List<ShopList> _lists(List<TypedResult> rows) {
    final l = _db.shopLists, i = _db.shopItems;
    final lists = <String, ShopListRow>{};
    final items = <String, List<ShopItem>>{};
    for (final row in rows) {
      final list = row.readTable(l);
      lists[list.id] = list;
      final item = row.readTableOrNull(i);
      final into = items.putIfAbsent(list.id, () => []);
      if (item != null) into.add(_item(item));
    }
    return [
      for (final r in lists.values)
        ShopList(
          id: r.id,
          name: r.name,
          budget: Price(r.budgetMinor, Currency.fromName(r.budgetCurrency)),
          createdAt: r.createdAt,
          items: items[r.id]!,
          finishedAt: r.finishedAt,
          shop: r.shop,
          entryId: r.entryId,
        ),
    ];
  }

  @override
  Stream<List<ShopList>> watchOpen() => _query(open: true).watch().map(_lists);

  @override
  Future<ShopList?> openList(String id) async => _lists(await _query(open: true, id: id).get()).firstOrNull;

  @override
  Stream<List<ShopList>> watchTrips() => _query(open: false).watch().map(_lists);

  Future<void> _put(ShopList list) async {
    await _db.into(_db.shopLists).insertOnConflictUpdate(ShopListsCompanion.insert(
          id: list.id,
          name: list.name,
          budgetMinor: list.budget.minor,
          budgetCurrency: list.budget.currency.name,
          createdAt: list.createdAt,
          finishedAt: Value(list.finishedAt),
          shop: Value(list.shop),
          entryId: Value(list.entryId),
        ));
    await (_db.delete(_db.shopItems)..where((t) => t.listId.equals(list.id))).go();
    await _db.batch((b) => b.insertAll(
        _db.shopItems,
        [
          for (final (n, i) in list.items.indexed) _fields(i).copyWith(id: Value(i.id), listId: Value(list.id), position: Value(n)),
        ],
        mode: InsertMode.insertOrReplace));
  }

  Future<void> _delete(String listId) async {
    await (_db.delete(_db.shopItems)..where((t) => t.listId.equals(listId))).go();
    await (_db.delete(_db.shopLists)..where((t) => t.id.equals(listId))).go();
  }

  @override
  Future<void> put(ShopList list) => _db.transaction(() => _put(list));

  @override
  Future<void> updateItem(ShopItem item) => (_db.update(_db.shopItems)..where((t) => t.id.equals(item.id))).write(_fields(item));

  @override
  Future<void> delete(String listId) => _db.transaction(() => _delete(listId));

  @override
  Future<void> finish({required ShopList trip, Entry? entry, ShopList? rest}) => _db.transaction(() async {
        await _put(trip);
        if (rest != null) await _put(rest);
        if (entry != null) await DriftEntryRepository(_db).save(entry);
      });

  @override
  Future<void> undoFinish({required ShopList original, String? entryId, String? restId}) => _db.transaction(() async {
        if (restId != null) await _delete(restId);
        if (entryId != null) await DriftEntryRepository(_db).delete(entryId);
        await _put(original);
      });
}
