import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../domain/shop.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheet.dart';
import '../budgets/budgets_screen.dart' show CurrencySwitch;
import 'list_sheets.dart';

enum _View { prices, trips, compare }

/// What was paid before: by item, by trip, and which pack is better value.
class PricesScreen extends ConsumerStatefulWidget {
  const PricesScreen({super.key});

  @override
  ConsumerState<PricesScreen> createState() => _PricesScreenState();
}

class _PricesScreenState extends ConsumerState<PricesScreen> {
  final _search = TextEditingController();
  _View _view = _View.prices;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openTrip(ShopList trip) async {
    final again = await showTripSheet(context, trip);
    if (again == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: c.accent,
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, MediaQuery.paddingOf(context).bottom + Space.xl),
        children: [
          ScreenTitle(title: s[K.shopPricesTitle], trailing: const CurrencySwitch()),
          Segmented<_View>(
            values: _View.values,
            labelOf: (v) => switch (v) { _View.prices => s[K.shopPrices], _View.trips => s[K.shopTrips], _View.compare => s[K.shopCompare] },
            selected: _view,
            expand: true,
            large: true,
            onChanged: (v) => setState(() => _view = v),
          ),
          const SizedBox(height: Space.md),
          ...switch (_view) { _View.prices => _prices(s, c), _View.trips => _trips(s, c), _View.compare => const [_ComparePacks()] },
        ],
      ),
    );
  }

  List<Widget> _prices(Strings s, MariPalette c) {
    final cur = ref.watch(displayCurrencyProvider);
    final rate = ref.watch(currentRateProvider);
    final now = ref.read(clockProvider)();
    final book = ref.watch(priceBookProvider);
    final q = shopKey(_search.text);
    final hits = book.values.where((p) => q.isEmpty || shopKey(p.name).contains(q)).toList()..sort((a, b) => a.name.compareTo(b.name));
    if (book.isEmpty) {
      return [MariCard(child: EmptyState(icon: Icons.sell_outlined, title: s[K.shopNoPrices], body: s[K.shopNoPricesBody]))];
    }
    return [
      MariTextField(controller: _search, hint: s[K.shopSearchPrices], prefixIcon: Icons.search_rounded, textInputAction: TextInputAction.search, onChanged: (_) => setState(() {})),
      const SizedBox(height: Space.md),
      if (hits.isEmpty)
        MariCard(child: EmptyState(icon: Icons.search_off_rounded, title: s[K.nothingMatches], body: s[K.shopNoPricesBody]))
      else
        MariCard(
          child: SeparatedColumn(children: [
            for (final p in hits)
              _PriceRow(memory: p, currency: cur, rate: rate, when: s.dayLabel(p.last.at, now), onTap: () => showPriceSheet(context, p)),
          ]),
        ),
    ];
  }

  List<Widget> _trips(Strings s, MariPalette c) {
    final cur = ref.watch(displayCurrencyProvider);
    final rate = ref.watch(currentRateProvider);
    final now = ref.read(clockProvider)();
    final trips = ref.watch(tripsProvider).asData?.value ?? const <ShopList>[];
    if (trips.isEmpty) {
      return [MariCard(child: EmptyState(icon: Icons.shopping_basket_outlined, title: s[K.shopNoTrips], body: s[K.shopNoTripsBody]))];
    }
    return [
      MariCard(
        child: SeparatedColumn(children: [
          for (final t in trips)
            Builder(builder: (context) {
              final total = t.total(cur, rate);
              final diff = t.budget.inCurrency(cur, rate) - total;
              return _Row(
                title: t.name,
                sub: [if (t.shop.isNotEmpty) t.shop, s.dayLabel(t.finishedAt!, now)].join(' · '),
                amount: Money.format(total, cur),
                note: s.f(diff >= 0 ? K.shopTripUnder : K.shopTripOver, {'amount': Money.format(diff.abs(), cur)}),
                noteColor: diff >= 0 ? c.income : c.spend,
                onTap: () => _openTrip(t),
              );
            }),
        ]),
      ),
    ];
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.sub, required this.amount, this.note, this.noteColor, this.onTap});
  final String title;
  final String sub;
  final String amount;
  final String? note;
  final Color? noteColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 11),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: MariType.subhead.copyWith(color: c.textPrimary)),
              if (sub.isNotEmpty) Text(sub, style: MariType.footnote.copyWith(color: c.textSecondary)),
            ]),
          ),
          const SizedBox(width: Space.sm),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(amount, style: MariType.subhead.copyWith(color: c.textPrimary)),
            if (note != null) Text(note!, style: MariType.footnote.copyWith(color: noteColor ?? c.textSecondary)),
          ]),
        ]),
      ),
    );
  }
}

class _PriceRow extends ConsumerWidget {
  const _PriceRow({required this.memory, required this.currency, required this.rate, required this.when, required this.onTap});
  final PriceMemory memory;
  final Currency currency;
  final double rate;
  final String when;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final now = memory.last.price.inCurrency(currency, rate);
    final diff = memory.log.length < 2 ? 0 : now - memory.log[1].price.inCurrency(currency, rate);
    return _Row(
      title: memory.name,
      sub: [if (memory.last.shop.isNotEmpty) memory.last.shop, when].join(' · '),
      amount: Money.format(now, currency),
      note: diff == 0 ? null : s.f(diff > 0 ? K.shopUp : K.shopDown, {'amount': Money.format(diff.abs(), currency)}),
      noteColor: diff > 0 ? c.spend : c.income,
      onTap: onTap,
    );
  }
}

