import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../seed/default_categories.dart';

part 'database.g.dart';

// Run `dart run build_runner build --delete-conflicting-outputs` to generate
// database.g.dart after changing anything in this file.

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get nameEn => text()();
  TextColumn get nameSn => text()();
  TextColumn get nameNd => text()();
  TextColumn get icon => text()();
  TextColumn get kind => text()(); // income | expense | transfer
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('EntryRow')
class Entries extends Table {
  TextColumn get id => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text()(); // usd | zig
  IntColumn get usdMinor => integer()();
  IntColumn get zigMinor => integer()();
  RealColumn get rateUsed => real()();
  TextColumn get direction => text()(); // in | out
  TextColumn get categoryId => text().nullable()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get counterparty => text().withDefault(const Constant(''))();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get source => text()(); // manual | pasted | captured
  TextColumn get rawSourceText => text().nullable()();
  TextColumn get status => text()(); // confirmed | pendingReview
  TextColumn get sourceRef => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get categoryId => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text()();
  BoolColumn get rollover => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {categoryId};
}

@DataClassName('RateRow')
class Rates extends Table {
  IntColumn get id => integer().autoIncrement()();
  RealColumn get zigPerUsd => real()();
  TextColumn get source => text()(); // official | manual
  DateTimeColumn get at => dateTime()();
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get settingKey => text()();
  TextColumn get settingValue => text()();

  @override
  Set<Column> get primaryKey => {settingKey};
}

/// A shopping list; a finished trip once [finishedAt] is set. What was paid
/// for each thing is read back from the items of finished trips.
@DataClassName('ShopListRow')
class ShopLists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get budgetMinor => integer()();
  TextColumn get budgetCurrency => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get finishedAt => dateTime().nullable()();
  TextColumn get shop => text().withDefault(const Constant(''))();
  TextColumn get entryId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ShopItemRow')
class ShopItems extends Table {
  TextColumn get id => text()();
  TextColumn get listId => text()();
  IntColumn get position => integer()();
  TextColumn get name => text()();
  IntColumn get qtyMilli => integer()(); // 1.5 is 1500
  TextColumn get unit => text().withDefault(const Constant(''))();
  TextColumn get aisle => text()();
  IntColumn get estimateMinor => integer().nullable()();
  TextColumn get estimateCurrency => text().nullable()();
  IntColumn get actualMinor => integer().nullable()();
  TextColumn get actualCurrency => text().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  BoolColumn get canWait => boolean().withDefault(const Constant(false))();
  BoolColumn get aside => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Categories, Entries, Budgets, Rates, Settings, ShopLists, ShopItems])
class MariDatabase extends _$MariDatabase {
  /// Pass an executor in tests (e.g. `NativeDatabase.memory()`); the app uses
  /// an on-device SQLite file named mari.sqlite.
  MariDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'mari'));

  /// v1: first release. v2: indexes for the queries every screen runs.
  /// v3: shopping lists and their items.
  @override
  int get schemaVersion => 3;

  /// Month screens filter by status and date; de-duplication looks up a
  /// reference. Without these both scan the whole table as history grows.
  static const List<String> _indexes = [
    'CREATE INDEX IF NOT EXISTS entries_status_occurred ON entries (status, occurred_at)',
    'CREATE INDEX IF NOT EXISTS entries_source_ref ON entries (source_ref)',
  ];

  static const String _shopIndex = 'CREATE INDEX IF NOT EXISTS shop_items_list ON shop_items (list_id, position)';

  Future<void> _createIndexes() async {
    for (final sql in _indexes) {
      await customStatement(sql);
    }
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
          await customStatement(_shopIndex);
        },
        onUpgrade: (m, from, to) async {
          // Each step is additive and safe to run twice.
          if (from < 2) await _createIndexes();
          if (from < 3) {
            await m.createTable(shopLists);
            await m.createTable(shopItems);
            await customStatement(_shopIndex);
          }
        },
        beforeOpen: (details) async {
          if (details.wasCreated) {
            await seedCategories();
          }
        },
      );

  Future<void> seedCategories() async {
    await batch((b) {
      b.insertAll(
        categories,
        [
          for (final c in defaultCategories)
            CategoriesCompanion.insert(
              id: c.id,
              nameEn: c.nameEn,
              nameSn: c.nameSn,
              nameNd: c.nameNd,
              icon: c.icon,
              kind: c.kind.name,
              sortOrder: Value(c.sortOrder),
            ),
        ],
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  /// "Delete all my data": everything goes, then the default categories return.
  Future<void> wipeEverything() async {
    await transaction(() async {
      await delete(entries).go();
      await delete(shopItems).go();
      await delete(shopLists).go();
      await delete(budgets).go();
      await delete(rates).go();
      await delete(settings).go();
      await delete(categories).go();
    });
    await seedCategories();
  }
}
