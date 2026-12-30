import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/keypad.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheet.dart';

/// A US$ ⇄ ZiG converter at the rate Mari already has, so it works offline.
/// It opens from Home's rate tile: people convert many times a day.
Future<void> showConvertSheet(BuildContext context) {
  return showMariSheet<void>(context, builder: (_) => const ConvertSheet());
}

class ConvertSheet extends ConsumerStatefulWidget {
  const ConvertSheet({super.key});

  @override
  ConsumerState<ConvertSheet> createState() => _ConvertSheetState();
}

class _ConvertSheetState extends ConsumerState<ConvertSheet> {
  late Currency _from;
  late String _digits;

  /// Everyday amounts: a kombi fare, a bundle, a shop.
  static const _presets = {
    Currency.usd: ['1', '5', '10', '20', '50'],
    Currency.zig: ['50', '100', '250', '500', '1000'],
  };

  @override
  void initState() {
    super.initState();
    _from = ref.read(displayCurrencyProvider);
    _digits = _from == Currency.usd ? '20' : '500';
  }

  void _swap() {
    HapticFeedback.selectionClick();
    setState(() {
      _from = _from.other;
      _digits = _from == Currency.usd ? '20' : '500';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final rate = ref.watch(currentRateProvider);
    final manual = ref.watch(settingsProvider.select((x) => x.useManualRate));
    final minor = Money.parseToMinor(_digits) ?? 0;
    final to = _from.other;
    final out = Money.convert(minor, _from, to, rate);

    String name(Currency x) => x == Currency.usd ? s[K.usDollars] : 'ZiG';

    Widget side(Currency cur, int amount, {required bool result}) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(Space.md, 14, Space.md, Space.md),
          decoration: BoxDecoration(color: result ? c.accentSoft : c.surface, borderRadius: Radii.cardAll),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name(cur).toUpperCase(), style: MariType.caption.copyWith(color: c.textSecondary)),
            const SizedBox(height: Space.xxs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Money.format(amount, cur, cents: result || _digits.contains('.')),
                style: MariType.title1.copyWith(fontSize: 40, height: 46 / 40, color: result ? c.accent : c.textPrimary),
              ),
            ),
          ]),
        );

    return Column(mainAxisSize: MainAxisSize.min, children: [
      SheetHeader(title: s[K.v4Convert], leading: s[K.done]),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(alignment: Alignment.center, children: [
              Column(children: [
                Semantics(liveRegion: true, child: side(_from, minor, result: false)),
                const SizedBox(height: Space.bento),
                Semantics(liveRegion: true, child: side(to, out, result: true)),
              ]),
              Pressable(
                onTap: _swap,
                semanticLabel: s[K.v4Swap],
                child: Container(
                  width: Space.tapTarget,
                  height: Space.tapTarget,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.background, width: 5),
                  ),
                  child: Icon(Icons.swap_vert_rounded, color: c.accent),
                ),
              ),
            ]),
            const SizedBox(height: Space.sm),
            Text(
              s.f(K.v4ConvertNote, {'rate': Money.formatRate(rate), 'source': manual ? s[K.rateMine] : s[K.rateOfficial]}),
              textAlign: TextAlign.center,
              style: MariType.footnote.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: Space.sm),
            Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
              for (final p in _presets[_from]!)
                Pill(
                  label: '${_from.symbol} $p',
                  selected: _digits == p,
                  onTap: () => setState(() => _digits = p),
                ),
            ]),
            const SizedBox(height: Space.sm),
            MariKeypad(onKey: (k) => setState(() => _digits = applyKey(_digits, k)), deleteLabel: s[K.deleteDigit]),
          ]),
        ),
      ),
    ]);
  }
}
