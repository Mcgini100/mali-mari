import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import 'primitives.dart';

/// The keys of [MariKeypad], in the order they are laid out.
const List<String> kKeypadKeys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'del'];

/// [digits] after pressing [key]: at most two decimals and nine digits, one
/// point, no leading zero. 'del' removes the last character.
String applyKey(String digits, String key) {
  var v = digits;
  if (key == 'del') {
    if (v.isNotEmpty) v = v.substring(0, v.length - 1);
  } else if (key == '.') {
    if (!v.contains('.')) v = '${v.isEmpty ? '0' : v}.';
  } else {
    final hasTwoDecimals = v.contains('.') && v.split('.')[1].length >= 2;
    final tooLong = v.replaceAll('.', '').length >= 9;
    if (!hasTwoDecimals && !tooLong) v = v == '0' ? key : v + key;
  }
  return v;
}

/// A money keypad: three columns of large keys, with a delete key.
class MariKeypad extends StatelessWidget {
  const MariKeypad({super.key, required this.onKey, required this.deleteLabel});

  final ValueChanged<String> onKey;
  final String deleteLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GridView.count(
      padding: EdgeInsets.zero,
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 2.4,
      children: [
        for (final k in kKeypadKeys)
          Pressable(
            onTap: () {
              HapticFeedback.selectionClick();
              onKey(k);
            },
            semanticLabel: k == 'del' ? deleteLabel : k,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(14)),
              child: k == 'del'
                  ? Icon(Icons.backspace_outlined, size: 22, color: c.textPrimary)
                  : Text(k, style: MariType.title2.copyWith(fontWeight: FontWeight.w500, color: c.textPrimary)),
            ),
          ),
      ],
    );
  }
}
