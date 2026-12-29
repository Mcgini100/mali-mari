import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../domain/shop.dart';
import '../../widgets/hero_ground.dart';
import '../../widgets/money.dart';
import '../../widgets/primitives.dart';
import '../../widgets/undo_snack_bar.dart';
import 'item_sheet.dart';
import 'list_sheets.dart';
import 'prices_screen.dart';
import 'shelf_view.dart';

/// One list, no modes. Plan it at home, tick it off in the store: the figure
/// on top always answers "what will be left if I buy all of this?"
class ShopScreen extends ConsumerStatefulWidget {
  const ShopScreen({super.key});

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  final _rows = <String, GlobalKey>{};
  String? _found;
  Timer? _foundTimer;

  /// Room the docked add box takes above the tab bar.
  static const double _addBox = 66;

  @override
  void dispose() {
    _foundTimer?.cancel();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  ShopController get _shop => ref.read(shopControllerProvider);

  void _undoable(String text, VoidCallback undo) {
    final s = ref.read(stringsProvider);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(undoSnackBar(text: text, undoLabel: s[K.undo], onUndo: undo, lift: _addBox + Space.sm));
  }

  Future<void> _add(ShopList list, ParsedLine line) async {
    _query.clear();
    setState(() {});
    HapticFeedback.lightImpact();
    await _shop.add(list.id, [line]);
  }

  void _submit(ShopList list) {
    final line = parseShopLine(_query.text, ref.read(displayCurrencyProvider));
    if (line != null) _add(list, line);
    _focus.requestFocus(); // straight on to the next item
  }

  /// Several lines pasted into the add box open the paste sheet instead.
  void _typed(String v) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {});
  }

  void _pasted(String text) {
    if (RegExp(r'[\n\t]').hasMatch(text.trim())) {
      _query.clear();
      setState(() {});
      unawaited(showPasteSheet(context, text: text));
      return;
    }
    final sel = _query.selection;
    final at = sel.isValid ? sel : TextSelection.collapsed(offset: _query.text.length);
    final next = _query.text.replaceRange(at.start, at.end, text);
    _query.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: at.start + text.length));
    setState(() {});
  }

  void _goTo(ShopItem item) {
    _query.clear();
    _focus.unfocus();
    _foundTimer?.cancel();
    setState(() => _found = item.id);
    _foundTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _found = null);
    });
    final ctx = _rows[item.id]?.currentContext;
    if (ctx != null) {
      unawaited(Scrollable.ensureVisible(ctx, alignment: 0.4, duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.sheetRise, curve: Motion.sheetCurve));
    }
  }

  Future<void> _openItem(ShopList list, ShopItem item) async {
    _focus.unfocus();
    final result = await showItemSheet(context, item);
    if (result != ItemSheetResult.removed || !mounted) return;
    final undo = await _shop.removeItem(list.id, item.id);
    if (mounted) _undoable(ref.read(stringsProvider).f(K.shopRemoved, {'name': item.name}), undo);
  }

  void _toggle(ShopItem item) {
    HapticFeedback.selectionClick();
    _shop.updateItem(item.copyWith(done: !item.done));
  }

  Future<void> _menu(ShopList list) async {
    final s = ref.read(stringsProvider);
    final action = await showListMenu(context, list);
    if (!mounted || action == null) return;
    switch (action) {
      case ListAction.edit:
        await showEditListSheet(context, list);
      case ListAction.paste:
        await showPasteSheet(context);
      case ListAction.copy:
        await Clipboard.setData(ClipboardData(text: listAsText(list, ref.read(displayCurrencyProvider), ref.read(currentRateProvider))));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s[K.shopCopiedToast]), margin: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, _addBox + Space.sm)));
      case ListAction.delete:
        final undo = await _shop.deleteList(list);
        if (mounted) _undoable(s.f(K.shopDeleted, {'name': list.name}), undo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final loaded = ref.watch(openListsProvider).hasValue;
    final list = ref.watch(currentListProvider);
    final bottom = MediaQuery.paddingOf(context).bottom;

    void openPrices() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PricesScreen()));

    if (list == null) {
      return ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, bottom + Space.lg),
        children: [
          ScreenTitle(title: s[K.shop], trailing: HeaderIconButton(icon: Icons.sell_outlined, label: s[K.shopPricesTitle], onTap: openPrices)),
          if (loaded)
            MariCard(
              child: EmptyState(
                icon: Icons.shopping_basket_outlined,
                title: s[K.shopNoLists],
                body: s[K.shopNoListsBody],
                action: MariButton(label: s[K.shopNewList], small: true, expand: false, onPressed: () => showNewListSheet(context)),
              ),
            ),
        ],
      );
    }

    final cur = ref.watch(displayCurrencyProvider);
    final rate = ref.watch(currentRateProvider);
    final t = shopTotals(list, cur, rate);
    final toGet = [for (final i in list.items) if (!i.done && !i.aside) i];
    final basket = [for (final i in list.items) if (i.done && !i.aside) i];
    final aside = [for (final i in list.items) if (i.aside) i];
    final ids = {for (final i in list.items) i.id};
    _rows.removeWhere((id, _) => !ids.contains(id));

    Widget rows(List<ShopItem> items) => MariCard(
          child: ClipRRect(
            borderRadius: Radii.cardAll,
            child: SeparatedColumn(indent: 56, children: [
              for (final i in items)
                _ItemRow(
                  key: _rows.putIfAbsent(i.id, GlobalKey.new),
                  item: i,
                  currency: cur,
                  rate: rate,
                  highlighted: i.id == _found,
                  onToggle: () => _toggle(i),
                  onOpen: () => _openItem(list, i),
                  onPutBack: () => _shop.setAside(list.id, [i.id], aside: false),
                ),
            ]),
          ),
        );

    return Stack(fit: StackFit.expand, children: [
      SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, bottom + _addBox + Space.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(top: Space.xxs, bottom: Space.sm),
            child: Row(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Pressable(
                    onTap: () => showListsSheet(context),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: Space.tapTarget),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text(list.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: MariType.title1.copyWith(fontSize: 28, height: 34 / 28, color: c.textPrimary))),
                        Icon(Icons.expand_more_rounded, color: c.textSecondary),
                      ]),
                    ),
                  ),
                ),
              ),
              HeaderIconButton(icon: Icons.sell_outlined, label: s[K.shopPricesTitle], onTap: openPrices),
              HeaderIconButton(icon: Icons.more_horiz_rounded, label: s[K.shopOptions], onTap: () => _menu(list)),
            ]),
          ),
          _Hero(list: list, totals: t, currency: cur, rate: rate, onBudget: () => showEditListSheet(context, list), onItem: (i) => _openItem(list, i)),
          if (t.isOver) ...[
            const SizedBox(height: Space.bento),
            _FitCard(list: list, currency: cur, rate: rate, onLeave: (fit) async {
              final undo = await _shop.setAside(list.id, [for (final i in fit.items) i.id]);
              if (mounted) _undoable(s[K.shopLeftToast], undo);
            }),
          ],
          if (list.items.isEmpty) ...[
            const SizedBox(height: Space.md),
            MariCard(
              child: EmptyState(
                icon: Icons.edit_note_rounded,
                title: s[K.shopEmptyTitle],
                body: s[K.shopEmptyBody],
                action: MariButton(label: s[K.shopPaste], small: true, expand: false, variant: ButtonVariant.secondary, onPressed: () => showPasteSheet(context)),
              ),
            ),
          ],
          if (toGet.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            SectionHeader(
              title: s[K.shopToGet],
              trailing: Text(
                t.unpriced > 0 ? s.f(K.shopUnpriced, {'count': '${t.unpriced}'}) : itemCount(s, toGet.length),
                style: MariType.footnote.copyWith(color: c.textSecondary),
              ),
            ),
            rows(toGet),
          ],
          if (basket.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            SectionHeader(title: s[K.shopInBasket], trailing: Text(Money.format(t.basket, cur), style: MariType.footnote.copyWith(color: c.textSecondary))),
            rows(basket),
            const SizedBox(height: Space.md),
            MariButton(label: s[K.shopFinish], onPressed: () => showFinishSheet(context, list)),
          ],
          if (aside.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            SectionHeader(title: s[K.shopNextTime]),
            rows(aside),
          ],
        ]),
      ),
      Positioned(
        left: Space.sm,
        right: Space.sm,
        bottom: bottom + Space.xs,
        child: _AddBox(
          controller: _query,
          focusNode: _focus,
          list: list,
          currency: cur,
          rate: rate,
          onChanged: _typed,
          onPasted: _pasted,
          onSubmit: () => _submit(list),
          onGoTo: _goTo,
          onAddNamed: (name) {
            // "2 bre" then tapping Bread keeps the 2 and the price typed with it.
            final typed = parseShopLine(_query.text, cur);
            _add(list, ParsedLine(name: name, qtyMilli: typed?.unit.isEmpty ?? false ? typed!.qtyMilli : kOne, price: typed?.unit.isEmpty ?? false ? typed!.price : null));
          },
        ),
      ),
    ]);
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.list, required this.totals, required this.currency, required this.rate, required this.onBudget, required this.onItem});
  final ShopList list;
  final ShopTotals totals;
  final Currency currency;
  final double rate;
  final VoidCallback onBudget;
  final ValueChanged<ShopItem> onItem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final h = context.colors.hero;
    final t = totals;
    final title = t.isOver ? s[K.shopOver] : (t.leftCount > 0 ? s[K.shopLeftAfter] : s[K.shopLeftToSpend]);

    Widget part(String label, int minor, CrossAxisAlignment align) => Column(crossAxisAlignment: align, children: [
          Text(label, style: MariType.footnote.copyWith(color: h.inkSecondary)),
          Text(Money.format(minor, currency), style: MariType.headline.copyWith(color: h.ink)),
        ]);

    return HeroGround(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 18, Space.gutter, Space.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(title, style: MariType.subhead.copyWith(color: h.inkSecondary))),
          const SizedBox(width: Space.xs),
          Segmented<Currency>(
            values: const [Currency.usd, Currency.zig],
            labelOf: (x) => x.symbol,
            selected: currency,
            onHero: true,
            onChanged: (x) => ref.read(settingsProvider.notifier).edit((v) => v.copyWith(displayCurrency: x)),
          ),
        ]),
        const SizedBox(height: Space.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedMoney(minor: t.left, currency: currency, style: MariType.display.copyWith(color: t.isOver ? h.over : h.ink)),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Pressable(
            onTap: onBudget,
            child: SizedBox(
              height: Space.tapTarget,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(s.f(K.shopOf, {'amount': Money.format(t.budget, currency)}), style: MariType.subhead.copyWith(color: h.inkSecondary)),
                const SizedBox(width: 6),
                Icon(Icons.edit_outlined, size: 16, color: h.inkSecondary),
              ]),
            ),
          ),
        ),
        ShelfView(list: list, currency: currency, rate: rate, onTap: onItem, semanticLabel: '$title: ${Money.format(t.left.abs(), currency)}'),
        const SizedBox(height: Space.sm),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: part(s[K.shopInBasket], t.basket, CrossAxisAlignment.start)),
          part(s[K.shopStillToGet], t.toGet, CrossAxisAlignment.end),
        ]),
      ]),
    );
  }
}

