import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../domain/month_tree.dart';
import '../../domain/tree_tones.dart';
import '../../widgets/budget_widgets.dart';
import '../../widgets/entry_tile.dart';
import '../../widgets/hero_ground.dart';
import '../../widgets/money.dart';
import '../../widgets/primitives.dart';
import '../convert/convert_sheet.dart';
import '../entry/entry_sheet.dart';
import '../history/history_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../tree/day_sheet.dart';
import '../tree/leaf_key_sheet.dart';
import '../tree/month_tree_view.dart';
import '../tree/season_recap_sheet.dart';
import 'home_state.dart';

/// The screen people open Mari for. One object answers the month (what is
/// left, the pace, the tree it grew), then two tiles answer the day (what is
/// left for today, what the ZiG is doing). In the evening a card asks one
/// small question to close the day. Everything else on the screen is a list.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenTab});

  /// Switches the shell to another tab (1 = shop, 2 = budgets).
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final state = ref.watch(homeStateProvider);
    final month = ref.watch(currentMonthProvider);
    final today = ref.watch(todayProvider);
    final lines = ref.watch(budgetLinesProvider(month));
    final entries = ref.watch(monthEntriesProvider(month)).asData?.value;
    final pending = ref.watch(pendingEntriesProvider).asData?.value ?? const [];

    // Read at build time, so the greeting is right whenever the screen is redrawn.
    final greeting = switch (DayPart.of(ref.watch(clockProvider)())) {
      DayPart.morning => s[K.greetMorning],
      DayPart.afternoon => s[K.greetAfternoon],
      DayPart.evening => s[K.greetEvening],
    };

    // For the first days of a month, last month's finished tree is offered.
    Season? finished;
    if (today.day <= 3) {
      final seasons = ref.watch(seasonsProvider);
      finished = seasons?.where((x) => x.month.isSameAs(month.previous) && x.leaves > 0).firstOrNull;
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, MediaQuery.paddingOf(context).bottom + Space.lg),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.xxs, bottom: Space.sm),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.longDate(today).replaceFirst(',', ' ·').toUpperCase(), style: MariType.caption.copyWith(color: c.textSecondary, letterSpacing: 0.6)),
                const SizedBox(height: 2),
                Text(greeting, style: MariType.greeting.copyWith(color: c.textPrimary)),
              ]),
            ),
            HeaderIconButton(icon: Icons.receipt_long_rounded, label: s[K.history], onTap: () => openHistory(context)),
            HeaderIconButton(
              icon: Icons.settings_rounded,
              label: s[K.settings],
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
          ]),
        ),

        _MonthCard(state: state),

        if (finished != null) ...[
          const SizedBox(height: Space.bento),
          _SeasonBanner(season: finished),
        ],

        if (state != null) ...[
          const SizedBox(height: Space.bento),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _TodayTile(state: state, onTap: () => showDaySheet(context, today))),
              const SizedBox(width: Space.bento),
              const Expanded(child: _RateTile()),
            ]),
          ),
          if (state.showCloseDay) ...[
            const SizedBox(height: Space.bento),
            _CloseDayCard(state: state),
          ],
        ],

        if (pending.isNotEmpty) ...[
          const SizedBox(height: Space.bento),
          _ReviewBanner(count: pending.length),
        ],

        if (lines != null) ...[
          const SizedBox(height: 28),
          SectionHeader(title: s[K.budgets], action: lines.isEmpty ? null : s[K.seeAll], onAction: () => onOpenTab(2)),
          if (lines.isEmpty)
            MariCard(
              child: EmptyState(
                icon: Icons.pie_chart_outline_rounded,
                title: s[K.noBudgetsTitle],
                body: s[K.noBudgetsBody],
                action: MariButton(label: s[K.setALimit], small: true, expand: false, onPressed: () => onOpenTab(2)),
              ),
            )
          else
            MariCard(child: SeparatedColumn(children: [for (final l in lines.take(3)) BudgetLineTile(line: l)])),
        ],

        if (entries != null) ...[
          const SizedBox(height: 28),
          SectionHeader(title: s[K.recent], action: entries.isEmpty ? null : s[K.seeAll], onAction: () => openHistory(context)),
          if (entries.isEmpty)
            MariCard(child: EmptyState(icon: Icons.eco_rounded, title: s[K.noEntriesTitle], body: s[K.noEntriesBody]))
          else
            MariCard(
              child: SeparatedColumn(children: [
                for (final e in entries.take(4))
                  EntryTile(entry: e, onTap: () => showEntrySheet(context, entry: e, mode: EntrySheetMode.edit)),
              ]),
            ),
        ],
      ],
    );
  }
}

