import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../domain/month_tree.dart';
import '../../domain/tree_tones.dart';
import '../../widgets/hero_ground.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheet.dart';
import 'month_tree_view.dart';

/// A finished month as a card worth keeping: its tree, three numbers, one
/// kind sentence and the Mari mark. "Share this tree" sends the card as a
/// picture. It carries no amounts and no names, so it is safe to post.
Future<void> showSeasonRecap(BuildContext context, Season season) {
  return showMariSheet<void>(context, builder: (_) => SeasonRecapSheet(season: season));
}

class SeasonRecapSheet extends ConsumerStatefulWidget {
  const SeasonRecapSheet({super.key, required this.season});
  final Season season;

  @override
  ConsumerState<SeasonRecapSheet> createState() => _SeasonRecapSheetState();
}

class _SeasonRecapSheetState extends ConsumerState<SeasonRecapSheet> {
  final _card = GlobalKey();
  bool _sharing = false;

  Future<void> _share(String name) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary = _card.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png', name: '$name.png')],
      ));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final cats = ref.watch(categoryMapProvider);
    final lang = ref.watch(settingsProvider.select((x) => x.language));
    final budgetUsd = ref.watch(budgetTotalUsdProvider);
    final season = widget.season;
    final monthName = s.month(season.month.month);

    final light = season.count({DayTone.light});
    final gold = season.count({DayTone.gold});
    final used = budgetUsd > 0 ? season.spentUsd / budgetUsd : null;
    final quiet = ref.watch(quietDaysProvider).where((d) => d.year == season.month.year && d.month == season.month.month).length;

    final top = season.topCategoryId == null ? null : cats[season.topCategoryId]?.name(lang);
    final sentence = [
      if (top != null) s.f(K.v4RecapTop, {'category': top}),
      if (used != null) used <= 1 ? s[K.v4RecapInside] : s[K.v4RecapOver],
    ].join(' ');

    final facts = <(String, String)>[
      ('$light', s[K.v4RecapLight]),
      if (used != null) ('${(used * 100).round()}%', s[K.v4RecapBudget]) else ('$quiet', s[K.v4RecapQuiet]),
      ('$gold', s[K.v4RecapGold]),
    ];

    final card = RepaintBoundary(
      key: _card,
      child: HeroGround(
        radius: 28,
        shadow: false,
        padding: const EdgeInsets.fromLTRB(Space.gutter, 22, Space.gutter, Space.gutter),
        child: Builder(builder: (context) {
          final h = context.colors.hero;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              s.f(K.v4RecapEyebrow, {'month': monthName, 'year': '${season.month.year}'}).toUpperCase(),
              style: MariType.caption.copyWith(color: h.inkSecondary, letterSpacing: 0.6),
            ),
            const SizedBox(height: Space.xxs),
            Text(s.f(K.v4RecapLeaves, {'leaves': '${season.leaves}'}), style: MariType.title1.copyWith(fontSize: 34, height: 40 / 34, color: h.ink)),
            SizedBox(
              height: 200,
              child: MonthTreeView(
                year: season.month.year,
                month: season.month.month,
                tones: season.tones,
                animate: false,
                semanticLabel: s.f(K.treeSemantics, {'month': monthName, 'leaves': '${season.leaves}'}),
              ),
            ),
            Row(children: [
              for (var i = 0; i < facts.length; i++) ...[
                if (i > 0) const SizedBox(width: Space.xs),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(14)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(facts[i].$1, style: MariType.section.copyWith(color: h.ink)),
                      Text(facts[i].$2, maxLines: 2, style: MariType.footnote.copyWith(fontSize: 12, height: 16 / 12, color: h.inkSecondary)),
                    ]),
                  ),
                ),
              ],
            ]),
            if (sentence.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(sentence, style: MariType.callout.copyWith(color: h.ink)),
            ],
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text(s[K.v4RecapGrownIn], style: MariType.footnote.copyWith(fontSize: 12, color: h.inkSecondary))),
              Text.rich(TextSpan(children: [
                TextSpan(text: 'Mari', style: MariType.headline.copyWith(fontFamily: MariType.displayFamily, color: h.ink)),
                TextSpan(text: '.', style: MariType.headline.copyWith(fontFamily: MariType.displayFamily, color: context.colors.warm)),
              ])),
            ]),
          ]);
        }),
      ),
    );

    return Column(mainAxisSize: MainAxisSize.min, children: [
      SheetHeader(title: s.f(K.v4RecapTitle, {'month': monthName}), leading: s[K.done]),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xxs, Space.gutter, Space.xl),
          children: [
            card,
            const SizedBox(height: Space.md),
            MariButton(
              label: s[K.v4Share],
              icon: Icons.ios_share_rounded,
              onPressed: _sharing ? null : () => _share('mari-${monthName.toLowerCase()}-${season.month.year}'),
            ),
            const SizedBox(height: Space.sm),
            Text(s[K.v4ShareNote], textAlign: TextAlign.center, style: MariType.footnote.copyWith(color: c.textSecondary)),
          ],
        ),
      ),
    ]);
  }
}
