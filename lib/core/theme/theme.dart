import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'text.dart';

/// App-wide ThemeData built from the Petlee tokens.
ThemeData buildTheme(PPColors c) {
  final base = c.isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: c.ground,
    canvasColor: c.ground,
    colorScheme: base.colorScheme.copyWith(
      primary: c.ink,
      onPrimary: c.onInk,
      secondary: PPColors.yolk,
      surface: c.surface,
      onSurface: c.ink,
      error: c.red,
    ),
    textTheme: base.textTheme.apply(fontFamily: 'Figtree', bodyColor: c.ink, displayColor: c.ink),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerColor: c.line,
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.ink, selectionColor: PPColors.yolk.withValues(alpha: .45)),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      showDragHandle: true,
      dragHandleColor: c.line2,
      dragHandleSize: const Size(40, 5),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.btn,
      contentTextStyle: PPText.text(14, weight: 600, color: c.btnFg),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    extensions: [c],
  );
}