/// The month in one object, on the deep teal hero ground: what is left, how
/// that sits against the calendar, and the tree the month has grown so far.
class _MonthCard extends ConsumerWidget {
  const _MonthCard({required this.state});

  /// Null while the first read is on its way; the card keeps its size so
  /// nothing below it jumps.
  final HomeState? state;

  static const double _treeHeight = 196;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final st = state;

    return HeroGround(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 18, Space.gutter, Space.xxs),
      child: Builder(builder: (context) {
        final h = context.colors.hero;
        if (st == null) return const SizedBox(height: _treeHeight + 150);
        final monthName = s.month(st.month.month);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(
                st.hasBudget ? s.f(K.leftToSpendIn, {'month': monthName}) : s.f(K.spentInMonth, {'month': monthName}),
                style: MariType.subhead.copyWith(color: h.inkSecondary),
              ),
            ),
            const SizedBox(width: Space.xs),
            Segmented<Currency>(
              values: const [Currency.usd, Currency.zig],
              labelOf: (x) => x.symbol,
              selected: st.display,
              onHero: true,
              onChanged: (x) => ref.read(settingsProvider.notifier).edit((v) => v.copyWith(displayCurrency: x)),
            ),
          ]),
          const SizedBox(height: Space.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              minor: st.heroMinor,
              currency: st.display,
              style: MariType.display.copyWith(color: st.isOver ? h.over : h.ink),
            ),
          ),
          if (st.hasBudget) ...[
            const SizedBox(height: Space.xs),
            PaceTrack(
              used: st.usedFraction,
              elapsed: st.elapsedFraction,
              pace: st.pace,
              onHero: true,
              semanticLabel: s.f(K.paceLine, {
                'day': '${st.now.day}',
                'days': '${st.month.days}',
                'used': '${(st.usedFraction * 100).round()}',
                'elapsed': '${(st.elapsedFraction * 100).round()}',
              }),
            ),
            const SizedBox(height: Space.xs),
            _paceSentence(s, st, monthName, h),
          ],
          SizedBox(
            height: _treeHeight,
            child: MonthTreeView(
              year: st.month.year,
              month: st.month.month,
              tones: st.tones,
              reveal: true,
              semanticLabel: s.f(K.treeSemantics, {'month': monthName, 'leaves': '${st.leaves}'}),
              onDayTap: (d) => showDaySheet(context, DateTime(st.month.year, st.month.month, d)),
            ),
          ),
          Row(children: [
            Expanded(
              child: Text(
                s.f(K.treeLeavesDay, {'leaves': '${st.leaves}', 'day': '${st.now.day}'}),
                style: MariType.footnote.copyWith(color: h.inkSecondary),
              ),
            ),
            _LeafKeyButton(label: s[K.leafKeyTitle]),
          ]),
        ]);
      }),
    );
  }

  /// The per-day figure carries the weight; the rest of the sentence is quieter.
  static Widget _paceSentence(Strings s, HomeState st, String monthName, HeroColors h) {
    final perDay = st.perDayMinor;
    final String lead;
    final String rest;
    if (perDay == null) {
      lead = '${s.f(K.paceOverTitle, {'amount': Money.format(-st.heroMinor, st.display, cents: false)})}.';
      rest = s[K.paceOverBody];
    } else {
      lead = s.f(K.paceTitle, {'amount': Money.format(perDay, st.display)});
      rest = s.f(K.paceBody, {'days': '${st.daysLeft}', 'month': monthName});
    }
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: lead, style: MariType.subhead.copyWith(fontWeight: FontWeight.w600, color: h.ink)),
        TextSpan(text: ' $rest', style: MariType.callout.copyWith(color: h.inkSecondary)),
      ]),
    );
  }
}

