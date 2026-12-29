import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';

/// "Milk removed · Undo". It leaves by itself: Flutter now keeps a snackbar
/// with an action on screen until it is dismissed, which would sit over the
/// page for good. [lift] raises it above anything docked to the page's end.
SnackBar undoSnackBar({required String text, required String undoLabel, required VoidCallback onUndo, double lift = 0}) => SnackBar(
      content: Text(text),
      persist: false,
      duration: const Duration(seconds: 6),
      margin: lift == 0 ? null : EdgeInsets.fromLTRB(Space.md, 0, Space.md, lift),
      action: SnackBarAction(label: undoLabel, onPressed: onUndo),
    );