/// Over budget: the smallest thing that can wait, offered in one tap.
class _FitCard extends ConsumerWidget {
  const _FitCard({required this.list, required this.currency, required this.rate, required this.onLeave});
  final ShopList list;
  final Currency currency;
  final double rate;
  final ValueChanged<ShopFit> onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final fit = fitToBudget(list, currency, rate);
    final names = fit?.items.map((i) => i.name).toList() ?? const <String>[];
    final joined = names.length < 2 ? names.join() : s.f(K.shopAnd, {'a': names.sublist(0, names.length - 1).join(', '), 'b': names.last});
    return MariCard(
      color: c.spendSoft,
      padding: const EdgeInsets.all(Space.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          fit == null ? s[K.shopFitNone] : s[fit.enough ? K.shopFitTitle : K.shopFitCloser],
          style: MariType.headline.copyWith(color: c.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          fit == null ? s[K.shopFitNoneBody] : s.f(names.length == 1 ? K.shopFitOne : K.shopFitMany, {'names': joined, 'amount': Money.format(fit.saves, currency)}),
          style: MariType.callout.copyWith(color: c.textPrimary),
        ),
        if (fit != null) ...[
          const SizedBox(height: Space.sm),
          MariButton(label: s[K.shopFitButton], small: true, variant: ButtonVariant.secondary, onPressed: () => onLeave(fit)),
        ],
      ]),
    );
  }
}

