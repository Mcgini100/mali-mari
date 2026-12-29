import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/category_icons.dart';
import '../../core/theme/tokens.dart';
import '../../domain/models.dart';
import '../../domain/month_tree.dart';
import '../../domain/shop.dart';
import '../../widgets/money.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheet.dart';
import '../entry/category_picker.dart';
import '../tree/month_tree_view.dart' show toneColor;

/// A sheet body: header, then scrolling content with the usual gutters.
class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.title, required this.leading, required this.children});
  final String title;
  final String leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        SheetHeader(title: title, leading: leading),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ]);
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: MariType.footnote.copyWith(color: context.colors.textSecondary)),
      );
}

String itemCount(Strings s, int n) => n == 1 ? s[K.shopItemOne] : s.f(K.shopItems, {'count': '$n'});

// ------------------------------------------------------------------- lists

Future<void> showListsSheet(BuildContext context) => showMariSheet<void>(context, builder: (_) => const _ListsSheet());

class _ListsSheet extends ConsumerWidget {
  const _ListsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cur = ref.watch(displayCurrencyProvider);
    final rate = ref.watch(currentRateProvider);
    final lists = ref.watch(openListsProvider).asData?.value ?? const <ShopList>[];
    final current = ref.watch(currentListProvider)?.id;
    return _SheetBody(title: s[K.shopLists], leading: s[K.done], children: [
      if (lists.isNotEmpty)
        MariCard(
          child: SeparatedColumn(children: [
            for (final l in lists.reversed)
              Pressable(
                onTap: () {
                  ref.read(openListIdProvider.notifier).open(l.id);
                  Navigator.of(context).pop();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.name, style: MariType.headline.copyWith(color: c.textPrimary)),
                        Text(
                          '${itemCount(s, l.items.length)} · ${Money.format(l.total(cur, rate), cur)} ${s.f(K.shopOf, {'amount': Money.format(l.budget.inCurrency(cur, rate), cur)})}',
                          style: MariType.footnote.copyWith(color: c.textSecondary),
                        ),
                      ]),
                    ),
                    if (l.id == current) Icon(Icons.check_rounded, color: c.accent, size: 20),
                  ]),
                ),
              ),
          ]),
        ),
      const SizedBox(height: Space.md),
      MariButton(
        label: s[K.shopNewList],
        icon: Icons.add_rounded,
        onPressed: () {
          final nav = Navigator.of(context);
          nav.pop();
          unawaited(showNewListSheet(nav.context));
        },
      ),
    ]);
  }
}

enum _Start { empty, last, paste }

Future<void> showNewListSheet(BuildContext context) async {
  final start = await showMariSheet<_Start>(context, builder: (_) => const _NewListSheet());
  if (start == _Start.paste && context.mounted) await showPasteSheet(context);
}

class _NewListSheet extends ConsumerStatefulWidget {
  const _NewListSheet();

  @override
  ConsumerState<_NewListSheet> createState() => _NewListSheetState();
}

