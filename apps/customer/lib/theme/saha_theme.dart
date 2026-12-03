import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'palette.dart';

@immutable
class SahaDesignTokens extends ThemeExtension<SahaDesignTokens> {
  const SahaDesignTokens({
    required this.galleryWhite,
    required this.studioMist,
    required this.paperFrost,
    required this.hairlineSilver,
    required this.ink,
    required this.link,
    required this.slate,
    required this.steel,
    required this.launchOrange,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.navInactiveIcon,
    required this.cardRadius,
    required this.imageRadius,
    required this.buttonRadius,
    required this.inputRadius,
    required this.cardPadding,
    required this.elementGap,
    required this.touchTarget,
  });

  final Color galleryWhite;
  final Color studioMist;
  final Color paperFrost;
  final Color hairlineSilver;
  final Color ink;
  final Color link;
  final Color slate;
  final Color steel;
  final Color launchOrange;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;
  final Color navInactiveIcon;
  final double cardRadius;
  final double imageRadius;
  final double buttonRadius;
  final double inputRadius;
  final double cardPadding;
  final double elementGap;
  final double touchTarget;

  @override
  SahaDesignTokens copyWith({
    Color? galleryWhite,
    Color? studioMist,
    Color? paperFrost,
    Color? hairlineSilver,
    Color? ink,
    Color? link,
    Color? slate,
    Color? steel,
    Color? launchOrange,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
    Color? navInactiveIcon,
    double? cardRadius,
    double? imageRadius,
    double? buttonRadius,
    double? inputRadius,
    double? cardPadding,
    double? elementGap,
    double? touchTarget,
  }) => SahaDesignTokens(
    galleryWhite: galleryWhite ?? this.galleryWhite,
    studioMist: studioMist ?? this.studioMist,
    paperFrost: paperFrost ?? this.paperFrost,
    hairlineSilver: hairlineSilver ?? this.hairlineSilver,
    ink: ink ?? this.ink,
    link: link ?? this.link,
    slate: slate ?? this.slate,
    steel: steel ?? this.steel,
    launchOrange: launchOrange ?? this.launchOrange,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    info: info ?? this.info,
    navInactiveIcon: navInactiveIcon ?? this.navInactiveIcon,
    cardRadius: cardRadius ?? this.cardRadius,
    imageRadius: imageRadius ?? this.imageRadius,
    buttonRadius: buttonRadius ?? this.buttonRadius,
    inputRadius: inputRadius ?? this.inputRadius,
    cardPadding: cardPadding ?? this.cardPadding,
    elementGap: elementGap ?? this.elementGap,
    touchTarget: touchTarget ?? this.touchTarget,
  );

