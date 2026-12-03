part of '../allcheck_ui.dart';

/// Colors sampled from the two app logos. The admin app leads with the navy of
/// the clipboard, the driver app with the blue of the truck and water drop.
abstract final class _Brand {
  static const navy = Color(0xff00367a);
  static const blue = Color(0xff0064d6);
  static const azure = Color(0xff1488f8);
  static const sky = Color(0xffb9defc);
  static const mist = Color(0xffe7f3ff);
  static const canvas = Color(0xfff3f7fc);
  static const surface = Colors.white;
  static const line = Color(0xffdde7f3);
  static const lineStrong = Color(0xffc3d3e8);
  static const ink = Color(0xff0f2142);
  static const muted = Color(0xff53637f);
  static const disabled = Color(0xffe2e9f3);
  static const onDisabled = Color(0xff8493ac);
  static const success = Color(0xff0a6e4c);
  static const successSoft = Color(0xffe1f4eb);
  static const warning = Color(0xff855000);
  static const warningSoft = Color(0xfffff0d4);
  static const danger = Color(0xffba2540);
  static const dangerSoft = Color(0xfffdeaee);
}

/// Spacing follows a 4-point grid.
abstract final class _Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
}

/// Larger surfaces get larger corners.
abstract final class _Corner {
  static const control = 14.0;
  static const panel = 18.0;
  static const hero = 24.0;
}

/// NanumSquareRound ships in 400, 700 and 800. Weight carries the hierarchy:
/// 800 for headings and figures, 700 for actions and labels, 400 for reading.
const _textTheme = TextTheme(
  displaySmall: TextStyle(
    fontSize: 30,
    height: 1.25,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    color: _Brand.navy,
  ),
  headlineMedium: TextStyle(
    fontSize: 26,
    height: 1.3,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    color: _Brand.navy,
  ),
  headlineSmall: TextStyle(
    fontSize: 23,
    height: 1.35,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
    color: _Brand.navy,
  ),
  titleLarge: TextStyle(
    fontSize: 20,
    height: 1.35,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
    color: _Brand.navy,
  ),
  titleMedium: TextStyle(
    fontSize: 17,
    height: 1.4,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.1,
    color: _Brand.navy,
  ),
  titleSmall: TextStyle(
    fontSize: 16,
    height: 1.45,
    fontWeight: FontWeight.w700,
    color: _Brand.ink,
  ),
  bodyLarge: TextStyle(
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: _Brand.ink,
  ),
  bodyMedium: TextStyle(
    fontSize: 15,
    height: 1.55,
    fontWeight: FontWeight.w400,
    color: _Brand.ink,
  ),
  bodySmall: TextStyle(
    fontSize: 13.5,
    height: 1.55,
    fontWeight: FontWeight.w400,
    color: _Brand.muted,
  ),
  labelLarge: TextStyle(
    fontSize: 15.5,
    height: 1.35,
    fontWeight: FontWeight.w700,
    color: _Brand.ink,
  ),
  labelMedium: TextStyle(
    fontSize: 13.5,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: _Brand.muted,
  ),
  labelSmall: TextStyle(
    fontSize: 12.5,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: _Brand.muted,
  ),
);