class _NewListSheetState extends ConsumerState<_NewListSheet> {
  late final _name = TextEditingController(text: ref.read(stringsProvider)[K.shopDefaultName]);
  final _budget = TextEditingController();
  bool _missing = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _create(_Start how) async {
    final minor = parseShopAmount(_budget.text) ?? 0;
    if (minor <= 0) {
      setState(() => _missing = true);
      return;
    }
    if (_busy) return;
    _busy = true;
    final s = ref.read(stringsProvider);
    final name = _name.text.trim().isEmpty ? s[K.shopDefaultName] : _name.text.trim();
    final budget = Price(minor, ref.read(displayCurrencyProvider));
    final shop = ref.read(shopControllerProvider);
    final last = ref.read(tripsProvider).asData?.value.firstOrNull;
    if (how == _Start.last && last != null) {
      await shop.shopAgain(last, budget: budget, name: name);
    } else {
      await shop.create(name: name, budget: budget);
    }
    if (mounted) Navigator.of(context).pop(how);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cur = ref.watch(displayCurrencyProvider);
    final left = ref.watch(groceriesLeftProvider);
    final last = ref.watch(tripsProvider).asData?.value.firstOrNull;
    return _SheetBody(title: s[K.shopNewList], leading: s[K.cancel], children: [
      _Label(s[K.shopName]),
      MariTextField(controller: _name, textInputAction: TextInputAction.next),
      const SizedBox(height: Space.sm),
      _Label(s.f(K.shopBudgetIn, {'currency': cur.symbol})),
      MariTextField(
        controller: _budget,
        hint: '0.00',
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => _missing ? setState(() => _missing = false) : null,
      ),
      if (_missing || (left != null && left > 0)) ...[
        const SizedBox(height: 6),
        Text(
          _missing ? s[K.shopNeedBudget] : s.f(K.shopMonthLeft, {'amount': Money.format(left!, cur)}),
          style: MariType.footnote.copyWith(color: _missing ? c.spend : c.textSecondary),
        ),
      ],
      const SizedBox(height: Space.lg),
      MariButton(label: s[K.shopStartEmpty], onPressed: () => _create(_Start.empty)),
      if (last != null) ...[
        const SizedBox(height: Space.xs),
        MariButton(
          label: s.f(K.shopStartLast, {'count': '${last.items.length}'}),
          variant: ButtonVariant.secondary,
          onPressed: () => _create(_Start.last),
        ),
      ],
      const SizedBox(height: Space.xs),
      MariButton(label: s[K.shopPaste], variant: ButtonVariant.secondary, onPressed: () => _create(_Start.paste)),
    ]);
  }
}

/// Name and budget of a list that already exists.
Future<void> showEditListSheet(BuildContext context, ShopList list) => showMariSheet<void>(context, builder: (_) => _EditListSheet(list: list));

class _EditListSheet extends ConsumerStatefulWidget {
  const _EditListSheet({required this.list});
  final ShopList list;

  @override
  ConsumerState<_EditListSheet> createState() => _EditListSheetState();
}

class _EditListSheetState extends ConsumerState<_EditListSheet> {
  late final Currency _cur = ref.read(displayCurrencyProvider);
  late final String _was = Money.plain(widget.list.budget.inCurrency(_cur, ref.read(currentRateProvider)));
  late final _name = TextEditingController(text: widget.list.name);
  late final _budget = TextEditingController(text: _was);
  bool _missing = false;

  @override
  void dispose() {
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final minor = parseShopAmount(_budget.text) ?? 0;
    if (minor <= 0) {
      setState(() => _missing = true);
      return;
    }
    final name = _name.text.trim();
    Navigator.of(context).pop();
    await ref.read(shopControllerProvider).editList(
          widget.list.id,
          name: name.isEmpty ? null : name,
          // Untouched, it keeps the currency it was set in.
          budget: _budget.text == _was ? null : Price(minor, _cur),
        );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    return _SheetBody(title: s[K.shopEditList], leading: s[K.cancel], children: [
      _Label(s.f(K.shopBudgetIn, {'currency': _cur.symbol})),
      MariTextField(controller: _budget, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
      if (_missing) ...[
        const SizedBox(height: 6),
        Text(s[K.shopNeedBudget], style: MariType.footnote.copyWith(color: context.colors.spend)),
      ],
      const SizedBox(height: Space.sm),
      _Label(s[K.shopName]),
      MariTextField(controller: _name),
      const SizedBox(height: Space.lg),
      MariButton(label: s[K.save], onPressed: _save),
    ]);
  }
}

enum ListAction { edit, paste, copy, delete }

Future<ListAction?> showListMenu(BuildContext context, ShopList list) => showMariSheet<ListAction>(
      context,
      builder: (_) => Consumer(builder: (context, ref, _) {
        final c = context.colors;
        final s = ref.watch(stringsProvider);
        Widget row(ListAction a, IconData icon, K label, {Color? color}) => Pressable(
              onTap: () => Navigator.of(context).pop(a),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 15),
                child: Row(children: [
                  Icon(icon, size: 21, color: color ?? c.textSecondary),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(s[label], style: MariType.callout.copyWith(color: color ?? c.textPrimary))),
                ]),
              ),
            );
        return _SheetBody(title: list.name, leading: s[K.cancel], children: [
          MariCard(
            child: SeparatedColumn(indent: 48, children: [
              row(ListAction.paste, Icons.content_paste_rounded, K.shopPaste),
              row(ListAction.copy, Icons.copy_rounded, K.shopCopy),
              row(ListAction.edit, Icons.edit_outlined, K.shopEditList),
              row(ListAction.delete, Icons.delete_outline_rounded, K.shopDeleteList, color: c.spend),
            ]),
          ),
        ]);
      }),
    );

