import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'text.dart';

/// App-wide ThemeData built from the PawPilot tokens.
ThemeData buildTheme(PPColors c) {
  final base = c.isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: c.ground,
    canvasColor: c.ground,
    colorScheme: base.colorScheme.copyWith(
      primary: c.ink,
      onPrimary: c.onInk,
      secondary: c.tan,
      surface: c.surface,
      onSurface: c.ink,
      error: c.red,
    ),
    textTheme: base.textTheme.apply(fontFamily: 'Figtree', bodyColor: c.ink, displayColor: c.ink),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerColor: c.line,
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.ink, selectionColor: c.sky.withValues(alpha: .25)),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      showDragHandle: true,
      dragHandleColor: c.line,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      contentTextStyle: PPText.label.copyWith(color: c.onInk),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    extensions: [c],
  );
}
