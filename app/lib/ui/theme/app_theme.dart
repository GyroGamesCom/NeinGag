import 'package:flutter/material.dart';

/// Brand colours and the light/dark [ThemeData] used across the app.
///
/// The look is calm and neutral: soft grey canvas, plain white (or near-black)
/// cards with a hairline edge instead of tinted Material 3 surfaces, and the
/// brand red reserved for things that matter (selection, upvotes, primary
/// buttons).
class AppColors {
  AppColors._();

  static const brand = Color(0xFFE5312B);

  /// Upvote accent — warm, close to the brand red.
  static const upvote = Color(0xFFF2482F);

  /// Downvote accent — cool indigo so it reads as the opposite of upvote.
  static const downvoteLight = Color(0xFF5A63E8);
  static const downvoteDark = Color(0xFF8A92FF);

  static Color downvote(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? downvoteDark
      : downvoteLight;

  // Light palette.
  static const lightCanvas = Color(0xFFF2F2F6);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightInk = Color(0xFF15151A);
  static const lightMuted = Color(0xFF7C7C87);
  static const lightHairline = Color(0xFFE4E4EA);
  static const lightFill = Color(0xFFEDEDF2);

  // Dark palette.
  static const darkCanvas = Color(0xFF0B0B0E);
  static const darkCard = Color(0xFF17171B);
  static const darkInk = Color(0xFFF2F2F5);
  static const darkMuted = Color(0xFF8E8E99);
  static const darkHairline = Color(0xFF26262C);
  static const darkFill = Color(0xFF222228);
}

class AppTheme {
  AppTheme._();

  static const cardRadius = 20.0;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final canvas = dark ? AppColors.darkCanvas : AppColors.lightCanvas;
    final card = dark ? AppColors.darkCard : AppColors.lightCard;
    final ink = dark ? AppColors.darkInk : AppColors.lightInk;
    final muted = dark ? AppColors.darkMuted : AppColors.lightMuted;
    final hairline = dark ? AppColors.darkHairline : AppColors.lightHairline;
    final fill = dark ? AppColors.darkFill : AppColors.lightFill;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.brand,
          brightness: brightness,
        ).copyWith(
          primary: AppColors.brand,
          onPrimary: Colors.white,
          surface: card,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: card,
          surfaceContainerLow: card,
          surfaceContainer: fill,
          surfaceContainerHigh: fill,
          surfaceContainerHighest: fill,
          outline: muted,
          outlineVariant: hairline,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      splashFactory: InkSparkle.splashFactory,
    );

    final text = base.textTheme.apply(bodyColor: ink, displayColor: ink);

    return base.copyWith(
      textTheme: text.copyWith(
        titleLarge: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: hairline, width: dark ? 1 : 0.8),
        ),
      ),
      dividerTheme: DividerThemeData(color: hairline, thickness: 1, space: 1),
      drawerTheme: DrawerThemeData(
        backgroundColor: canvas,
        surfaceTintColor: Colors.transparent,
        width: 308,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: hairline),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? AppColors.lightCard : AppColors.lightInk,
        contentTextStyle: TextStyle(
          color: dark ? AppColors.lightInk : Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: hairline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : (dark ? AppColors.darkMuted : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.brand
              : (dark ? AppColors.darkFill : const Color(0xFFDADAE0)),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: fill,
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
      listTileTheme: ListTileThemeData(iconColor: muted),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.brand,
      ),
    );
  }
}