/// Every price paid for one thing, and a way to put it on the list.
Future<void> showPriceSheet(BuildContext context, PriceMemory memory) => showMariSheet<void>(
      context,
      builder: (_) => Consumer(builder: (context, ref, _) {
        final c = context.colors;
        final s = ref.watch(stringsProvider);
        final cur = ref.watch(displayCurrencyProvider);
        final rate = ref.watch(currentRateProvider);
        final now = ref.read(clockProvider)();
        final list = ref.watch(currentListProvider);
        final recent = memory.log.take(6).toList().reversed.toList();
        final values = [for (final p in recent) p.price.inCurrency(cur, rate)];
        final top = values.fold(1, (a, b) => a > b ? a : b);
        return Column(mainAxisSize: MainAxisSize.min, children: [
          SheetHeader(title: memory.name, leading: s[K.done]),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (recent.length > 1) ...[
                  ExcludeSemantics(
                    child: SizedBox(
                      height: 72,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        for (var i = 0; i < values.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Flexible(
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 56),
                              height: 72 * (values[i] / top).clamp(0.08, 1.0).toDouble(),
                              decoration: BoxDecoration(
                                color: i == values.length - 1 ? c.accent : c.accentSoft,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2)),
                              ),
                            ),
                          ),
                        ],
                      ]),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                ],
                MariCard(
                  child: SeparatedColumn(children: [
                    for (final p in memory.log.take(12))
                      _Row(
                        title: p.shop.isEmpty ? s.dayLabel(p.at, now) : p.shop,
                        sub: p.shop.isEmpty ? '' : s.dayLabel(p.at, now),
                        amount: Money.format(p.price.inCurrency(cur, rate), cur),
                      ),
                  ]),
                ),
                if (list != null) ...[
                  const SizedBox(height: Space.md),
                  MariButton(
                    label: s.f(K.shopAddTo, {'list': list.name}),
                    icon: Icons.add_rounded,
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      final messenger = ScaffoldMessenger.maybeOf(nav.context);
                      await ref.read(shopControllerProvider).add(list.id, [ParsedLine(name: memory.name)]);
                      nav.pop();
                      messenger?.showSnackBar(SnackBar(content: Text(s.f(K.shopAdded, {'name': memory.name}))));
                    },
                  ),
                ],
              ]),
            ),
          ),
        ]);
      }),
    );

class _ComparePacks extends ConsumerStatefulWidget {
  const _ComparePacks();

  @override
  ConsumerState<_ComparePacks> createState() => _ComparePacksState();
}

class _ComparePacksState extends ConsumerState<_ComparePacks> {
  final _price = [TextEditingController(), TextEditingController()];
  final _size = [TextEditingController(), TextEditingController()];
  final _unit = [PackUnit.kg, PackUnit.kg];

  @override
  void dispose() {
    for (final x in [..._price, ..._size]) {
      x.dispose();
    }
    super.dispose();
  }

  ({int minor, double size, PackUnit unit}) _pack(int i) =>
      (minor: parseShopAmount(_price[i].text) ?? 0, size: double.tryParse(_size[i].text.trim().replaceAll(',', '.')) ?? 0, unit: _unit[i]);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cur = ref.watch(displayCurrencyProvider);
    final r = comparePacks(_pack(0), _pack(1));
    String unitName(PackUnit u) => u == PackUnit.each ? s[K.shopEach] : u.name;

    Widget pack(int i) => MariCard(
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(s[i == 0 ? K.shopPackFirst : K.shopPackSecond], style: MariType.headline.copyWith(color: c.textPrimary)),
            const SizedBox(height: Space.xs),
            Row(children: [
              for (final (ctl, hint) in [(_price[i], '${s[K.shopPackPrice]}, ${cur.symbol}'), (_size[i], s[K.shopPackSize])]) ...[
                Expanded(
                  child: MariTextField(controller: ctl, hint: hint, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {})),
                ),
                if (ctl == _price[i]) const SizedBox(width: Space.xs),
              ],
            ]),
            const SizedBox(height: Space.xs),
            Segmented<PackUnit>(
              values: PackUnit.values,
              labelOf: unitName,
              selected: _unit[i],
              expand: true,
              large: true,
              onChanged: (u) => setState(() => _unit[i] = u),
            ),
          ]),
        );

    final String title;
    String? body;
    if (r == null) {
      title = s[K.shopPackEnter];
    } else {
      title = r.best < 0 ? s[K.shopPackSame] : s.f(r.best == 0 ? K.shopPackFirstWins : K.shopPackSecondWins, {'percent': '${r.percent}'});
      body = s.f(K.shopPackPer, {'a': Money.format(r.per.$1, cur), 'b': Money.format(r.per.$2, cur), 'unit': unitName(r.unit)});
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(title: s[K.shopPackTitle]),
      pack(0),
      const SizedBox(height: Space.bento),
      pack(1),
      const SizedBox(height: Space.bento),
      Semantics(
        liveRegion: true,
        child: MariCard(
          color: r == null ? c.surfaceSunken : c.accentSoft,
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: (r == null ? MariType.callout : MariType.headline).copyWith(color: r == null ? c.textSecondary : c.textPrimary)),
            if (body != null) Text(body, style: MariType.callout.copyWith(color: c.textSecondary)),
          ]),
        ),
      ),
    ]);
  }
}
