import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_dimensions.dart';
import 'app_page_transitions.dart';
import 'app_semantic_colors.dart';
import 'app_text_styles.dart';
import 'package:flutter/services.dart';

/// Builds the app's light and dark ThemeData. This is the only place that
/// styles buttons, inputs, app bars, tabs, sheets, dialogs and snack bars.
/// Screens inherit all of it, so they work in both modes unchanged.
///
/// The app bar and tab bar use the same navy header as the Home screen in
/// both modes. Set colours here, never on a single screen, so every header
/// in the app stays the same.
abstract final class AppTheme {
  static final ThemeData light = _build(_lightScheme, AppSemanticColors.light);
  static final ThemeData dark = _build(_darkScheme, AppSemanticColors.dark);

  static final ColorScheme _lightScheme = ColorScheme.light(
    primary: AppColors.blue,
    onPrimary: AppColors.white,
    primaryContainer: AppColors.blueTint,
    onPrimaryContainer: AppColors.blue,
    secondary: AppColors.yellow,
    onSecondary: AppColors.ink,
    secondaryContainer: AppColors.yellowSoft,
    onSecondaryContainer: AppColors.ink,
    error: AppColors.danger,
    onError: AppColors.white,
    errorContainer: AppColors.dangerContainer,
    onErrorContainer: AppColors.danger,
    surface: AppColors.white,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkMuted,
    surfaceContainerLow: AppColors.background,
    surfaceContainer: AppColors.white,
    surfaceContainerHigh: AppColors.white,
    surfaceContainerHighest: AppColors.chip,
    outline: AppColors.outline,
    outlineVariant: AppColors.divider,
    // Snack bars read these two.
    inverseSurface: AppColors.snack,
    onInverseSurface: AppColors.white,
    inversePrimary: AppColors.yellow,
  );

  static final ColorScheme _darkScheme = ColorScheme.dark(
    primary: AppColors.darkPrimary,
    // The light blue needs dark text. White on it is only about 3:1.
    // Buttons and the header all read from this pair.
    onPrimary: AppColors.darkBackground,
    primaryContainer: AppColors.darkPrimaryContainer,
    onPrimaryContainer: AppColors.darkPrimary,
    secondary: AppColors.yellow,
    onSecondary: AppColors.ink,
    secondaryContainer: AppColors.darkYellowContainer,
    onSecondaryContainer: AppColors.darkInk,
    error: AppColors.darkDanger,
    onError: AppColors.darkBackground,
    errorContainer: AppColors.darkDangerContainer,
    onErrorContainer: AppColors.darkDanger,
    surface: AppColors.darkSurface,
    onSurface: AppColors.darkInk,
    onSurfaceVariant: AppColors.darkInkMuted,
    surfaceContainerLow: AppColors.darkBackground,
    surfaceContainer: AppColors.darkSurface,
    surfaceContainerHigh: AppColors.darkSurfaceHigh,
    surfaceContainerHighest: AppColors.darkChip,
    outline: AppColors.darkOutline,
    outlineVariant: AppColors.darkDivider,
    inverseSurface: AppColors.darkSnack,
    onInverseSurface: AppColors.darkInk,
    inversePrimary: AppColors.yellow,
  );

  static ThemeData _build(ColorScheme scheme, AppSemanticColors semantic) {
    // The base text theme must match the brightness. Material's default
    // is the light one, with black text.
    final baseText = ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
    ).textTheme;
    final textTheme = AppTextStyles.build(baseText, scheme);

    final buttonShape =
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg));
    const buttonMinSize = Size.fromHeight(AppSizes.buttonHeight);

    // Header colours, shared by every app bar and tab bar. The same navy
    // block as the Home screen, in both modes.
    final onHeader = semantic.onMedia;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      iconTheme: IconThemeData(color: scheme.onSurface),
      // The page background. In light mode it equals surfaceContainerLow.
      scaffoldBackgroundColor: scheme.surfaceContainerLow,
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: semantic.heroStart,
        foregroundColor: onHeader,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle:
        textTheme.titleLarge?.copyWith(color: onHeader),
        iconTheme: IconThemeData(color: onHeader),
        actionsIconTheme: IconThemeData(color: onHeader),
        // Light status bar icons, because the header is always dark.
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      // Tabs that sit in an app bar. The selected tab is white, the others
      // are faded white, and the indicator is the brand yellow.
      tabBarTheme: TabBarThemeData(
        labelColor: onHeader,
        unselectedLabelColor: onHeader.withValues(alpha: 0.7),
        labelStyle: textTheme.titleSmall,
        unselectedLabelStyle: textTheme.titleSmall,
        indicatorColor: scheme.secondary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
      ),
      // Primary action: yellow with dark text, in both modes.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.secondary,
          foregroundColor: scheme.onSecondary,
          // Disabled buttons go neutral grey. Faded yellow with faded text
          // looks muddy in dark mode.
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          elevation: 0,
          minimumSize: buttonMinSize,
          shape: buttonShape,
        ),
      ),
      // Brand action: blue with on-primary text.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          minimumSize: buttonMinSize,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          minimumSize: buttonMinSize,
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: scheme.primary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 14),
        hintStyle:
        textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        border: _inputBorder(scheme.outline),
        enabledBorder: _inputBorder(scheme.outline),
        disabledBorder: _inputBorder(scheme.outlineVariant),
        focusedBorder: _inputBorder(scheme.primary, width: 1.5),
        errorBorder: _inputBorder(scheme.error),
        focusedErrorBorder: _inputBorder(scheme.error, width: 1.5),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        modalBackgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
      ),
      // A dark, floating pill with a thin outline. It looks the same on the
      // blue header, on white pages and in dark mode. The action button
      // (for example "Undo") is yellow.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(
            color: scheme.onInverseSurface.withValues(alpha: 0.12),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.secondary,
        foregroundColor: scheme.onSecondary,
        elevation: 2,
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: scheme.surface,
        elevation: 8,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeOnlyPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeOnlyPageTransitionsBuilder(),
        },
      ),
      extensions: [semantic],
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}

/// Short access to the theme: context.colors, context.texts, context.semantic.
extension AppThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get texts => Theme.of(this).textTheme;
  AppSemanticColors get semantic =>
      Theme.of(this).extension<AppSemanticColors>()!;
}