class _ItemRow extends ConsumerWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.currency,
    required this.rate,
    required this.highlighted,
    required this.onToggle,
    required this.onOpen,
    required this.onPutBack,
  });

  final ShopItem item;
  final Currency currency;
  final double rate;
  final bool highlighted;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback onPutBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final p = item.price;
    final many = item.qtyMilli != kOne || item.unit.isNotEmpty;
    final qty = '${formatQty(item.qtyMilli)}${item.unit.isEmpty ? '' : ' ${item.unit}'}';
    final sub = !many ? null : (p == null ? qty : '$qty × ${Money.format(p.inCurrency(currency, rate), currency)}');
    final diff = item.done && item.actual != null && item.estimate != null
        ? item.actual!.inCurrency(currency, rate) - item.estimate!.inCurrency(currency, rate)
        : 0;

    final amount = p == null
        ? Text(s[K.shopAddPrice], style: MariType.subhead.copyWith(color: c.accent, fontWeight: FontWeight.w600))
        : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(Money.format(item.total(currency, rate), currency), style: MariType.headline.copyWith(fontSize: 16, color: c.textPrimary)),
            if (diff != 0)
              Text(
                s.f(diff > 0 ? K.shopUp : K.shopDown, {'amount': Money.format(diff.abs(), currency)}),
                style: MariType.footnote.copyWith(color: diff > 0 ? c.spend : c.income),
              ),
          ]);

    return AnimatedContainer(
      duration: Motion.sheetRise,
      color: highlighted ? c.warmSoft : c.surface.withValues(alpha: 0),
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(children: [
        if (item.aside)
          const SizedBox(width: Space.md)
        else
          Semantics(
            checked: item.done,
            button: true,
            label: item.name,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: SizedBox(
                width: 56,
                height: 60,
                child: Center(
                  child: AnimatedContainer(
                    duration: Motion.press,
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: item.done ? c.accent : c.accent.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: item.done ? c.accent : c.textTertiary, width: 2),
                    ),
                    child: item.done ? Icon(Icons.check_rounded, size: 19, color: c.onAccent) : null,
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: Pressable(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(item.name, style: MariType.body.copyWith(height: 21 / 17, color: item.done ? c.textSecondary : c.textPrimary)),
                    if (sub != null || (item.canWait && !item.done && !item.aside))
                      Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (sub != null) Text(sub, style: MariType.footnote.copyWith(color: c.textSecondary)),
                        if (item.canWait && !item.done && !item.aside)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(color: c.warningSoft, borderRadius: BorderRadius.circular(6)),
                            child: Text(s[K.shopCanWait], style: MariType.footnote.copyWith(color: c.warningInk)),
                          ),
                      ]),
                  ]),
                ),
                const SizedBox(width: Space.sm),
                if (!item.aside) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 130), child: FittedBox(fit: BoxFit.scaleDown, child: amount)),
              ]),
            ),
          ),
        ),
        if (item.aside)
          Pressable(
            onTap: onPutBack,
            child: Container(
              constraints: const BoxConstraints(minHeight: Space.tapTarget),
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              alignment: Alignment.center,
              child: Text(s[K.shopPutBack], style: MariType.subhead.copyWith(color: c.accent, fontWeight: FontWeight.w600)),
            ),
          )
        else
          const SizedBox(width: Space.md),
      ]),
    );
  }
}