// ------------------------------------------------------------------- paste

/// Turns a note or spreadsheet rows into items on the current list.
Future<void> showPasteSheet(BuildContext context, {String text = ''}) =>
    showMariSheet<void>(context, builder: (_) => _PasteSheet(initial: text));

class _PasteSheet extends ConsumerStatefulWidget {
  const _PasteSheet({required this.initial});
  final String initial;

  @override
  ConsumerState<_PasteSheet> createState() => _PasteSheetState();
}

class _PasteSheetState extends ConsumerState<_PasteSheet> {
  late final _text = TextEditingController(text: widget.initial);
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add(List<ParsedLine> lines) async {
    final list = ref.read(currentListProvider);
    if (list == null || _busy) return;
    _busy = true;
    await ref.read(shopControllerProvider).add(list.id, lines);
    HapticFeedback.lightImpact();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cur = ref.watch(displayCurrencyProvider);
    final rate = ref.watch(currentRateProvider);
    final found = parseShopPaste(_text.text, cur);
    final sum = found.fold(0, (t, l) => t + ShopItem(id: '', name: l.name, qtyMilli: l.qtyMilli, estimate: l.price).total(cur, rate));
    final names = found.take(4).map((l) => l.name).join(', ');
    final note = found.isEmpty
        ? (_text.text.trim().isEmpty ? s[K.shopPasteBody] : s[K.shopPasteNone])
        : s.f(found.length > 4 ? K.shopPasteMore : K.shopPasteFound, {'names': names, 'count': '${found.length - 4}', 'amount': Money.format(sum, cur)});
    return _SheetBody(title: s[K.shopPasteTitle], leading: s[K.cancel], children: [
      MariTextField(
        controller: _text,
        hint: s[K.shopPasteHint],
        minLines: 5,
        maxLines: 9,
        autofocus: widget.initial.isEmpty,
        keyboardType: TextInputType.multiline,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: Space.xs),
      Text(note, style: MariType.footnote.copyWith(color: c.textSecondary)),
      const SizedBox(height: Space.md),
      MariButton(
        label: found.length == 1 ? s[K.shopAddItemOne] : s.f(K.shopAddItems, {'count': '${found.length}'}),
        onPressed: found.isEmpty ? null : () => _add(found),
      ),
    ]);
  }
}

// ------------------------------------------------------------------ finish

/// Ends the trip, then shows what it did to the month.
Future<void> showFinishSheet(BuildContext context, ShopList list) async {
  final result = await showMariSheet<_Finished>(context, builder: (_) => _FinishSheet(list: list));
  if (result == null || !context.mounted) return;
  await showMariSheet<void>(context, builder: (_) => _DoneSheet(result: result));
}

class _Finished {
  const _Finished({required this.paid, required this.categoryId, required this.prices, required this.under, required this.undo});
  final int paid;
  final String categoryId;
  final int prices;
  final bool under;
  final VoidCallback undo;
}

class _FinishSheet extends ConsumerStatefulWidget {
  const _FinishSheet({required this.list});
  final ShopList list;

  @override
  ConsumerState<_FinishSheet> createState() => _FinishSheetState();
}

class _FinishSheetState extends ConsumerState<_FinishSheet> {
  final _shop = TextEditingController();
  String _category = kShopCategory;
  bool _keepRest = true;
  bool _busy = false;

  @override
  void dispose() {
    _shop.dispose();
    super.dispose();
  }

