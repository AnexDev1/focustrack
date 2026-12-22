import 'package:flutter/material.dart';
import 'package:focustrack/design/tokens.dart';

/// Applies the design tokens to Material's own widgets.
ThemeData buildTheme(Brightness brightness, {String? fontFamily}) {
  final c = brightness == Brightness.dark ? FtColors.dark : FtColors.light;
  final t = FtText(c);
  const control = RoundedRectangleBorder(borderRadius: Corner.control);
  final buttonText = t.body.copyWith(
    fontWeight: FontWeight.w600,
    fontFamily: fontFamily,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamily == null ? null : const ['Segoe UI'],
    scaffoldBackgroundColor: c.canvas,
    visualDensity: VisualDensity.standard,
    splashFactory: NoSplash.splashFactory,
    hoverColor: c.raised.withValues(alpha: 0.6),
    highlightColor: c.raised,
    dividerColor: c.line,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: c.accent,
          brightness: brightness,
        ).copyWith(
          primary: c.accent,
          onPrimary: c.onAccent,
          surface: c.surface,
          onSurface: c.ink,
          onSurfaceVariant: c.inkMuted,
          outline: c.line,
          outlineVariant: c.line,
          error: c.bad,
        ),
    extensions: [c],
    textTheme: TextTheme(
      bodyLarge: t.body,
      bodyMedium: t.body,
      bodySmall: t.caption,
      titleMedium: t.heading,
      titleLarge: t.title,
    ),
    iconTheme: IconThemeData(color: c.inkMuted, size: 20),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        textStyle: buttonText,
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: buttonText,
        foregroundColor: c.ink,
        side: BorderSide(color: c.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(44, 40),
        textStyle: buttonText,
        foregroundColor: c.accentText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: const StadiumBorder(),
        foregroundColor: c.inkMuted,
        minimumSize: const Size(40, 40),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      isDense: true,
      hintStyle: t.body.copyWith(color: c.inkFaint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: OutlineInputBorder(
        borderRadius: Corner.control,
        borderSide: const BorderSide(color: Colors.transparent),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: Corner.control,
        borderSide: BorderSide(color: c.accentText, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Corner.card),
      titleTextStyle: t.title.copyWith(fontSize: 18, fontFamily: fontFamily),
      contentTextStyle: t.muted.copyWith(fontFamily: fontFamily),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.line,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: Corner.control,
        side: BorderSide(color: c.line),
      ),
      textStyle: t.body.copyWith(fontFamily: fontFamily),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.ink,
      contentTextStyle: t.body.copyWith(
        color: c.canvas,
        fontFamily: fontFamily,
      ),
      shape: control,
      width: 420,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(color: c.ink, borderRadius: Corner.control),
      textStyle: t.caption.copyWith(color: c.canvas, fontFamily: fontFamily),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : c.raised,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onAccent : c.inkFaint,
      ),
    ),
  );
}
