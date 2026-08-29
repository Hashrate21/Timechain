import 'package:flutter/material.dart';

import '../../domain/entities/app_settings.dart';

class AppColors {
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color primary;
  final Color cyan;
  final Color railborder;
  final Color yellow;
  final Color compliment1;
  final Color compliment2;
  final Color compliment3;
  final Color siderail;
  final Color successColor;
  final Color dangerColor;
  final Color warningColor;
  final Color textPrimary;
  final Color textSecondary;

  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.primary,
    required this.cyan,
    required this.railborder,
    required this.yellow,
    required this.compliment1,
    required this.compliment2,
    required this.compliment3,
    required this.siderail,
    required this.successColor,
    required this.dangerColor,
    required this.warningColor,
    required this.textPrimary,
    required this.textSecondary,
  });

  // ---------- Legacy statics (existing screens keep working) ----------
  static const darkBackground = Color(0xFF12141C);
  static const darkSurface = Color(0xFF1A1D27);
  static const darkSurfaceElevated = Color(0xFF22252F);
  static const darkBorder = Color(0xFF2A2E3A);

  static const lightBackground = Color(0xFFD5D9DF);
  static const lightSurface = Color(0xFFDFE3E7);
  static const lightSurfaceElevated = Color(0xFFF8F9FA);
  static const lightBorder = Color(0xFFD0D5DD);

  static const primaryBlue = Color(0xFF3B82F6);
  static const primaryCyan = Color(0xFF06B6D4);
  static const accentPurple = Color(0xFF8B5CF6);
  static const success = Color(0xFF10B981);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);

  static const textPrimaryDark = Color(0xFFF8FAFC);
  static const textSecondaryDark = Color(0xFF94A3B8);
  static const textPrimaryLight = Color(0xFF0F172A);
  static const textSecondaryLight = Color(0xFF64748B);

  static const primaryGradient = LinearGradient(
    colors: [primaryBlue, primaryCyan],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const railborderGradient = LinearGradient(
    colors: [accentPurple, primaryBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static Color chipBorder(bool isDark) =>
      isDark ? const Color(0xFF3A3F4B) : const Color(0xFFB8BFC9);

  static Color chipBorderSelected(bool isDark) =>
      primaryBlue.withValues(alpha: isDark ? 0.7 : 0.9);

  // ---------- Scheme-aware API ----------
  static AppColors of(BuildContext context, {AppColorScheme? scheme}) {
    final brightness = Theme.of(context).brightness;
    final effectiveScheme =
        scheme ??
        Theme.of(context).extension<AppColorsExtension>()?.scheme ??
        AppColorScheme.defaultBlue;
    return forScheme(effectiveScheme, brightness);
  }

  static AppColors forScheme(AppColorScheme scheme, Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    switch (scheme) {
      case AppColorScheme.defaultBlue:
        return isDark ? _defaultDark : _defaultLight;
      case AppColorScheme.neonNights:
        return isDark ? _neonDark : _neonLight;
      case AppColorScheme.orange:
        return isDark ? _bitcoinDark : _bitcoinLight;
      case AppColorScheme.neutral:
        return isDark ? _neutralDark : _neutralLight;
      case AppColorScheme.sky:
        return isDark ? _skyDark : _skyLight;
      case AppColorScheme.modern:
        return isDark ? _modernDark : _modernLight;
      case AppColorScheme.azeroth:
        return isDark ? _azerothDark : _azerothLight;
    }
  }

  // ===== Default Blue =====
  static const _defaultDark = AppColors(
    background: Color(0xFF12141C),
    surface: Color(0xFF1A1D27),
    surfaceElevated: Color(0xFF22252F),
    border: Color(0xFF2A2E3A),
    primary: Color(0xFF3B82F6),
    cyan: Color(0xFF06B6D4),
    railborder: Color.fromARGB(255, 57, 62, 78),
    yellow: Color(0xFFEDB926),
    compliment1: Color.fromARGB(211, 40, 141, 209), // fixed
    compliment2: Color(0xFFC69B6D), // variable
    compliment3: Color.fromARGB(255, 214, 93, 93), // savings
    siderail: Color(0xFF06B6D4),
    successColor: Color(0xFF10B981),
    dangerColor: Color(0xFFEF4444),
    warningColor: Color(0xFFF59E0B),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
  );

  static const _defaultLight = AppColors(
    background: Color.fromARGB(255, 200, 206, 216),
    surface: Color.fromARGB(255, 218, 222, 226),
    surfaceElevated: Color.fromARGB(255, 232, 233, 235),
    border: Color(0xFFD0D5DD),
    primary: Color(0xFF3B82F6),
    cyan: Color(0xFF06B6D4),
    railborder: Color.fromARGB(255, 141, 141, 141),
    yellow: Color.fromARGB(255, 164, 33, 216),
    compliment1: Color.fromARGB(255, 64, 102, 207),
    compliment2: Color.fromARGB(255, 224, 86, 171),
    compliment3: Color.fromARGB(255, 21, 187, 132),
    siderail: Color(0xFF3B82F6),
    successColor: Color(0xFF10B981),
    dangerColor: Color(0xFFEF4444),
    warningColor: Color.fromARGB(255, 221, 144, 10),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
  );

  // ===== Tokyo Neon Nights =====
  static const _neonDark = AppColors(
    background: Color(0xFF0B0B12),
    surface: Color(0xFF151521),
    surfaceElevated: Color(0xFF1E1E2E),
    border: Color.fromARGB(255, 30, 201, 207),
    primary: Color.fromARGB(255, 182, 24, 182),
    cyan: Color.fromARGB(255, 34, 218, 224),
    railborder: Color.fromARGB(255, 30, 80, 155),
    yellow: Color(0xFFEDB926),
    compliment1: Color.fromARGB(255, 183, 18, 248),
    compliment2: Color.fromARGB(255, 85, 255, 108),
    compliment3: Color.fromARGB(255, 34, 218, 224),
    siderail: Color.fromARGB(255, 34, 218, 224),
    successColor: Color(0xFF39FF14),
    dangerColor: Color(0xFFFF2E63),
    warningColor: Color(0xFFf1cb0a),
    textPrimary: Color(0xFFF8F8FF),
    textSecondary: Color(0xFFA0A0C0),
  );

  static const _neonLight = AppColors(
    background: Color.fromARGB(255, 236, 241, 255),
    surface: Color.fromARGB(255, 231, 238, 255),
    surfaceElevated: Color(0xFFffffff),
    border: Color.fromARGB(255, 101, 219, 228),
    primary: Color(0xFF00B8D9),
    cyan: Color(0xFFE91E8C),
    railborder: Color(0xFF9C27B0),
    yellow: Color.fromARGB(255, 126, 14, 231),
    compliment1: Color.fromRGBO(185, 9, 162, 1),
    compliment2: Color.fromARGB(255, 12, 159, 245),
    compliment3: Color.fromARGB(255, 83, 207, 58),
    siderail: Color(0xFFE91E8C),
    successColor: Color(0xFF00C853),
    dangerColor: Color(0xFFD50000),
    warningColor: Color(0xFFFFAB00),
    textPrimary: Color(0xFF0A0A1A),
    textSecondary: Color(0xFF4A4A6A),
  );

  // ===== Placeholder 1 — Bitcoin orange =====
  static const _bitcoinDark = AppColors(
    background: Color(0xFF0f0f0f),
    surface: Color(0xFF0a0a0a),
    surfaceElevated: Color(0xFF000000),
    border: Color.fromARGB(255, 211, 120, 0),
    primary: Color.fromARGB(255, 199, 116, 16), // classic BTC orange
    cyan: Color(0xFF06B6D4), // lighter orange highlight
    railborder: Color(0xFFE87B0E), // deeper orange accent
    yellow: Color.fromARGB(255, 38, 91, 237),
    compliment1: Color.fromARGB(255, 44, 127, 250),
    compliment2: Color.fromARGB(255, 218, 221, 35),
    compliment3: Color.fromARGB(255, 214, 93, 93),
    siderail: Color(0xFFFACC15),
    successColor: Color(0xFF22C55E),
    dangerColor: Color(0xFFEF4444),
    warningColor: Color.fromARGB(255, 202, 33, 151),
    textPrimary: Color.fromARGB(255, 230, 224, 216),
    textSecondary: Color(0xFFA8A29E),
  );

  static const _bitcoinLight = AppColors(
    background: Color(0xFFfdf8f3),
    surface: Color(0xFFfffdfa),
    surfaceElevated: Color(0xFFFFFFFF),
    border: Color(0xFF777575),
    primary: Color(0xFFE8840C), // slightly deeper for contrast on light
    cyan: Color(0xFF06B6D4),
    railborder: Color(0xFFC2410C),
    yellow: Color.fromARGB(255, 0, 0, 0),
    compliment1: Color.fromARGB(255, 43, 43, 43),
    compliment2: Color(0xFF910AEB),
    compliment3: Color.fromARGB(255, 214, 93, 93),
    siderail: Color.fromARGB(255, 223, 131, 19),
    successColor: Color(0xFF16A34A),
    dangerColor: Color(0xFFDC2626),
    warningColor: Color(0xFFD97706),
    textPrimary: Color(0xFF1C1917),
    textSecondary: Color(0xFF78716C),
  );
  // ===== Placeholder 2 — Pure neutral (grey / charcoal) =====
  static const _neutralDark = AppColors(
    background: Color(0xFF0C0C0C),
    surface: Color(0xFF161616),
    surfaceElevated: Color(0xFF1F1F1F),
    border: Color(0xFF2E2E2E),
    primary: Color.fromARGB(255, 138, 134, 134), // light grey as accent on dark
    cyan: Color(0xFFA3A3A3), // mid grey secondary
    railborder: Color(0xFF737373), // muted tertiary
    yellow: Color.fromARGB(255, 224, 224, 224),
    compliment1: Color.fromARGB(213, 223, 223, 223),
    compliment2: Color.fromARGB(255, 153, 153, 153),
    compliment3: Color.fromARGB(255, 255, 255, 255),
    siderail: Color(0xFFA3A3A3),
    successColor: Color(0xFF22C55E), // keep readable utilities
    dangerColor: Color(0xFFEF4444),
    warningColor: Color(0xFFF59E0B),
    textPrimary: Color(0xFFececec),
    textSecondary: Color(0xFFc2bfbf),
  );

  static const _neutralLight = AppColors(
    background: Color.fromARGB(
      255,
      207,
      201,
      201,
    ), // grey offset (not blue-grey)
    surface: Color(0xFFF2F2F2),
    surfaceElevated: Color(0xFFf7f7f7),
    border: Color(0xFFa1a1a1),
    primary: Color(0xFF171717), // near-black accent on light
    cyan: Color(0xFF525252),
    railborder: Color.fromARGB(255, 185, 185, 185),
    yellow: Color.fromARGB(255, 0, 0, 0),
    compliment1: Color.fromARGB(255, 25, 25, 25),
    compliment2: Color.fromARGB(255, 133, 133, 133),
    compliment3: Color.fromARGB(255, 59, 59, 59),
    siderail: Color(0xFF525252),
    successColor: Color(0xFF16A34A),
    dangerColor: Color(0xFFDC2626),
    warningColor: Color(0xFFD97706),
    textPrimary: Color(0xFF0A0A0A),
    textSecondary: Color.fromARGB(255, 85, 84, 84),
  );
  // ===== Sky — midnight / daytime =====
  static const _skyDark = AppColors(
    // Midnight sky
    background: Color(0xFF0B1220), // deep night navy
    surface: Color(0xFF121A2B), // panel
    surfaceElevated: Color(0xFF1A2438), // raised cards
    border: Color(0xFF2A3A55), // cool steel edge
    primary: Color(0xFF5B9FE8), // soft starlight blue
    cyan: Color(0xFF38BDF8), // clear sky accent
    railborder: Color.fromARGB(255, 114, 43, 110), // twilight indigo
    yellow: Color(0xFFF5D76E), // moonlight / star warm
    // F/V bars (fixed / variable)
    compliment1: Color.fromARGB(255, 79, 147, 231), // fixed — sky blue
    compliment2: Color.fromARGB(255, 135, 96, 250), // variable — soft violet
    compliment3: Color.fromARGB(255, 205, 67, 218),
    siderail: Color.fromARGB(255, 219, 97, 154),
    successColor: Color(0xFF34D399),
    dangerColor: Color(0xFFF87171),
    warningColor: Color(0xFFFBBF24),
    textPrimary: Color(0xFFE8EEF8),
    textSecondary: Color(0xFF94A3B8),
  );

  static const _skyLight = AppColors(
    // Daytime sky
    background: Color.fromARGB(255, 212, 225, 240), // pale sky wash
    surface: Color(0xFFE4EEF8), // soft cloud panel
    surfaceElevated: Color(0xFFF7FBFF), // near-white card
    border: Color(0xFFB8C9DC), // muted horizon line
    primary: Color(0xFF2563EB), // clear daytime blue
    cyan: Color.fromARGB(255, 233, 69, 211), // bright sky
    railborder: Color.fromARGB(255, 199, 199, 199), // soft sky-indigo
    yellow: Color(0xFFD97706), // sun / warm accent
    // F/V bars
    compliment1: Color(0xFF3B82F6), // fixed — primary blue
    compliment2: Color.fromARGB(255, 117, 76, 212), // variable — violet
    compliment3: Color.fromARGB(255, 194, 47, 194),
    siderail: Color.fromARGB(255, 13, 105, 241),
    successColor: Color(0xFF059669),
    dangerColor: Color(0xFFDC2626),
    warningColor: Color(0xFFD97706),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
  );
  // ===== VS Code Modern  =====
  static const _modernDark = AppColors(
    background: Color(0xFF181818), // Screen background
    surface: Color(0xFF1F1F1F), // panel
    surfaceElevated: Color(0xFF313131), // raised cards
    border: Color.fromARGB(255, 0, 0, 0), // borders
    primary: Color(0xFF569CD6), // buttons / icons
    cyan: Color(0xFFDCDCAA), // lighter mint accent
    railborder: Color.fromARGB(255, 51, 51, 51), // soft leaf
    yellow: Color(0xFFFBBF24), // warm gold contrast (statements)
    // F / V
    compliment1: Color(0xFF569CD6), // fixed bar
    compliment2: Color.fromARGB(204, 190, 190, 190), // variable bar
    compliment3: Color.fromARGB(255, 187, 119, 181),
    siderail: Color(0xFFc586c0), // Header text
    successColor: Color(0xFF4ADE80),
    dangerColor: Color(0xFFF87171),
    warningColor: Color(0xFFFBBF24),
    textPrimary: Color.fromARGB(255, 223, 235, 224),
    textSecondary: Color(0xFF9CA3AF),
  );

  static const _modernLight = AppColors(
    background: Color.fromARGB(255, 241, 241, 241), // white
    surface: Color.fromARGB(255, 235, 234, 234), // off white
    surfaceElevated: Color.fromARGB(255, 218, 221, 219), // near-white card
    border: Color.fromARGB(255, 90, 90, 90), // grey
    primary: Color.fromARGB(
      255,
      162,
      39,
      219,
    ), // stronger green on light (QBO-ish)
    cyan: Color(0xFF3FC7EB), // emerald secondary
    railborder: Color.fromARGB(255, 139, 139, 139), // fresh accent
    yellow: Color(0xFFD97706), // amber (invoices / alerts)
    // F / V
    compliment1: Color.fromARGB(255, 53, 53, 53), // fixed
    compliment2: Color.fromARGB(255, 165, 49, 84), // variable — teal
    compliment3: Color(0xFF569CD6),
    siderail: Color.fromARGB(255, 29, 29, 29),
    successColor: Color(0xFF16A34A),
    dangerColor: Color(0xFFDC2626),
    warningColor: Color(0xFFD97706),
    textPrimary: Color.fromARGB(255, 24, 24, 24),
    textSecondary: Color.fromARGB(255, 49, 55, 63),
  );
  // ===== Warcraft — class colors, neutral chrome =====
  // Chrome: black / white / grey. Accents spread across classes (no single-class hero).
  static const _azerothDark = AppColors(
    background: Color(0xFF0A0A0C), // black
    surface: Color(0xFF141416), // dark grey panel
    surfaceElevated: Color(0xFF1C1C20), // raised
    border: Color(0xFF2E2E34), // steel grey
    primary: Color(0xFFC69B6D), // Shaman — classic UI blue
    cyan: Color(0xFF3FC7EB), // Mage
    railborder: Color.fromARGB(255, 48, 48, 48), // Warlock
    yellow: Color(0xFFFFF468), // Rogue
    // F / V — two other classes
    compliment1: Color(0xFFAAD372), // Hunter (fixed)
    compliment2: Color(0xFF0070DD), // Paladin (variable)
    compliment3: Color.fromARGB(255, 214, 93, 93),
    siderail: Color(0xFF3FC7EB),
    successColor: Color(0xFF00FF98), // Monk
    dangerColor: Color(0xFFC41E3A), // Death Knight
    warningColor: Color(0xFFFF7C0A), // Druid
    textPrimary: Color.fromARGB(255, 226, 225, 225), // Priest
    textSecondary: Color(0xFF9CA3AF), // grey
  );

  static const _azerothLight = AppColors(
    // Same classes, slightly deeper where needed for contrast on light
    background: Color(0xFFE8E8EC), // light grey wash
    surface: Color(0xFFF2F2F5),
    surfaceElevated: Color(0xFFFFFFFF), // white cards
    border: Color(0xFFC4C4CC),
    primary: Color(0xFFC41E3A), // Shaman
    cyan: Color(0xFFA330C9), // Mage (deepened)
    railborder: Color(0xFF6B6CD4), // Warlock (deepened)
    yellow: Color(0xFFC4A800), // Rogue (deepened for light bg)
    compliment1: Color(0xFF8788EE), // Hunter (deepened)
    compliment2: Color(0xFF3FC7EB), // Paladin (deepened)
    compliment3: Color.fromARGB(255, 214, 93, 93),
    siderail: Color(0xFFA330C9),
    successColor: Color(0xFF33937F), // Monk-ish (readable)
    dangerColor: Color(0xFFC41E3A), // Death Knight
    warningColor: Color(0xFFE56B00), // Druid (deepened)
    textPrimary: Color(0xFF121214), // near-black
    textSecondary: Color(0xFF5C5C66),
  );
}

class AppColorsExtension extends ThemeExtension<AppColorsExtension> {
  final AppColorScheme scheme;

  const AppColorsExtension({required this.scheme});

  @override
  AppColorsExtension copyWith({AppColorScheme? scheme}) {
    return AppColorsExtension(scheme: scheme ?? this.scheme);
  }

  @override
  AppColorsExtension lerp(ThemeExtension<AppColorsExtension>? other, double t) {
    if (other is! AppColorsExtension) return this;
    return t < 0.5 ? this : other;
  }
}