/// A bento tile: a caption with a mark in the corner, then a figure and a line.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.caption,
    required this.mark,
    required this.figure,
    required this.line,
    required this.onTap,
    this.figureColor,
    this.color,
    this.semanticLabel,
  });

  final String caption;
  final Widget mark;
  final String figure;
  final String line;
  final VoidCallback onTap;
  final Color? figureColor;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: MariCard(
        color: color,
        padding: const EdgeInsets.fromLTRB(Space.md, 14, Space.md, 15),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              Expanded(child: Text(caption.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: MariType.caption.copyWith(color: c.textSecondary))),
              mark,
            ]),
            const SizedBox(height: Space.sm),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(figure, maxLines: 1, style: MariType.numeral.copyWith(color: figureColor ?? c.textPrimary)),
              ),
              const SizedBox(height: 2),
              Text(line, style: MariType.footnote.copyWith(color: c.textSecondary)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Today's share: what is left of the month spread over the days left,
/// counted from the morning, minus what today has spent. It resets every
/// day, which is the honest reason to look again tomorrow. Opens the day.
class _TodayTile extends ConsumerWidget {
  const _TodayTile({required this.state, required this.onTap});
  final HomeState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final left = state.todayLeftMinor;
    final share = state.todayShareMinor;
    final String figure;
    final String line;
    Color? figureColor;
    if (left == null || share == null) {
      figure = Money.format(state.todaySpendMinor, state.display);
      line = s[K.v4TodaySpent];
    } else if (left >= 0) {
      figure = Money.format(left, state.display);
      line = s.f(K.v4TodayLeftOf, {'amount': Money.format(share, state.display, cents: false)});
    } else {
      figure = Money.format(-left, state.display);
      line = s[K.v4TodayPast];
      figureColor = c.warningInk;
    }
    return _Tile(
      caption: s[K.v4TodayTile],
      mark: LeafDot(tone: state.todayTone, width: 20, height: 15),
      figure: figure,
      line: line,
      figureColor: figureColor,
      onTap: onTap,
      semanticLabel: '${s[K.v4TodayTile]}: $figure $line',
    );
  }
}

/// The ZiG rate in use. Opens the converter: Zimbabweans convert many times
/// a day, so it sits one tap from Home.
class _RateTile extends ConsumerWidget {
  const _RateTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final rate = ref.watch(currentRateProvider);
    final manual = ref.watch(settingsProvider.select((x) => x.useManualRate));
    final line = s.f(K.v4RateTileBody, {'source': manual ? s[K.rateMine] : s[K.rateOfficial]});
    return _Tile(
      caption: s[K.v4RateTile],
      mark: Icon(Icons.currency_exchange_rounded, size: 20, color: c.textSecondary),
      figure: Money.formatRate(rate),
      line: line,
      color: c.warmSoft,
      onTap: () => showConvertSheet(context),
      semanticLabel: '${s[K.v4RateTile]}: ${Money.formatRate(rate)} $line. ${s[K.v4Convert]}',
    );
  }
}

/// After five, one small question that ends the day with a result. A bud
/// can become a quiet day (a light leaf); a day with a leaf can be closed.
class _CloseDayCard extends ConsumerWidget {
  const _CloseDayCard({required this.state});
  final HomeState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final bud = state.todayTone == DayTone.bud;
    final body = bud
        ? s[K.v4CloseBud]
        : s.f(K.v4CloseLeaf, {
            'tone': s[toneTitle(state.todayTone)],
            'amount': Money.format(state.todaySpendMinor, state.display),
            'count': '${state.todayCount}',
          });

