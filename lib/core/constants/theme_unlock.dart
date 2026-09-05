import '../../domain/entities/app_settings.dart';

const freeColorSchemes = <AppColorScheme>{
  AppColorScheme.defaultBlue,
  AppColorScheme.azeroth,
  AppColorScheme.modern,
  AppColorScheme.neonNights,
  AppColorScheme.sky,
  AppColorScheme.neutral,
};

/// code (uppercase) → scheme
const themeUnlockCodes = <String, AppColorScheme>{
  'BITCOIN': AppColorScheme.orange,
};

String normalizeUnlockCode(String input) {
  return input.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
}

AppColorScheme? schemeForCode(String input) {
  final key = normalizeUnlockCode(input);
  return themeUnlockCodes[key];
}

bool isSchemeUnlocked(AppColorScheme scheme, Set<AppColorScheme> unlocked) {
  return freeColorSchemes.contains(scheme) || unlocked.contains(scheme);
}

/// Display / cycle order (only these can appear, and in this sequence).
const schemeCycleOrder = <AppColorScheme>[
  AppColorScheme.defaultBlue,
  AppColorScheme.azeroth,
  AppColorScheme.modern,
  AppColorScheme.neonNights,
  AppColorScheme.sky,
  AppColorScheme.neutral,
  // unlockables can sit here too; visibleSchemes still filters
  AppColorScheme.orange,
];

List<AppColorScheme> visibleSchemes(Set<AppColorScheme> unlocked) {
  return schemeCycleOrder.where((s) => isSchemeUnlocked(s, unlocked)).toList();
}
