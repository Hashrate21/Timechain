import '../../domain/entities/app_settings.dart';

const freeColorSchemes = <AppColorScheme>{
  AppColorScheme.defaultBlue,
  AppColorScheme.warcraft,
  AppColorScheme.neonNights,
  AppColorScheme.neutral,
};

/// code (uppercase) → scheme
const themeUnlockCodes = <String, AppColorScheme>{
  'SKY': AppColorScheme.sky,
  'LEDGER': AppColorScheme.modern,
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
  AppColorScheme.warcraft,
  AppColorScheme.neonNights,
  AppColorScheme.neutral,
  // unlockables can sit here too; visibleSchemes still filters
  AppColorScheme.sky,
  AppColorScheme.modern,
  AppColorScheme.orange,
];

List<AppColorScheme> visibleSchemes(Set<AppColorScheme> unlocked) {
  return schemeCycleOrder.where((s) => isSchemeUnlocked(s, unlocked)).toList();
}