  @override
  SahaDesignTokens lerp(ThemeExtension<SahaDesignTokens>? other, double t) {
    if (other is! SahaDesignTokens) return this;
    return SahaDesignTokens(
      galleryWhite: Color.lerp(galleryWhite, other.galleryWhite, t)!,
      studioMist: Color.lerp(studioMist, other.studioMist, t)!,
      paperFrost: Color.lerp(paperFrost, other.paperFrost, t)!,
      hairlineSilver: Color.lerp(hairlineSilver, other.hairlineSilver, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      link: Color.lerp(link, other.link, t)!,
      slate: Color.lerp(slate, other.slate, t)!,
      steel: Color.lerp(steel, other.steel, t)!,
      launchOrange: Color.lerp(launchOrange, other.launchOrange, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
      navInactiveIcon: Color.lerp(navInactiveIcon, other.navInactiveIcon, t)!,
      cardRadius: lerpDouble(cardRadius, other.cardRadius, t)!,
      imageRadius: lerpDouble(imageRadius, other.imageRadius, t)!,
      buttonRadius: lerpDouble(buttonRadius, other.buttonRadius, t)!,
      inputRadius: lerpDouble(inputRadius, other.inputRadius, t)!,
      cardPadding: lerpDouble(cardPadding, other.cardPadding, t)!,
      elementGap: lerpDouble(elementGap, other.elementGap, t)!,
      touchTarget: lerpDouble(touchTarget, other.touchTarget, t)!,
    );
  }
}

abstract final class SahaTheme {
  static ThemeData get light => _build(Brightness.light, SahaColors.light);
  static ThemeData get dark => _build(Brightness.dark, SahaColors.dark);

  static ThemeData _build(Brightness brightness, Map<String, Color> colors) {
    Color color(String key) => colors[key]!;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: color('primary'),
          brightness: brightness,
        ).copyWith(
          primary: color('primary'),
          onPrimary: color('on-primary'),
          primaryContainer: color('primary-soft'),
          onPrimaryContainer: color('ink'),
          secondary: color('primary'),
          onSecondary: color('on-primary'),
          secondaryContainer: color('selection'),
          onSecondaryContainer: color('on-selection'),
          surface: color('surface'),
          surfaceDim: color('background'),
          surfaceBright: color('surface'),
          surfaceContainerLowest: color('surface-secondary'),
          surfaceContainerLow: color('surface-secondary'),
          surfaceContainer: color('surface'),
          surfaceContainerHigh: color('surface-muted'),
          surfaceContainerHighest: color('surface-muted'),
          onSurface: color('ink'),
          onSurfaceVariant: color('muted'),
          outline: color('control-border'),
          outlineVariant: color('border'),
          error: color('error'),
          onError: brightness == Brightness.dark
              ? color('background')
              : color('surface'),
          surfaceTint: Colors.transparent,
        );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(SahaMetrics.radiusInput),
      borderSide: BorderSide(color: color('control-border')),
    );
    const fallbackFonts = ['Noto Sans Arabic', 'sans-serif'];
    final text = TextTheme(
      displayLarge: _type(
        SahaMetrics.textHeroDisplay,
        FontWeight.w600,
        1.05,
        0,
        color('ink'),
        fallbackFonts,
      ),
      displayMedium: _type(
        SahaMetrics.textFeatureHeading,
        FontWeight.w600,
        1,
        0,
        color('ink'),
        fallbackFonts,
      ),
      headlineLarge: _type(
        SahaMetrics.textFeatureHeading,
        FontWeight.w600,
        1,
        0,
        color('ink'),
        fallbackFonts,
      ),
      headlineMedium: _type(
        28,
        FontWeight.w600,
        1.14,
        0,
        color('ink'),
        fallbackFonts,
      ),
      headlineSmall: _type(
        24,
        FontWeight.w600,
        1.17,
        0,
        color('ink'),
        fallbackFonts,
      ),
      titleLarge: _type(
        SahaMetrics.textProductKicker,
        FontWeight.w600,
        1.38,
        0,
        color('ink'),
        fallbackFonts,
      ),
      titleMedium: _type(
        SahaMetrics.textProductNavTitle,
        FontWeight.w600,
        1.21,
        0,
        color('ink'),
        fallbackFonts,
      ),
      bodyLarge: _type(
        SahaMetrics.textBody,
        FontWeight.w400,
        1.47,
        0,
        color('ink'),
        fallbackFonts,
      ),
      bodyMedium: _type(
        SahaMetrics.textBodySmall,
        FontWeight.w400,
        1.29,
        0,
        color('ink'),
        fallbackFonts,
      ),
      bodySmall: _type(
        SahaMetrics.textBodySmall,
        FontWeight.w400,
        1.29,
        0,
        color('muted'),
        fallbackFonts,
      ),
      labelLarge: _type(
        SahaMetrics.textCompactControl,
        FontWeight.w500,
        1.33,
        0,
        color('ink'),
        fallbackFonts,
      ),
      labelMedium: _type(
        SahaMetrics.textGlobalNav,
        FontWeight.w400,
        1,
        0,
        color('muted'),
        fallbackFonts,
      ),
    );
    final tokens = SahaDesignTokens(
      galleryWhite: color('surface'),
      studioMist: color('surface-muted'),
      paperFrost: color('surface-secondary'),
      hairlineSilver: color('border'),
      ink: color('ink'),
      link: color('link'),
      slate: color('muted'),
      steel: color('control-border'),
      launchOrange: color('warning'),
      success: color('success'),
      warning: color('warning'),
      error: color('error'),
      info: color('info'),
      navInactiveIcon: color('muted'),
      cardRadius: SahaMetrics.radiusCard,
      imageRadius: SahaMetrics.radiusCard,
      buttonRadius: SahaMetrics.radiusPill,
      inputRadius: SahaMetrics.radiusInput,
      cardPadding: SahaMetrics.cardPadding,
      elementGap: SahaMetrics.elementGap,
      touchTarget: SahaMetrics.touchTarget,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      fontFamilyFallback: fallbackFonts,
      colorScheme: scheme,
      extensions: [tokens],
      scaffoldBackgroundColor: color('background'),
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: color('background'),
        foregroundColor: color('ink'),
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: color('surface'),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          side: BorderSide(color: color('border')),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        elevation: 0,
        backgroundColor: color('surface'),
        indicatorColor: color('primary-soft'),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? color('link')
                : color('muted'),
            fontSize: SahaMetrics.textNavItem,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? color('link')
                : color('muted'),
          ),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(color('surface')),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: color('border'))),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SahaMetrics.radiusInput),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsetsDirectional.symmetric(horizontal: SahaMetrics.spacing5),
        ),
        constraints: const BoxConstraints(minHeight: 56),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: color('surface'),
        selectedColor: color('surface-muted'),
        side: BorderSide(color: color('border')),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SahaMetrics.radiusPill),
        ),
        labelStyle: TextStyle(color: color('ink'), fontWeight: FontWeight.w500),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: color('surface'),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: color('focus'), width: 2),
        ),
        errorBorder: border.copyWith(
          borderSide: BorderSide(color: color('error')),
        ),
        contentPadding: EdgeInsetsDirectional.fromSTEB(
          SahaMetrics.spacing5,
          SahaMetrics.spacing4,
          SahaMetrics.spacing5,
          SahaMetrics.spacing4,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(
            Size.fromHeight(SahaMetrics.touchTarget),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return color('control-gray');
            }
            return states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.pressed)
                ? color('primary-hover')
                : color('primary');
          }),
          foregroundColor: WidgetStatePropertyAll(color('on-primary')),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(
              horizontal: SahaMetrics.spacing5,
              vertical: SahaMetrics.spacing3,
            ),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: SahaMetrics.textBodySmall,
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          foregroundColor: WidgetStatePropertyAll(color('ink')),
          side: WidgetStatePropertyAll(
            BorderSide(color: color('control-border')),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
          foregroundColor: WidgetStatePropertyAll(color('link')),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w500),
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: color('surface'),
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(SahaMetrics.radiusCard),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: color('surface'),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SahaMetrics.radiusCard),
        ),
      ),
      dividerColor: color('border'),
      focusColor: color('primary-soft'),
      splashFactory: NoSplash.splashFactory,
    );
  }

  static TextStyle _type(
    double size,
    FontWeight weight,
    double height,
    double tracking,
    Color color,
    List<String> fallback,
  ) => TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: fallback,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: tracking,
    color: color,
  );
}
