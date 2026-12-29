import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Design tokens v4: Kariba teal and msasa amber on mist, plus the hero
/// ground (deep Kariba teal, the app icon's colour) that the month card and
/// season recaps stand on. Every text colour meets WCAG AA (4.5:1) on the
/// grounds it sits on (checked by test/contrast_test.dart).
/// Mirrors design/tokens.json one to one — change both together.
class MariPalette {
  const MariPalette({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSunken,
    required this.separator,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.warm,
    required this.warmSoft,
    required this.income,
    required this.incomeSoft,
    required this.spend,
    required this.spendSoft,
    required this.warning,
    required this.warningInk,
    required this.warningSoft,
    required this.sky,
    required this.bark,
    required this.bud,
    required this.haze,
    required this.tints,
    required this.hero,
  });

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color surfaceSunken;
  final Color separator;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;

  /// Kariba teal: the brand and every action.
  final Color accent;
  final Color accentSoft;
  final Color onAccent;

  /// Msasa amber: the warm second voice, for moments worth a smile.
  final Color warm;
  final Color warmSoft;

  final Color income;
  final Color incomeSoft;
  final Color spend;
  final Color spendSoft;
  /// Near a limit. [warning] fills bars; [warningInk] is the same amber dark
  /// enough to read as text.
  final Color warning;
  final Color warningInk;
  final Color warningSoft;

  /// The month tree's ground and wood.
  final Color sky;
  final Color bark;
  final Color bud;
  final Color haze;

  /// Category tints, ink and background per [CategoryTint].
  final Map<CategoryTint, TintPair> tints;

  /// The deep teal ground of the month card and season recaps.
  final HeroColors hero;

  TintPair tint(CategoryTint t) => tints[t]!;

  /// This palette with the tree drawn for the hero ground: lighter wood, a
  /// bud and haze that read on deep teal. Everything else is unchanged.
  MariPalette onHeroGround() => MariPalette(
        background: background,
        surface: surface,
        surfaceRaised: surfaceRaised,
        surfaceSunken: surfaceSunken,
        separator: separator,
        textPrimary: hero.ink,
        textSecondary: hero.inkSecondary,
        textTertiary: hero.inkSecondary,
        accent: accent,
        accentSoft: accentSoft,
        onAccent: onAccent,
        warm: warm,
        warmSoft: warmSoft,
        income: income,
        incomeSoft: incomeSoft,
        spend: spend,
        spendSoft: spendSoft,
        warning: warning,
        warningInk: warningInk,
        warningSoft: warningSoft,
        sky: hero.bottom,
        bark: hero.bark,
        bud: hero.bud,
        haze: hero.haze,
        tints: tints,
        hero: hero,
      );