  Future<void> _finish(ShopTotals t, int rest) async {
    if (_busy) return;
    _busy = true;
    final s = ref.read(stringsProvider);
    final undo = await ref.read(shopControllerProvider).finish(
          widget.list,
          shop: _shop.text.trim(),
          categoryId: _category,
          restName: rest > 0 && _keepRest ? s[K.shopNextTime] : null,
        );
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    Navigator.of(context).pop(_Finished(
      paid: t.basket,
      categoryId: _category,
      prices: widget.list.items.where((i) => i.done && !i.aside && i.price != null).length,
      under: t.basket <= t.budget,
      undo: undo,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cur = ref.watch(displayCurrencyProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final cat = ref.watch(categoryMapProvider)[_category];
    final t = shopTotals(widget.list, cur, ref.watch(currentRateProvider));
    final diff = t.budget - t.basket;
    final rest = widget.list.items.where((i) => !i.done || i.aside).length;
    final unpriced = widget.list.items.where((i) => i.done && !i.aside && i.price == null).length;
    final trips = ref.watch(tripsProvider).asData?.value ?? const <ShopList>[];
    final shops = {for (final x in trips) if (x.shop.isNotEmpty) x.shop}.take(6).toList();

    return _SheetBody(title: s[K.shopFinish], leading: s[K.cancel], children: [
      FittedBox(fit: BoxFit.scaleDown, child: Text(Money.format(t.basket, cur), style: MariType.amountEntry.copyWith(fontSize: 44, height: 52 / 44, letterSpacing: -1, color: c.textPrimary))),
      Text(
        s.f(diff >= 0 ? K.shopUnderBy : K.shopOverBy, {'amount': Money.format(diff.abs(), cur)}),
        textAlign: TextAlign.center,
        style: MariType.callout.copyWith(color: diff >= 0 ? c.income : c.spend),
      ),
      if (unpriced > 0) ...[
        const SizedBox(height: Space.sm),
        Container(
          padding: const EdgeInsets.all(Space.sm),
          decoration: BoxDecoration(color: c.warningSoft, borderRadius: Radii.controlAll),
          child: Text(s.f(K.shopMissingPrices, {'count': '$unpriced'}), style: MariType.footnote.copyWith(color: c.textPrimary)),
        ),
      ],
      const SizedBox(height: Space.md),
      _Label(s[K.shopWhere]),
      if (shops.isNotEmpty) ...[
        Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
          for (final x in shops) Pill(label: x, selected: _shop.text.trim() == x, onTap: () => setState(() => _shop.text = _shop.text.trim() == x ? '' : x)),
        ]),
        const SizedBox(height: Space.xs),
      ],
      MariTextField(controller: _shop, hint: s[K.shopWhereHint], onChanged: (_) => setState(() {}), textInputAction: TextInputAction.done),
      const SizedBox(height: Space.md),
      MariCard(
        child: SeparatedColumn(children: [
          Pressable(
            onTap: () async {
              final id = await pickCategory(context, direction: Direction.moneyOut, selected: _category);
              if (id != null && mounted) setState(() => _category = id);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
              child: Row(children: [
                if (cat != null) ...[IconTile(icon: categoryIcon(cat.icon), tint: categoryTint(cat.id), size: 30), const SizedBox(width: Space.sm)],
                Expanded(child: Text(cat?.name(lang) ?? s[K.category], style: MariType.callout.copyWith(color: c.textPrimary))),
                Icon(Icons.chevron_right_rounded, color: c.textTertiary, size: 20),
              ]),
            ),
          ),
          if (rest > 0)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(s.f(K.shopKeepRest, {'count': '$rest'}), style: MariType.callout.copyWith(color: c.textPrimary))),
                  MariSwitch(value: _keepRest, onChanged: (v) => setState(() => _keepRest = v)),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: Space.lg),
      MariButton(label: s.f(K.shopRecord, {'month': s.month(ref.watch(todayProvider).month)}), onPressed: () => _finish(t, rest)),
    ]);
  }
}

/// The quiet reward for finishing: today's leaf, and what the month has left.
class _DoneSheet extends ConsumerWidget {
  const _DoneSheet({required this.result});
  final _Finished result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cur = ref.watch(displayCurrencyProvider);
    final month = s.month(ref.watch(todayProvider).month);
    final left = result.categoryId == kShopCategory ? ref.watch(groceriesLeftProvider) : null;
    final tone = ref.watch(monthTonesProvider(ref.watch(currentMonthProvider)))?[ref.watch(todayProvider).day] ?? DayTone.light;
    final still = MediaQuery.disableAnimationsOf(context);

    return _SheetBody(title: s[K.shopDoneTitle], leading: s[K.done], children: [
      Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 1 : 0, end: 1),
          duration: still ? Duration.zero : Motion.leafGrow,
          curve: Curves.easeOutBack,
          builder: (context, v, child) => Transform.scale(scale: v, alignment: Alignment.bottomLeft, child: child),
          child: CustomPaint(size: const Size(104, 84), painter: _LeafPainter(toneColor(tone, c))),
        ),
      ),
      const SizedBox(height: Space.md),
      Text(
        result.paid > 0 ? s.f(K.shopDoneBody, {'amount': Money.format(result.paid, cur), 'month': month}) : s[K.shopDoneNothing],
        textAlign: TextAlign.center,
        style: MariType.title2.copyWith(color: c.textPrimary),
      ),
      const SizedBox(height: Space.xxs),
      if (left != null)
        Text(
          s.f(left >= 0 ? K.shopDoneLeft : K.shopDoneOver, {'amount': Money.format(left.abs(), cur)}),
          textAlign: TextAlign.center,
          style: MariType.callout.copyWith(color: left >= 0 ? c.textPrimary : c.spend),
        ),
      if (result.prices > 0)
        Text(s.f(K.shopDonePrices, {'count': '${result.prices}'}), textAlign: TextAlign.center, style: MariType.callout.copyWith(color: c.textSecondary)),
      const SizedBox(height: Space.lg),
      MariButton(
        label: s[K.undo],
        variant: ButtonVariant.secondary,
        onPressed: () {
          result.undo();
          Navigator.of(context).pop();
        },
      ),
    ]);
  }
}