/// One box that finds and adds. What it understood is shown while typing, so
/// nothing about "2 bread 1.10" has to be learnt or trusted.
class _AddBox extends ConsumerWidget {
  const _AddBox({
    required this.controller,
    required this.focusNode,
    required this.list,
    required this.currency,
    required this.rate,
    required this.onChanged,
    required this.onPasted,
    required this.onSubmit,
    required this.onGoTo,
    required this.onAddNamed,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ShopList list;
  final Currency currency;
  final double rate;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onPasted;
  final VoidCallback onSubmit;
  final ValueChanged<ShopItem> onGoTo;
  final ValueChanged<String> onAddNamed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final book = ref.watch(priceBookProvider);
    final q = controller.text.trim();
    final help = <Widget>[];

    Widget suggestion(String name, String note, VoidCallback onTap) => Pressable(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: Space.tapTarget),
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
            child: Row(children: [
              Expanded(flex: 3, child: Text(name, style: MariType.subhead.copyWith(color: c.textPrimary, fontWeight: FontWeight.w600))),
              const SizedBox(width: Space.sm),
              Expanded(flex: 2, child: Text(note, textAlign: TextAlign.end, style: MariType.footnote.copyWith(color: c.textSecondary))),
            ]),
          ),
        );

    if (q.isNotEmpty) {
      final line = parseShopLine(q, currency);
      final hits = findInShop(list, book, q, limit: 2);
      final key = line == null ? null : shopKey(line.name);
      String money(Price p) => Money.format(p.inCurrency(currency, rate), currency);
      for (final i in hits.on) {
        help.add(suggestion(i.name, s[i.aside ? K.shopNextTime : (i.done ? K.shopInBasket : K.shopOnList)], () => onGoTo(i)));
      }
      for (final p in hits.past) {
        if (shopKey(p.name) != key) help.add(suggestion(p.name, s.f(K.shopAddAt, {'price': money(p.last.price)}), () => onAddNamed(p.name)));
      }
      for (final n in hits.common) {
        if (shopKey(n) != key) help.add(suggestion(n, s[K.shopAdd], () => onAddNamed(n)));
      }
      final String hint;
      if (line == null) {
        hint = s[K.shopAddHelp];
      } else {
        final more = hits.on.any((i) => shopKey(i.name) == key && !i.done && !i.aside);
        final last = book[key]?.last.price;
        hint = s.f(more ? K.shopAddMore : K.shopAddLine, {'name': line.name, 'qty': '${formatQty(line.qtyMilli)}${line.unit.isEmpty ? '' : ' ${line.unit}'}'}) +
            (line.price != null
                ? s.f(K.shopAt, {'price': money(line.price!)})
                : last != null
                    ? s.f(K.shopAtLast, {'price': money(last)})
                    : s[K.shopNoPriceYet]);
      }
      if (help.isNotEmpty) help.add(Container(height: 0.5, color: c.separator));
      help.add(Padding(
        padding: const EdgeInsets.fromLTRB(Space.md, 10, Space.md, Space.xxs),
        child: Semantics(liveRegion: true, child: Text(hint, style: MariType.footnote.copyWith(color: c.textSecondary))),
      ));
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: Radii.cardAll,
        border: Border.all(color: c.separator),
        boxShadow: const [BoxShadow(color: Color(0x2914211F), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -6)],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...help,
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 4, 4, 4),
          child: Row(children: [
            Expanded(
              child: Actions(
                actions: {PasteTextIntent: _PasteAction(onPasted)},
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  onChanged: onChanged,
                  onSubmitted: (_) => onSubmit(),
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  style: MariType.body.copyWith(color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: s[K.shopAddHint],
                    hintStyle: MariType.body.copyWith(color: c.textTertiary),
                    hintMaxLines: 1,
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
            Pressable(
              onTap: onSubmit,
              semanticLabel: s[K.shopAddButton],
              child: Container(
                width: Space.tapTarget,
                height: Space.tapTarget,
                decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(18)),
                child: Icon(Icons.add_rounded, color: c.onAccent),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Paste from a keyboard shortcut or the selection menu, with its line breaks
/// intact (a one-line field would join the rows of a spreadsheet together).
class _PasteAction extends Action<PasteTextIntent> {
  _PasteAction(this.onPasted);
  final ValueChanged<String> onPasted;

  @override
  Object? invoke(PasteTextIntent intent) {
    unawaited(Clipboard.getData(Clipboard.kTextPlain).then((d) {
      final text = d?.text ?? '';
      if (text.isNotEmpty) onPasted(text);
    }));
    return null;
  }
}
