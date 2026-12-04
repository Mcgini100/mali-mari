import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/lifecycle.dart';
import '../../app/providers.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/sheet.dart';
import '../budgets/budgets_screen.dart';
import '../entry/entry_sheet.dart';
import '../history/history_screen.dart';
import '../home/home_screen.dart';
import '../insights/insights_screen.dart';
import '../review/review_screen.dart';

/// Four tabs and a central add button. Navigation only: the background work
/// (capture, rate refresh, day rollover) lives in [AppLifecycle].
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int _tab = 0;

  void _openReview(String entryId) {
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReviewScreen(focusEntryId: entryId)));
  }

  void _select(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = ref.watch(stringsProvider);

    final pages = [
      HomeScreen(onOpenTab: _select),
      const HistoryScreen(),
      const BudgetsScreen(),
      const InsightsScreen(),
    ];

    return AppLifecycle(
      onReviewRequest: _openReview,
      // Black shows round the page while a sheet scales it back. A plain box,
      // not a Scaffold: the one Scaffold below owns the tab bar, so floating
      // snackbars sit above the bar instead of over it.
      child: ColoredBox(
        color: Colors.black,
        child: DepthScaler(
          child: Scaffold(
            backgroundColor: c.background,
            // The bar floats over the page; each page pads its end by
            // MediaQuery.paddingOf(context).bottom, which includes the bar.
            extendBody: true,
            // Only the visible tab animates: the tree stops swaying when you're elsewhere.
            body: SafeArea(
              bottom: false,
              child: IndexedStack(index: _tab, children: [
                for (var i = 0; i < pages.length; i++) TickerMode(enabled: i == _tab, child: pages[i]),
              ]),
            ),
            bottomNavigationBar: MariTabBar(
              index: _tab,
              onSelect: _select,
              onAdd: () {
                HapticFeedback.mediumImpact();
                showEntrySheet(context);
              },
              addLabel: s[K.newTransaction],
              tabs: [
                MariTab(Icons.park_outlined, Icons.park_rounded, s[K.home]),
                MariTab(Icons.receipt_long_outlined, Icons.receipt_long_rounded, s[K.history]),
                MariTab(Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded, s[K.budgets]),
                MariTab(Icons.insights_outlined, Icons.insights_rounded, s[K.insights]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MariTab {
  const MariTab(this.icon, this.activeIcon, this.label);
  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// The bottom bar: a floating glass pill with two tabs, the add button, two
/// tabs. The current tab sits on a soft lozenge. Every tab is at least
/// [Space.tapTarget] tall, and the resting colour is the secondary ink, which
/// stays readable on the glass in both themes.
class MariTabBar extends StatelessWidget {
  const MariTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
    required this.onAdd,
    required this.addLabel,
  }) : assert(tabs.length == 4);

  final List<MariTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final String addLabel;

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget tab(int i) {
      final t = tabs[i];
      final active = index == i;
      final color = active ? c.accent : c.textSecondary;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          label: t.label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: Motion.currencySwap,
              curve: Motion.currencySwapCurve,
              constraints: const BoxConstraints(minHeight: 52),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: active ? c.accentSoft : c.accentSoft.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(active ? t.activeIcon : t.icon, size: 24, color: color),
                const SizedBox(height: 2),
                // A long label (Shona, Ndebele, large text) shrinks to fit; it is never cut off.
                ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      t.label,
                      maxLines: 1,
                      softWrap: false,
                      style: MariType.tab.copyWith(color: color, fontWeight: active ? FontWeight.w600 : FontWeight.w500),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    final add = Expanded(
      // heightFactor: 1 keeps the bar as tall as its content; a plain Center
      // grows to all the height offered and pushes the bar over the page.
      child: Center(
        heightFactor: 1,
        child: Semantics(
          button: true,
          label: addLabel,
          child: GestureDetector(
            onTap: onAdd,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: c.accent,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: c.accent.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 5))],
              ),
              child: Icon(Icons.add_rounded, size: 28, color: c.onAccent),
            ),
          ),
        ),
      ),
    );

    final glass = (dark ? c.surfaceRaised : c.surface).withValues(alpha: dark ? 0.86 : 0.82);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: Space.xs),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.xs),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.pill),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.45 : 0.16), blurRadius: 28, offset: const Offset(0, 10), spreadRadius: -8),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.pill),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                constraints: const BoxConstraints(minHeight: height),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: glass,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(color: (dark ? Colors.white : Colors.black).withValues(alpha: 0.07), width: 0.5),
                ),
                child: Row(children: [tab(0), tab(1), add, tab(2), tab(3)]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