    Future<void> close() async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      HapticFeedback.lightImpact();
      await ref.read(settingsProvider.notifier).edit((v) => v.copyWith(closedDay: state.now));
      messenger?.showSnackBar(SnackBar(content: Text(s[K.v4ClosedToast])));
    }

    Future<void> quiet() async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      HapticFeedback.lightImpact();
      await ref.read(settingsProvider.notifier).edit((v) => v.withQuietDay(state.now, quiet: true).copyWith(closedDay: state.now));
      messenger?.showSnackBar(SnackBar(content: Text(s[K.v4QuietToast])));
    }

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        borderRadius: Radii.cardAll,
        gradient: RadialGradient(center: const Alignment(1, -1), radius: 1.4, colors: [c.warmSoft, c.surface], stops: const [0, 0.6]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: c.warmSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.bedtime_rounded, color: c.warm),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s[K.v4CloseTitle], style: MariType.headline.copyWith(color: c.textPrimary)),
              const SizedBox(height: 2),
              Text(body, style: MariType.footnote.copyWith(color: c.textSecondary)),
            ]),
          ),
        ]),
        const SizedBox(height: Space.sm),
        Row(children: [
          Expanded(
            child: MariButton(
              label: bud ? s[K.v4CloseAdd] : s[K.add],
              icon: Icons.add_rounded,
              small: true,
              variant: ButtonVariant.secondary,
              onPressed: () => showEntrySheet(context),
            ),
          ),
          const SizedBox(width: Space.xs),
          Expanded(
            child: MariButton(
              label: bud ? s[K.v4CloseQuiet] : s[K.v4CloseAll],
              small: true,
              onPressed: bud ? quiet : close,
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Last month's finished tree, offered for the first days of a new month.
class _SeasonBanner extends ConsumerWidget {
  const _SeasonBanner({required this.season});
  final Season season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    final monthName = s.month(season.month.month);
    return Pressable(
      onTap: () => showSeasonRecap(context, season),
      child: MariCard(
        padding: const EdgeInsets.fromLTRB(10, 10, Space.sm, 10),
        child: Row(children: [
          SizedBox(
            width: 56,
            height: 56,
            child: HeroGround(
              radius: 14,
              shadow: false,
              child: MonthTreeView(year: season.month.year, month: season.month.month, tones: season.tones, animate: false),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.f(K.v4SeasonFinished, {'month': monthName}), style: MariType.headline.copyWith(color: c.textPrimary)),
              Text(s[K.v4SeasonFinishedBody], style: MariType.footnote.copyWith(color: c.textSecondary)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.textTertiary),
        ]),
      ),
    );
  }
}

/// Five leaves in a row: the key to the tree's colours, one tap away.
class _LeafKeyButton extends StatelessWidget {
  const _LeafKeyButton({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: () => showLeafKeySheet(context),
      semanticLabel: label,
      child: SizedBox(
        height: Space.tapTarget,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final tone in kLeafKeyOrder.where((t) => t != DayTone.bud)) ...[
            LeafDot(tone: tone),
            const SizedBox(width: 3),
          ],
          const SizedBox(width: 3),
          Icon(Icons.info_outline_rounded, size: 18, color: c.textSecondary),
        ]),
      ),
    );
  }
}

class _ReviewBanner extends ConsumerWidget {
  const _ReviewBanner({required this.count});
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReviewScreen())),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 14),
        decoration: BoxDecoration(color: c.accentSoft, borderRadius: Radii.cardAll),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
            child: Text('$count', style: MariType.subhead.copyWith(color: c.onAccent, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.f(K.toReview, {'count': '$count'}), style: MariType.headline.copyWith(color: c.textPrimary)),
              Text(s[K.toReviewSub], style: MariType.footnote.copyWith(color: c.textSecondary)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: c.accent),
        ]),
      ),
    );
  }
}