ThemeData _allcheckTheme(AppRole role) {
  final primary = role == AppRole.admin ? _Brand.navy : _Brand.blue;
  final scheme = ColorScheme.fromSeed(seedColor: _Brand.blue).copyWith(
    primary: primary,
    onPrimary: Colors.white,
    primaryContainer: _Brand.mist,
    onPrimaryContainer: _Brand.navy,
    secondary: _Brand.azure,
    secondaryContainer: _Brand.mist,
    onSecondaryContainer: _Brand.navy,
    surface: _Brand.surface,
    onSurface: _Brand.ink,
    onSurfaceVariant: _Brand.muted,
    surfaceContainerLowest: _Brand.surface,
    surfaceContainerLow: _Brand.surface,
    surfaceContainer: _Brand.surface,
    surfaceContainerHigh: _Brand.surface,
    surfaceContainerHighest: _Brand.canvas,
    outline: _Brand.lineStrong,
    outlineVariant: _Brand.line,
    error: _Brand.danger,
    errorContainer: _Brand.dangerSoft,
    surfaceTint: Colors.transparent,
  );
  // Component styles are derived from this theme so they keep the brand font.
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'NanumSquareRound',
    package: 'allcheck_ui',
    textTheme: _textTheme,
    scaffoldBackgroundColor: _Brand.canvas,
  );
  final type = base.textTheme;
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(_Corner.control),
  );
  const buttonPadding = EdgeInsets.symmetric(
    horizontal: _Space.md,
    vertical: _Space.md,
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(_Corner.control),
        borderSide: BorderSide(color: color, width: width),
      );
  Color fieldLabel(Set<WidgetState> states) =>
      states.contains(WidgetState.error)
      ? _Brand.danger
      : states.contains(WidgetState.focused)
      ? primary
      : _Brand.muted;

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: _Brand.surface,
      foregroundColor: _Brand.navy,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: _Space.xl,
      titleTextStyle: type.titleLarge,
      shape: const Border(bottom: BorderSide(color: _Brand.line)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: _Brand.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: _Brand.mist,
      elevation: 0,
      height: 70,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? primary : _Brand.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => type.labelSmall!.copyWith(
          color: states.contains(WidgetState.selected) ? primary : _Brand.muted,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: _Brand.surface,
      indicatorColor: _Brand.mist,
      selectedIconTheme: IconThemeData(color: primary),
      unselectedIconTheme: const IconThemeData(color: _Brand.muted),
      selectedLabelTextStyle: type.labelSmall!.copyWith(color: primary),
      unselectedLabelTextStyle: type.labelSmall,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      alignLabelWithHint: true,
      fillColor: _Brand.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: _Space.lg,
        vertical: 17,
      ),
      border: field(_Brand.lineStrong),
      enabledBorder: field(_Brand.lineStrong),
      disabledBorder: field(_Brand.line),
      focusedBorder: field(primary, 2),
      errorBorder: field(_Brand.danger),
      focusedErrorBorder: field(_Brand.danger, 2),
      labelStyle: type.bodyLarge!.copyWith(color: _Brand.muted),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => type.bodyLarge!.copyWith(
          fontWeight: FontWeight.w700,
          color: fieldLabel(states),
        ),
      ),
      helperStyle: type.bodySmall,
      errorStyle: type.bodySmall!.copyWith(color: _Brand.danger),
      suffixIconColor: _Brand.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: buttonPadding,
        backgroundColor: primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: _Brand.disabled,
        disabledForegroundColor: _Brand.onDisabled,
        textStyle: type.labelLarge,
        elevation: 0,
        shape: controlShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: const Size(64, 52),
            padding: buttonPadding,
            backgroundColor: _Brand.surface,
            foregroundColor: _Brand.navy,
            disabledForegroundColor: _Brand.onDisabled,
            textStyle: type.labelLarge,
            shape: controlShape,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.focused)
                    ? primary
                    : states.contains(WidgetState.disabled)
                    ? _Brand.line
                    : _Brand.lineStrong,
                width: states.contains(WidgetState.focused) ? 2 : 1,
              ),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        padding: const EdgeInsets.symmetric(
          horizontal: _Space.md,
          vertical: _Space.sm,
        ),
        foregroundColor: _Brand.blue,
        textStyle: type.labelLarge,
        shape: controlShape,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: _Brand.surface,
      selectedColor: _Brand.mist,
      disabledColor: _Brand.canvas,
      checkmarkColor: primary,
      elevation: 0,
      pressElevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: _Space.sm, vertical: 10),
      labelStyle: type.labelMedium!.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? primary : _Brand.ink,
        ),
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? primary
              : _Brand.lineStrong,
          width: states.contains(WidgetState.selected) ? 1.5 : 1,
        ),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_Corner.control - 2),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: _Space.lg),
      minVerticalPadding: _Space.md,
      horizontalTitleGap: _Space.md,
      iconColor: _Brand.muted,
      titleTextStyle: type.titleSmall,
      subtitleTextStyle: type.bodySmall,
      leadingAndTrailingTextStyle: type.labelMedium,
    ),
    cardTheme: const CardThemeData(
      color: _Brand.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: _Brand.line),
        borderRadius: BorderRadius.all(Radius.circular(_Corner.panel)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: _Brand.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_Corner.hero),
      ),
      titleTextStyle: type.titleLarge,
      contentTextStyle: type.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: _Brand.ink,
      actionTextColor: _Brand.sky,
      contentTextStyle: type.bodyMedium!.copyWith(color: Colors.white),
      shape: controlShape,
      insetPadding: const EdgeInsets.all(_Space.lg),
    ),
    dividerTheme: const DividerThemeData(
      color: _Brand.line,
      thickness: 1,
      space: 1,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
      tilePadding: EdgeInsets.symmetric(horizontal: _Space.xl),
      childrenPadding: EdgeInsets.fromLTRB(_Space.xl, 0, _Space.xl, _Space.xl),
      iconColor: _Brand.navy,
      collapsedIconColor: _Brand.muted,
      textColor: _Brand.navy,
      collapsedTextColor: _Brand.ink,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: _Brand.mist,
      linearMinHeight: 8,
      borderRadius: BorderRadius.circular(8),
    ),
  );
}
