import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../domain/shop.dart';
import '../../widgets/keypad.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheet.dart';

/// What the item sheet was closed with, when it changed the list itself.
enum ItemSheetResult { removed }

/// One item: its price on the keypad, how many, and whether it can wait.
Future<ItemSheetResult?> showItemSheet(BuildContext context, ShopItem item) =>
    showMariSheet<ItemSheetResult>(context, builder: (_) => _ItemSheet(item: item));

class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({required this.item});
  final ShopItem item;

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.item.name);
  late final Currency _currency = ref.read(displayCurrencyProvider);
  late String _digits;
  late int _qty = widget.item.qtyMilli;
  late bool _canWait = widget.item.canWait;

  /// Until a key is pressed the price shown is only a view of the stored one,
  /// possibly converted, and must not be written back.
  bool _typed = false;

  int get _step => widget.item.unit.isEmpty ? kOne : kOne ~/ 4;

  @override
  void initState() {
    super.initState();
    final p = widget.item.price;
    _digits = p == null ? '' : Money.plain(p.inCurrency(_currency, ref.read(currentRateProvider)));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _key(String k) => setState(() {
        // The first digit replaces the old price; delete edits it.
        _digits = applyKey(_typed || k == 'del' ? _digits : '', k);
        _typed = true;
      });

  Price? get _typedPrice {
    final minor = Money.parseToMinor(_digits);
    return minor == null || minor == 0 ? null : Price(minor, _currency);
  }

  Future<void> _save({bool? done}) async {
    final old = widget.item;
    final name = _name.text.trim().isEmpty ? old.name : _name.text.trim();
    final isDone = done ?? old.done;
    var next = old.copyWith(
      name: name,
      aisle: shopKey(name) == shopKey(old.name) ? old.aisle : aisleOf(name),
      qtyMilli: _qty,
      canWait: _canWait,
      done: isDone,
    );
    if (_typed) {
      // In the store it's what the shelf said; at home it's a new estimate.
      next = isDone && done != false
          ? next.copyWith(actual: () => _typedPrice)
          : next.copyWith(estimate: () => _typedPrice, actual: () => null);
    }
    HapticFeedback.lightImpact();
    Navigator.of(context).pop();
    await ref.read(shopControllerProvider).updateItem(next);
  }

  String _hint(Strings s, double rate) {
    final price = _typed ? _typedPrice : widget.item.price;
    if (price != null && _qty != kOne) {
      final total = widget.item.copyWith(qtyMilli: _qty, actual: () => price).total(_currency, rate);
      return s.f(K.shopTimes, {'amount': Money.format(total, _currency), 'qty': '${formatQty(_qty)}${widget.item.unit.isEmpty ? '' : ' ${widget.item.unit}'}'});
    }
    final known = ref.watch(priceBookProvider)[shopKey(widget.item.name)];
    if (known == null) return s[K.shopPriceForOne];
    final low = known.log.length > 1 ? known.lowest(rate) : known.last;
    final when = s.dayLabel(low.at, ref.read(clockProvider)());
    return s.f(known.log.length > 1 ? K.shopLowest : K.shopLastPaid, {
      'amount': Money.format(low.price.inCurrency(_currency, rate), _currency),
      'where': low.shop.isEmpty ? when : '${low.shop}, $when',
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final rate = ref.watch(currentRateProvider);
    final done = widget.item.done;

    return Column(mainAxisSize: MainAxisSize.min, children: [
      SheetHeader(title: widget.item.name, leading: s[K.cancel]),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              liveRegion: true,
              label: s[K.shopPriceForOne],
              value: '${_currency.symbol} $_digits',
              child: ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: 6),
                      child: Text(_currency.symbol, style: MariType.title2.copyWith(color: c.textSecondary)),
                    ),
                    Text(
                      _digits.isEmpty ? '0' : _digits,
                      style: MariType.amountEntry.copyWith(fontSize: 44, height: 52 / 44, letterSpacing: -1, color: _digits.isEmpty ? c.textTertiary : c.textPrimary),
                    ),
                  ]),
                ),
              ),
            ),
            Text(_hint(s, rate), textAlign: TextAlign.center, style: MariType.footnote.copyWith(color: c.textSecondary)),
            const SizedBox(height: Space.sm),
            MariKeypad(onKey: _key, deleteLabel: s[K.deleteDigit]),
            const SizedBox(height: Space.sm),
            MariCard(
              child: SeparatedColumn(children: [
                Padding(
                  padding: const EdgeInsets.only(left: Space.md, right: Space.xxs),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        widget.item.unit.isEmpty ? s[K.shopHowMany] : s.f(K.shopHowManyUnit, {'unit': widget.item.unit}),
                        style: MariType.callout.copyWith(color: c.textPrimary),
                      ),
                    ),
                    _StepButton(icon: Icons.remove_rounded, label: s[K.shopLess], onTap: _qty > _step ? () => setState(() => _qty -= _step) : null),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 40),
                      child: Text(formatQty(_qty), textAlign: TextAlign.center, style: MariType.headline.copyWith(color: c.textPrimary)),
                    ),
                    _StepButton(icon: Icons.add_rounded, label: s[K.shopMore], onTap: () => setState(() => _qty += _step)),
                  ]),
                ),
                MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
                    child: Row(children: [
                      Expanded(child: Text(s[K.shopCanWaitLong], style: MariType.callout.copyWith(color: c.textPrimary))),
                      MariSwitch(value: _canWait, onChanged: (v) => setState(() => _canWait = v)),
                    ]),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: Space.sm),
            Row(children: [
              Expanded(child: MariTextField(controller: _name, hint: s[K.shopItemName], textInputAction: TextInputAction.done)),
              const SizedBox(width: Space.xs),
              HeaderIconButton(
                icon: Icons.delete_outline_rounded,
                label: s[K.shopRemove],
                onTap: () => Navigator.of(context).pop(ItemSheetResult.removed),
              ),
            ]),
            const SizedBox(height: Space.sm),
          ]),
        ),
      ),
      // The two ways out stay in reach however small the phone is.
      SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: Space.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
          child: Row(children: [
            Expanded(
              child: MariButton(
                label: done ? s[K.shopTakeOut] : s[K.shopSaveToList],
                variant: ButtonVariant.secondary,
                small: true,
                onPressed: () => _save(done: false),
              ),
            ),
            const SizedBox(width: Space.xs),
            Expanded(
              child: MariButton(label: done ? s[K.save] : s[K.shopPutInBasket], small: true, onPressed: () => _save(done: true)),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      child: SizedBox(
        width: Space.tapTarget,
        height: Space.tapTarget,
        child: Icon(icon, color: onTap == null ? c.textTertiary : c.accent),
      ),
    );
  }
}
