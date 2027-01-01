import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/budget_default_preferences.dart';
import '../../data/database/budget_paths.dart';
import '../../domain/entities/app_settings.dart';
import 'app_providers.dart';

final appModeProvider = Provider<AppMode>((ref) {
  final settingsAsync = ref.watch(settingsProvider);

  return settingsAsync.when(
    data: (settings) => settings.appMode,
    loading: () => AppMode.combined,
    error: (_, _) => AppMode.combined,
  );
});

final budgetDefaultPreferencesProvider = Provider<BudgetDefaultPreferences>(
  (ref) => BudgetDefaultPreferences(),
);

final budgetDefaultPathProvider = Provider<Future<String> Function()>((ref) {
  final db = ref.watch(databaseHelperProvider);
  return () async => db.currentPath ?? await BudgetPaths.resolveInitialPath();
});

/// Saves a mode change for both Settings and the sidebar mode switch.
Future<void> changeAppMode(
  WidgetRef ref,
  AppSettings current,
  AppMode newMode,
) async {
  final repo = ref.read(settingsRepositoryProvider);
  final preferences = ref.read(budgetDefaultPreferencesProvider);
  final budgetPath = ref.read(budgetDefaultPathProvider);

  // Use persisted settings so a repeated switch cannot overwrite
  // the remembered choice with the forced-off value used by Actuals Only.
  final saved = await repo.getSettings();
  var useProjection = saved.useProjectionAsDefaultTarget;

  if (newMode == AppMode.actuals) {
    if (saved.appMode != AppMode.actuals) {
      await preferences.write(await budgetPath(), useProjection);
    }
    useProjection = false;
  } else if (saved.appMode == AppMode.actuals) {
    // Budgets with no remembered value default to using the projection.
    useProjection = await preferences.read(await budgetPath()) ?? true;
  }

  await repo.updateSettings(
    current.copyWith(
      appMode: newMode,
      useProjectionAsDefaultTarget: useProjection,
    ),
  );
  ref.invalidate(settingsProvider);
}