class _LeafPainter extends CustomPainter {
  const _LeafPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 104, size.height / 84);
    final leaf = Path()
      ..moveTo(8, 80)
      ..cubicTo(2, 32, 36, 4, 96, 4)
      ..cubicTo(98, 54, 70, 86, 18, 74)
      ..close();
    canvas.drawPath(leaf, Paint()..color = color);
    canvas.drawPath(
      Path()
        ..moveTo(8, 80)
        ..cubicTo(24, 54, 46, 34, 72, 21),
      Paint()
        ..color = const Color(0xB3FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_LeafPainter old) => old.color != color;
}

// -------------------------------------------------------------------- trip

/// A finished trip as its receipt. "Shop this again" makes a list from it.
Future<bool?> showTripSheet(BuildContext context, ShopList trip) => showMariSheet<bool>(
      context,
      builder: (_) => Consumer(builder: (context, ref, _) {
        final c = context.colors;
        final s = ref.watch(stringsProvider);
        final cur = ref.watch(displayCurrencyProvider);
        final rate = ref.watch(currentRateProvider);
        Widget line(String name, String? sub, String amount, {bool strong = false}) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: (strong ? MariType.headline : MariType.callout).copyWith(color: c.textPrimary)),
                    if (sub != null) Text(sub, style: MariType.footnote.copyWith(color: c.textSecondary)),
                  ]),
                ),
                const SizedBox(width: Space.sm),
                Text(amount, style: (strong ? MariType.headline : MariType.subhead).copyWith(color: c.textPrimary)),
              ]),
            );
        return _SheetBody(title: trip.name, leading: s[K.done], children: [
          _Label([if (trip.shop.isNotEmpty) trip.shop, s.dayLabel(trip.finishedAt!, ref.read(clockProvider)())].join(' · ')),
          MariCard(
            child: SeparatedColumn(children: [
              for (final i in trip.items)
                line(
                  i.name,
                  i.price == null || (i.qtyMilli == kOne && i.unit.isEmpty) ? null : '${formatQty(i.qtyMilli)}${i.unit.isEmpty ? '' : ' ${i.unit}'} × ${Money.format(i.price!.inCurrency(cur, rate), cur)}',
                  i.price == null ? s[K.shopNoPrice] : Money.format(i.total(cur, rate), cur),
                ),
              line(s[K.shopTotal], null, Money.format(trip.total(cur, rate), cur), strong: true),
            ]),
          ),
          const SizedBox(height: Space.md),
          MariButton(
            label: s[K.shopAgainButton],
            icon: Icons.replay_rounded,
            onPressed: trip.items.isEmpty
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await ref.read(shopControllerProvider).shopAgain(trip);
                    nav.pop(true);
                  },
          ),
        ]);
      }),
    );