  static const light = MariPalette(
    background: Color(0xFFF3F5F2),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFE8ECE8),
    separator: Color(0xFFDCE2DD),
    textPrimary: Color(0xFF14211F),
    textSecondary: Color(0xFF4C5C58),
    textTertiary: Color(0xFF63726D),
    accent: Color(0xFF11756B),
    accentSoft: Color(0xFFDDEFEA),
    onAccent: Color(0xFFFFFFFF),
    warm: Color(0xFFD9822B),
    warmSoft: Color(0xFFFBEBD7),
    income: Color(0xFF0B7460),
    incomeSoft: Color(0xFFDCF0E9),
    spend: Color(0xFFA94032),
    spendSoft: Color(0xFFF7E4DF),
    warning: Color(0xFFB7791F),
    warningInk: Color(0xFF96600F),
    warningSoft: Color(0xFFFAEFD9),
    sky: Color(0xFFE3EEEA),
    bark: Color(0xFF6E4E3A),
    bud: Color(0xFFB9C4B4),
    haze: Color(0xFF8FB59A),
    tints: {
      CategoryTint.teal: TintPair(Color(0xFF11756B), Color(0xFFDDEFEA)),
      CategoryTint.amber: TintPair(Color(0xFFB66A1C), Color(0xFFFBEBD7)),
      CategoryTint.sage: TintPair(Color(0xFF4E7A4A), Color(0xFFE2EEDD)),
      CategoryTint.clay: TintPair(Color(0xFFA4523B), Color(0xFFF6E3DC)),
      CategoryTint.sky: TintPair(Color(0xFF2F6F96), Color(0xFFDEEBF3)),
      CategoryTint.plum: TintPair(Color(0xFF7A4E78), Color(0xFFEFE3EE)),
      CategoryTint.sand: TintPair(Color(0xFF8A6D2F), Color(0xFFF3EBD6)),
      CategoryTint.moss: TintPair(Color(0xFF5D6B2A), Color(0xFFECEFD9)),
    },
    hero: HeroColors.light,
  );

  static const dark = MariPalette(
    background: Color(0xFF0C1514),
    surface: Color(0xFF142120),
    surfaceRaised: Color(0xFF1B2B29),
    surfaceSunken: Color(0xFF0A1110),
    separator: Color(0xFF243433),
    textPrimary: Color(0xFFE9F1EE),
    textSecondary: Color(0xFFA6B8B3),
    textTertiary: Color(0xFF84968F),
    accent: Color(0xFF4FC3B0),
    accentSoft: Color(0xFF143A35),
    onAccent: Color(0xFF06201C),
    warm: Color(0xFFF0A54C),
    warmSoft: Color(0xFF3A2812),
    income: Color(0xFF57C9A0),
    incomeSoft: Color(0xFF12302A),
    spend: Color(0xFFF08A6E),
    spendSoft: Color(0xFF3A1D16),
    warning: Color(0xFFE9B44C),
    warningInk: Color(0xFFE9B44C),
    warningSoft: Color(0xFF33260F),
    sky: Color(0xFF112523),
    bark: Color(0xFF9A7760),
    bud: Color(0xFF3E504B),
    haze: Color(0xFF3F8F7E),
    tints: {
      CategoryTint.teal: TintPair(Color(0xFF4FC3B0), Color(0xFF143A35)),
      CategoryTint.amber: TintPair(Color(0xFFF0A54C), Color(0xFF3A2812)),
      CategoryTint.sage: TintPair(Color(0xFF8CC183), Color(0xFF1D3020)),
      CategoryTint.clay: TintPair(Color(0xFFEE9A80), Color(0xFF3A1F17)),
      CategoryTint.sky: TintPair(Color(0xFF7DB9DE), Color(0xFF14293A)),
      CategoryTint.plum: TintPair(Color(0xFFCF9ACB), Color(0xFF2E1C2D)),
      CategoryTint.sand: TintPair(Color(0xFFDDBD72), Color(0xFF332811)),
      CategoryTint.moss: TintPair(Color(0xFFB4C46A), Color(0xFF262C12)),
    },
    hero: HeroColors.dark,
  );

  static MariPalette lerp(MariPalette a, MariPalette b, double t) {
    Color l(Color x, Color y) => Color.lerp(x, y, t)!;
    return MariPalette(
      background: l(a.background, b.background),
      surface: l(a.surface, b.surface),
      surfaceRaised: l(a.surfaceRaised, b.surfaceRaised),
      surfaceSunken: l(a.surfaceSunken, b.surfaceSunken),
      separator: l(a.separator, b.separator),
      textPrimary: l(a.textPrimary, b.textPrimary),
      textSecondary: l(a.textSecondary, b.textSecondary),
      textTertiary: l(a.textTertiary, b.textTertiary),
      accent: l(a.accent, b.accent),
      accentSoft: l(a.accentSoft, b.accentSoft),
      onAccent: l(a.onAccent, b.onAccent),
      warm: l(a.warm, b.warm),
      warmSoft: l(a.warmSoft, b.warmSoft),
      income: l(a.income, b.income),
      incomeSoft: l(a.incomeSoft, b.incomeSoft),
      spend: l(a.spend, b.spend),
      spendSoft: l(a.spendSoft, b.spendSoft),
      warning: l(a.warning, b.warning),
      warningInk: l(a.warningInk, b.warningInk),
      warningSoft: l(a.warningSoft, b.warningSoft),
      sky: l(a.sky, b.sky),
      bark: l(a.bark, b.bark),
      bud: l(a.bud, b.bud),
      haze: l(a.haze, b.haze),
      tints: {
        for (final k in CategoryTint.values)
          k: TintPair(l(a.tints[k]!.ink, b.tints[k]!.ink), l(a.tints[k]!.wash, b.tints[k]!.wash)),
      },
      hero: HeroColors.lerp(a.hero, b.hero, t),
    );
  }
}

/// The hero ground: a vertical gradient of deep Kariba teal with a faint
/// msasa-amber glow in the top corner, and the inks and fills that sit on it.
class HeroColors {
  const HeroColors({
    required this.top,
    required this.bottom,
    required this.glow,
    required this.ink,
    required this.inkSecondary,
    required this.fill,
    required this.ahead,
    required this.over,
    required this.track,
    required this.bark,
    required this.bud,
    required this.haze,
  });

  final Color top;
  final Color bottom;
  final Color glow;

  /// Text on the hero ground.
  final Color ink;
  final Color inkSecondary;

  /// Pace track fills on the hero ground: on track, ahead of the month, over.
  final Color fill;
  final Color ahead;
  final Color over;
  final Color track;

  /// The tree on the hero ground.
  final Color bark;
  final Color bud;
  final Color haze;

  LinearGradient get gradient => LinearGradient(
        begin: const Alignment(-0.2, -1),
        end: const Alignment(0.2, 1),
        colors: [top, bottom],
      );

