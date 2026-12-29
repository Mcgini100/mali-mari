import 'package:flutter/material.dart';

import '../../core/money/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../domain/shop.dart';

/// The list drawn on a shelf. The plank is the budget; each packet is as wide
/// as what it costs. In the basket it is solid, still to get it is an outline,
/// and what the budget can't hold hangs off the end.
class ShelfView extends StatelessWidget {
  const ShelfView({super.key, required this.list, required this.currency, required this.rate, required this.semanticLabel, this.onTap});

  final ShopList list;
  final Currency currency;
  final double rate;
  final String semanticLabel;
  final ValueChanged<ShopItem>? onTap;

  static const double height = 104;
  static const double _plank = 9;

  static Color colorOf(Aisle a) => switch (a) {
        Aisle.fresh => ShelfColors.fresh,
        Aisle.meat => ShelfColors.meat,
        Aisle.dairy => ShelfColors.dairy,
        Aisle.bakery => ShelfColors.bakery,
        Aisle.home => ShelfColors.home,
        Aisle.care => ShelfColors.care,
        Aisle.drinks => ShelfColors.drinks,
        Aisle.pantry => ShelfColors.pantry,
        Aisle.other => ShelfColors.other,
      };

  /// The same thing always has the same height, so it can be recognised.
  static double heightOf(String name) => 40.0 + name.codeUnits.fold(7, (a, ch) => (a * 31 + ch) % 997) % 44;

  @override
  Widget build(BuildContext context) {
    final h = context.colors.hero;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.sheetRise;
    final budget = list.budget.inCurrency(currency, rate);
    final live = [
      for (final i in list.items)
        if (!i.aside && i.total(currency, rate) > 0) i,
    ];
    // The basket first, in the order things were listed.
    final ordered = [...live.where((i) => i.done), ...live.where((i) => !i.done)];
    final total = ordered.fold(0, (s, i) => s + i.total(currency, rate));

    return Semantics(
      image: true,
      label: semanticLabel,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, box) {
          final over = total > budget;
          final span = (over ? total * 1.04 : budget.toDouble()).clamp(1.0, double.infinity);
          final perUnit = box.maxWidth / span;
          final packets = <Widget>[];
          var sum = 0;
          for (final i in ordered) {
            final cost = i.total(currency, rate);
            final off = sum + cost > budget;
            packets.add(AnimatedPositioned(
              key: ValueKey(i.id),
              duration: duration,
              curve: Motion.sheetCurve,
              left: sum * perUnit,
              bottom: off ? _plank - 4 : _plank,
              width: cost * perUnit,
              height: heightOf(i.name),
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap == null ? null : () => onTap!(i),
                  child: AnimatedRotation(
                    turns: off ? 7 / 360 : 0,
                    alignment: Alignment.bottomCenter,
                    duration: duration,
                    curve: Motion.sheetCurve,
                    child: CustomPaint(painter: _PacketPainter(aisle: i.aisle, color: off ? h.over : colorOf(i.aisle), solid: i.done)),
                  ),
                ),
              ),
            ));
            sum += cost;
          }
          return Stack(clipBehavior: Clip.none, children: [
            AnimatedPositioned(
              duration: duration,
              curve: Motion.sheetCurve,
              left: 0,
              bottom: 0,
              height: _plank,
              width: over ? budget * perUnit : box.maxWidth,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.circular(3)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [ShelfColors.plankTop, ShelfColors.plankTop, ShelfColors.plankEdge, ShelfColors.plankEdge],
                    stops: [0, 0.55, 0.55, 1],
                  ),
                  boxShadow: [BoxShadow(color: Color(0x59000000), blurRadius: 10, offset: Offset(0, 7), spreadRadius: -4)],
                ),
              ),
            ),
            ...packets,
          ]);
        }),
      ),
    );
  }
}

class _PacketPainter extends CustomPainter {
  const _PacketPainter({required this.aisle, required this.color, required this.solid});

  final Aisle aisle;
  final Color color;
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 0.5) return;
    final gap = size.width > 6 ? 1.5 : size.width * 0.15;
    final bottle = aisle == Aisle.drinks || aisle == Aisle.care;
    final body = Rect.fromLTRB(gap, bottle ? 9 : 0, size.width - gap, size.height);
    final shoulder = switch (aisle) { Aisle.fresh => 14.0, Aisle.bakery => 18.0, _ => 4.0 };
    final top = Radius.circular(shoulder.clamp(0, body.width / 2).toDouble());
    final foot = Radius.circular((aisle == Aisle.fresh ? 5.0 : 2.0).clamp(0, body.width / 2).toDouble());
    final shape = RRect.fromRectAndCorners(body, topLeft: top, topRight: top, bottomLeft: foot, bottomRight: foot);

    if (bottle) {
      final w = (body.width * 0.44).clamp(1.0, 12.0);
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromCenter(center: Offset(size.width / 2, 5), width: w, height: 9), topLeft: const Radius.circular(3), topRight: const Radius.circular(3)),
        Paint()..color = color.withValues(alpha: solid ? 1 : 0.5),
      );
    }

    if (!solid) {
      canvas.drawRRect(shape, Paint()..color = color.withValues(alpha: 0.24));
      canvas.drawRRect(
        shape.deflate(0.75),
        Paint()
          ..color = color.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = body.width > 6 ? 1.5 : 1,
      );
      return;
    }
    canvas.drawRRect(shape, Paint()..color = color);
    canvas.save();
    canvas.clipRRect(shape);
    if (body.width > 12) {
      // Light from the left, shade on the right.
      canvas.drawRect(Rect.fromLTWH(body.left, body.top, 3, body.height), Paint()..color = const Color(0x40FFFFFF));
      canvas.drawRect(Rect.fromLTWH(body.right - 5, body.top, 5, body.height), Paint()..color = const Color(0x1F000000));
    }
    if (aisle == Aisle.fresh) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(size.width / 2, body.top + 11), width: (body.width * 0.2).clamp(1.0, 9.0), height: 3), const Radius.circular(2)),
        Paint()..color = const Color(0xFF4F7F45),
      );
    } else {
      canvas.drawRect(Rect.fromLTWH(body.left, body.top + body.height * 0.3, body.width, body.height * 0.32), Paint()..color = const Color(0x70FFFFFF));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PacketPainter old) => old.aisle != aisle || old.color != color || old.solid != solid;
}