  static const light = HeroColors(
    top: Color(0xFF0C5F56),
    bottom: Color(0xFF083F3A),
    glow: Color(0x33F0A54C),
    ink: Color(0xFFF1F7F4),
    inkSecondary: Color(0xFFC9E2DB),
    fill: Color(0xFF8FE3CF),
    ahead: Color(0xFFF0B85A),
    over: Color(0xFFF49A84),
    track: Color(0x29FFFFFF),
    bark: Color(0xFFC9A07A),
    bud: Color(0xFF4F8A80),
    haze: Color(0xFF3FA08C),
  );

  static const dark = HeroColors(
    top: Color(0xFF134640),
    bottom: Color(0xFF0A2724),
    glow: Color(0x38F0A54C),
    ink: Color(0xFFEAF3F0),
    inkSecondary: Color(0xFFA9C9C1),
    fill: Color(0xFF8FE3CF),
    ahead: Color(0xFFF0B85A),
    over: Color(0xFFF49A84),
    track: Color(0x29FFFFFF),
    bark: Color(0xFFC9A07A),
    bud: Color(0xFF4F8A80),
    haze: Color(0xFF3FA08C),
  );

  static HeroColors lerp(HeroColors a, HeroColors b, double t) {
    Color l(Color x, Color y) => Color.lerp(x, y, t)!;
    return HeroColors(
      top: l(a.top, b.top),
      bottom: l(a.bottom, b.bottom),
      glow: l(a.glow, b.glow),
      ink: l(a.ink, b.ink),
      inkSecondary: l(a.inkSecondary, b.inkSecondary),
      fill: l(a.fill, b.fill),
      ahead: l(a.ahead, b.ahead),
      over: l(a.over, b.over),
      track: l(a.track, b.track),
      bark: l(a.bark, b.bark),
      bud: l(a.bud, b.bud),
      haze: l(a.haze, b.haze),
    );
  }
}

enum CategoryTint { teal, amber, sage, clay, sky, plum, sand, moss }

class TintPair {
  const TintPair(this.ink, this.wash);
  final Color ink;
  final Color wash;
}

/// Msasa leaf tones: how a day went. Illustration colours, the same in both themes.
class LeafColors {
  static const light = Color(0xFF5E9B57);
  static const steady = Color(0xFFA3A03C);
  static const full = Color(0xFFE0A13A);
  static const heavy = Color(0xFFC8652E);
  static const gold = Color(0xFFE9BE45);
}

/// The Shop shelf: a packet's colour says which aisle it came from. Illustration
/// colours on the hero ground, the same in both themes.
class ShelfColors {
  static const fresh = Color(0xFFA9D69A);
  static const meat = Color(0xFFF2A48E);
  static const dairy = Color(0xFFF2E3B4);
  static const bakery = Color(0xFFE9B568);
  static const home = Color(0xFF9CC9E8);
  static const care = Color(0xFFDDB4DA);
  static const drinks = Color(0xFF8FE3CF);
  static const pantry = Color(0xFFF0C36A);
  static const other = Color(0xFFC9D6D0);
  static const plankTop = Color(0xFFD9A873);
  static const plankEdge = Color(0xFFA97847);
}

/// 8pt grid. 4 and 12 are the only half-steps; screen gutters are 20.
class Space {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double xxxl = 64;
  static const double gutter = 20;

  /// Smallest size anything tappable may have (Android 48dp, iOS 44pt).
  static const double tapTarget = 48;

  /// Gap between bento tiles.
  static const double bento = 10;

  /// Room the floating tab bar takes at the bottom of a scrolling page.
  static const double tabBarClearance = 96;
}

class Radii {
  static const double control = 12;
  static const double card = 22;
  static const double sheet = 28;

  /// The month card on Home: rounder than a card, so the screen has a clear
  /// first object.
  static const double hero = 32;
  static const double pill = 999;

  static const BorderRadius controlAll = BorderRadius.all(Radius.circular(control));
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius heroAll = BorderRadius.all(Radius.circular(hero));
}

class Motion {
  static const Duration balanceRoll = Duration(milliseconds: 520);
  static const Curve balanceRollCurve = Curves.easeOutCubic;
  static const Duration sheetRise = Duration(milliseconds: 380);
  static const Curve sheetCurve = Cubic(0.2, 0.9, 0.25, 1);
  static const Duration currencySwap = Duration(milliseconds: 260);
  static const Curve currencySwapCurve = Curves.easeOutQuart;
  static const Duration press = Duration(milliseconds: 120);
  static const double pressScale = 0.97;

  /// Wind turns the crown gently around the trunk.
  static const double treeSwayPeriodS = 11.4;
  static const double treeSwayYaw = 0.07;

  /// Each leaf flutters on its own phase.
  static const double leafFlutterPeriodS = 3.7;
  static const double leafFlutter = 0.015;

  /// A new day's leaf overshoots a little, then settles.
  static const Duration leafGrow = Duration(milliseconds: 600);
}
