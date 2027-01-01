import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/description_utils.dart';
import '../../data/database/budget_paths.dart';
import '../../data/database/database_helper.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import '../providers/settings_provider.dart';
import '../widgets/paste_transactions_dialog.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/theme_unlock.dart'; // path to your free/codes/helpers file

// import '../../data/database/theme_unlocks.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _descriptionSearchController = TextEditingController();
  final FocusNode _descriptionSearchFocusNode = FocusNode();
  String _descriptionSearch = '';

  @override
  void dispose() {
    _descriptionSearchController.dispose();
    _descriptionSearchFocusNode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await DatabaseHelper.instance.database;
      if (!mounted) return;
      ref.read(activeBudgetPathProvider.notifier).state =
          DatabaseHelper.instance.currentPath;
    });
  }

  Future<void> _afterBudgetChange() async {
    ref.read(activeBudgetPathProvider.notifier).state =
        DatabaseHelper.instance.currentPath;
    invalidateAllBudgetData(ref);
    if (mounted) setState(() {});
  }

  Future<void> _changeLibraryFolder() async {
    final path = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Choose budget library folder',
    );
    if (path == null) return;
    try {
      await DatabaseHelper.instance.setLibraryRoot(path);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Library folder:\n$path')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _resetLibraryFolder() async {
    await DatabaseHelper.instance.setLibraryRoot(null);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Library reset to app default folder')),
    );
  }

  Future<void> _openBudgetFile() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Open budget',
      type: FileType.custom,
      allowedExtensions: ['db'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null) return;
    try {
      await DatabaseHelper.instance.openBudgetAt(path);
      await _afterBudgetChange();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Opened ${BudgetPaths.displayName(path)}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _saveBudgetAs() async {
    final current = DatabaseHelper.instance.currentPath;
    if (current == null) return;
    final suggested = BudgetPaths.safeFileName(
      BudgetPaths.displayName(current),
    );
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save budget as',
      fileName: suggested,
      type: FileType.custom,
      allowedExtensions: ['db'],
    );
    if (path == null) return;
    var out = path;
    if (!out.toLowerCase().endsWith('.db')) out = '$out.db';
    try {
      await DatabaseHelper.instance.saveAsAndSwitch(out);
      await _afterBudgetChange();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved and switched to ${BudgetPaths.displayName(out)}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
  /*  THIS IS FOR UNLOCK CODE CODING
  Future<void> _showUnlockThemeDialog(AppSettings settings) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _UnlockThemeDialog(),
    );

    if (!mounted) return;
    if (code == null || code.trim().isEmpty) return;

    final scheme = schemeForCode(code);
    if (scheme == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Invalid code')));
      return;
    }

    final unlocked =
        ref.read(unlockedSchemesProvider).valueOrNull ?? <AppColorScheme>{};
    if (unlocked.contains(scheme) || freeColorSchemes.contains(scheme)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_schemeLabel(scheme)} is already available')),
      );
      return;
    }

    await ThemeUnlocks.addUnlockedScheme(scheme);
    ref.invalidate(unlockedSchemesProvider);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Unlocked ${_schemeLabel(scheme)}. Use Color scheme to select it.',
        ),
      ),
    );
    // Do NOT call _save(colorScheme: scheme) here until this is stable
    // Apply scheme on next frames — after dialog is fully gone
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    await _save(settings.copyWith(colorScheme: scheme));
  }
  */

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsProvider);
    final descriptions = ref.watch(actualDescriptionsProvider);
    final colors = AppColors.of(context);
    final activePath = ref.watch(activeBudgetPathProvider);
    final budgetName = BudgetPaths.displayName(
      activePath ?? DatabaseHelper.instance.currentPath ?? 'Default',
    );

    ref.listen<int>(searchFocusRequestProvider, (_, _) {
      _descriptionSearchFocusNode.requestFocus();
      _descriptionSearchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _descriptionSearchController.text.length,
      );
      final ctx = _descriptionSearchFocusNode.context;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 200),
          alignment: 0.2,
        );
      }
    });

    return settingsAsync.when(
      data: (settings) {
        final showBudgetDefaults = settings.appMode != AppMode.actuals;
        final unlocked =
            ref.watch(unlockedSchemesProvider).valueOrNull ??
            <AppColorScheme>{};
        final displayScheme = isSchemeUnlocked(settings.colorScheme, unlocked)
            ? settings.colorScheme
            : AppColorScheme.defaultBlue;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle(title: 'Budget file'),
              const SizedBox(height: 12),
              FutureBuilder<String>(
                future: BudgetPaths.budgetsDir().then((d) => d.path),
                builder: (context, snap) {
                  final libraryPath = snap.data ?? '…';
                  final currentPath =
                      activePath ?? DatabaseHelper.instance.currentPath ?? '';
                  return _SettingsCard(
                    child: Column(
                      children: [
                        // 1 — Current + Switch (library + recents)
                        _SettingRow(
                          icon: Icons.folder_rounded,
                          title: budgetName,
                          subtitle: currentPath.isEmpty
                              ? 'Current budget'
                              : currentPath,
                          trailing: _ValueButton(
                            value: 'Switch',
                            onTap: _switchBudgetDialog,
                          ),
                        ),
                        const Divider(height: 1),
                        // 2 — Library folder
                        _SettingRow(
                          icon: Icons.drive_folder_upload_rounded,
                          title: 'Budget library folder',
                          subtitle: libraryPath,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ValueButton(
                                value: 'Change',
                                onTap: _changeLibraryFolder,
                              ),
                              const SizedBox(width: 8),
                              _ValueButton(
                                value: 'Default',
                                onTap: _resetLibraryFolder,
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        // 3 — Open / Save as menu
                        _SettingRow(
                          icon: Icons.folder_open_rounded,
                          title: 'Budget files',
                          subtitle: 'Create in library, or open / save a .db anywhere',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _ValueButton(
                                value: 'Create',
                                onTap: _createBudgetDialog,
                              ),
                              const SizedBox(width: 8),
                              _ValueButton(
                                value: 'Open',
                                onTap: _openBudgetFile,
                              ),
                              const SizedBox(width: 8),
                              _ValueButton(
                                value: 'Save as',
                                onTap: _saveBudgetAs,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 28),

              const _SectionTitle(title: 'Appearance'),
              const SizedBox(height: 12),
              _SettingsCard(
                child: Column(
                  children: [
                    _SettingRow(
                      icon: Icons.dark_mode_rounded,
                      title: 'Dark Mode',
                      subtitle: 'Use dark theme across the app',
                      trailing: Switch(
                        value: settings.themeMode == ThemeModeSetting.dark,
                        activeThumbColor: colors.primary,
                        onChanged: (value) => _updateTheme(settings, value),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.palette_rounded,
                      title: 'Color scheme',
                      subtitle: _schemeLabel(displayScheme),
                      trailing: _ValueButton(
                        value: _schemeShort(displayScheme),
                        onTap: () => _cycleColorScheme(settings),
                      ),
                    ),
                    /*          THESE ARE IF YOU WANT CODE UNLOCK ROW
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.lock_open_rounded,
                      title: 'Unlock theme',
                      subtitle: 'Enter a code for a hidden color scheme',
                      trailing: _ValueButton(
                        value: 'Code',
                        onTap: () => _showUnlockThemeDialog(settings),
                      ),
                    ),
                    */
                  ],
                ),
              ),
              const SizedBox(height: 28),

              const _SectionTitle(title: 'App Mode'),
              const SizedBox(height: 12),
              _SettingsCard(
                child: Column(
                  children: [
                    _ModeOption(
                      title: 'Combined',
                      subtitle: 'Projection + Actuals together',
                      selected: settings.appMode == AppMode.combined,
                      onTap: () => _changeMode(settings, AppMode.combined),
                    ),
                    const Divider(height: 1),
                    _ModeOption(
                      title: 'Projection Only',
                      subtitle: 'Forward-looking budget planning',
                      selected: settings.appMode == AppMode.projection,
                      onTap: () => _changeMode(settings, AppMode.projection),
                    ),
                    const Divider(height: 1),
                    _ModeOption(
                      title: 'Actuals Only',
                      subtitle: 'Track real spending & accounts',
                      selected: settings.appMode == AppMode.actuals,
                      onTap: () => _changeMode(settings, AppMode.actuals),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // ===== Budget defaults (hybrid targets) =====
              if (showBudgetDefaults) ...[
                const _SectionTitle(title: 'Budget defaults'),
                const SizedBox(height: 12),
                _SettingsCard(
                  child: _SettingRow(
                    icon: Icons.timeline_rounded,
                    title: 'Use projection as default budget',
                    subtitle: settings.useProjectionAsDefaultTarget
                        ? 'Setting a budget in the category screen will override the projection budget'
                        : 'Only amounts Set on Categories count as budget',
                    trailing: Switch(
                      value: settings.useProjectionAsDefaultTarget,
                      activeThumbColor: colors.primary,
                      onChanged: (value) => _save(
                        settings.copyWith(useProjectionAsDefaultTarget: value),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
              ],

              const _SectionTitle(title: 'Money display'),
              const SizedBox(height: 12),
              _SettingsCard(
                child: Column(
                  children: [
                    _SettingRow(
                      icon: Icons.attach_money_rounded,
                      title: 'Currency Symbol',
                      subtitle: 'Used when symbol display is on',
                      trailing: _ValueButton(
                        value: settings.currencySymbol,
                        onTap: () {},
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.payments_outlined,
                      title: 'Show currency symbol',
                      subtitle:
                          'Prefix amounts with ${settings.currencySymbol}',
                      trailing: Switch(
                        value: settings.showCurrencySymbol,
                        activeThumbColor: colors.primary,
                        onChanged: (value) =>
                            _save(settings.copyWith(showCurrencySymbol: value)),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.exposure_rounded,
                      title: 'Negative format',
                      subtitle: settings.negativeFormat == NegativeFormat.minus
                          ? 'Example: -1,234.00'
                          : 'Example: (1,234.00)',
                      trailing: _ValueButton(
                        value: settings.negativeFormat == NegativeFormat.minus
                            ? 'Minus'
                            : 'Parentheses',
                        onTap: () => _save(
                          settings.copyWith(
                            negativeFormat:
                                settings.negativeFormat == NegativeFormat.minus
                                ? NegativeFormat.parentheses
                                : NegativeFormat.minus,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              const _SectionTitle(title: 'Projection'),
              const SizedBox(height: 12),
              _SettingsCard(
                child: Column(
                  children: [
                    _SettingRow(
                      icon: Icons.shield_rounded,
                      title: 'Safety buffer',
                      subtitle: 'Held back from safe-to-spend on the projection timeline',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Tooltip(
                            message:
                                'Safe to spend = projected ending balance minus this buffer. '
                                'Does not change Accounts. '
                                'Starting balance is edited on the Projection screen.',
                            child: Icon(
                              Icons.info_outline,
                              size: 18,
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _ValueButton(
                            value:
                                '\$${settings.safetyBuffer.toStringAsFixed(2)}',
                            onTap: () => _editNumber(
                              title: 'Safety buffer',
                              current: settings.safetyBuffer,
                              onSaved: (value) =>
                                  _save(settings.copyWith(safetyBuffer: value)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.date_range_rounded,
                      title: 'Default range start (From)',
                      subtitle: _lookbackLabel(settings.lookbackMode),
                      trailing: _ValueButton(
                        value: _lookbackShort(settings.lookbackMode),
                        onTap: () => _cycleLookback(settings),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.event_rounded,
                      title: 'Default range end (To)',
                      subtitle: _horizonLabel(settings.horizonMode),
                      trailing: _ValueButton(
                        value: _horizonShort(settings.horizonMode),
                        onTap: () => _cycleHorizon(settings),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.history_rounded,
                      title: 'Remember last range',
                      subtitle:
                          'Restore From/To chips when you reopen Projection',
                      trailing: Switch(
                        value: settings.rememberProjectionRange,
                        activeThumbColor: colors.primary,
                        onChanged: (value) => _save(
                          settings.copyWith(rememberProjectionRange: value),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.label_outline_rounded,
                      title: 'Show Fixed / Variable',
                      subtitle: 'F/V badges on lists and mix bars on the Projection dashboard',
                      trailing: Switch(
                        value: settings.showCostNature,
                        activeThumbColor: colors.primary,
                        onChanged: (value) =>
                            _save(settings.copyWith(showCostNature: value)),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              const _SectionTitle(title: 'Descriptions'),
              const SizedBox(height: 12),
              _SettingsCard(
                child: descriptions.isEmpty
                    ? const _SettingRow(
                        icon: Icons.notes_rounded,
                        title: 'No descriptions yet',
                        subtitle:
                            'Descriptions from your transactions will appear here',
                        trailing: SizedBox.shrink(),
                      )
                    : Builder(
                        builder: (context) {
                          final query = _descriptionSearch.trim().toLowerCase();
                          final shown = query.isEmpty
                              ? descriptions
                              : descriptions
                                    .where(
                                      (d) =>
                                          d.name.toLowerCase().contains(query),
                                    )
                                    .toList();
                          return Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  10,
                                ),
                                child: TextField(
                                  controller: _descriptionSearchController,
                                  focusNode: _descriptionSearchFocusNode,
                                  decoration: InputDecoration(
                                    hintText: 'Search descriptions',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      size: 20,
                                    ),
                                    suffixIcon: _descriptionSearch.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'Clear search',
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                            ),
                                            onPressed: () {
                                              _descriptionSearchController
                                                  .clear();
                                              setState(
                                                () => _descriptionSearch = '',
                                              );
                                            },
                                          ),
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                  ),
                                  onChanged: (v) =>
                                      setState(() => _descriptionSearch = v),
                                ),
                              ),
                              const Divider(height: 1),
                              if (shown.isEmpty)
                                const _SettingRow(
                                  icon: Icons.search_off_rounded,
                                  title: 'No matching descriptions',
                                  subtitle: 'Try a different search',
                                  trailing: SizedBox.shrink(),
                                )
                              else
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 360,
                                  ),
                                  child: ListView.separated(
                                    shrinkWrap: true,
                                    padding: EdgeInsets.zero,
                                    itemCount: shown.length,
                                    separatorBuilder: (_, _) =>
                                        const Divider(height: 1),
                                    itemBuilder: (context, i) {
                                      final d = shown[i];
                                      return _SettingRow(
                                        icon: Icons.notes_rounded,
                                        title: d.name,
                                        subtitle:
                                            '${d.count} ${d.count == 1 ? 'transaction' : 'transactions'}',
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _ValueButton(
                                              value: 'Rename',
                                              onTap: () => _renameDescription(
                                                d,
                                                descriptions,
                                              ),
                                            ),
                                            if (descriptions.length > 1) ...[
                                              const SizedBox(width: 8),
                                              _ValueButton(
                                                value: 'Merge into…',
                                                onTap: () => _mergeDescription(
                                                  d,
                                                  descriptions,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
              ),

              const SizedBox(height: 28),

              const _SectionTitle(title: 'Data'),
              const SizedBox(height: 12),
              _SettingsCard(
                child: Column(
                  children: [
                    _SettingRow(
                      icon: Icons.download_rounded,
                      title: 'Export transactions',
                      subtitle:
                          'Save actual transactions as CSV (Excel-friendly)',
                      trailing: _ValueButton(
                        value: 'Export',
                        onTap: _exportTransactionsCsv,
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.timeline_rounded,
                      title: 'Export projections',
                      subtitle: 'Save projected occurrences in the current range as CSV',
                      trailing: _ValueButton(
                        value: 'Export',
                        onTap: _exportProjectionsCsv,
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.content_paste_rounded,
                      title: 'Paste import',
                      subtitle: 'Paste CSV / spreadsheet rows into the app',
                      trailing: _ValueButton(
                        value: 'Paste',
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (_) => const PasteTransactionsDialog(),
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    _SettingRow(
                      icon: Icons.folder_open_rounded,
                      title: 'Import CSV',
                      subtitle: 'Choose a transactions CSV file to import',
                      trailing: _ValueButton(
                        value: 'Import',
                        onTap: _importTransactionsCsv,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 40),

              Center(
                child: Text(
                  'Timechain  •  v$kAppVersion',
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) =>
          Center(child: Text('Error loading settings: $err')),
    );
  }

  Future<void> _exportTransactionsCsv() async {
    final messenger = ScaffoldMessenger.of(context);

    try {
      final txAsync = ref.read(actualTransactionsProvider);
      final accountsAsync = ref.read(accountsProvider);
      final categoriesAsync = ref.read(categoriesProvider);

      final txs = txAsync.valueOrNull;
      final accounts = accountsAsync.valueOrNull;
      final categories = categoriesAsync.valueOrNull;

      if (txs == null || accounts == null || categories == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Still loading data — try again in a moment'),
          ),
        );
        return;
      }

      final accountNames = {for (final a in accounts) a.id: a.name};
      final categoryNames = {for (final c in categories) c.id: c.name};

      final seenPairs = <String>{};
      final lines = <String>[
        'date,account,description,category,type,amount,notes',
      ];

      final sorted = [...txs]..sort((a, b) => b.date.compareTo(a.date));

      for (final t in sorted) {
        if (t.type == TransactionType.transfer) {
          final pairId = t.transferPairId;
          if (pairId == null || seenPairs.contains(pairId)) continue;
          seenPairs.add(pairId);

          final legs = txs.where((x) => x.transferPairId == pairId).toList();
          if (legs.length < 2) continue;

          final fromLeg = legs.firstWhere(
            (x) => x.amount < 0,
            orElse: () => legs.first,
          );
          final toLeg = legs.firstWhere(
            (x) => x.amount > 0,
            orElse: () => legs.last,
          );
          final fromName = accountNames[fromLeg.accountId] ?? 'Unknown';
          final toName = accountNames[toLeg.accountId] ?? 'Unknown';
          final amount = fromLeg.amount.abs();

          lines.add(
            [
              _csvDate(fromLeg.date),
              _csvEscape('$fromName → $toName'),
              _csvEscape(fromLeg.name),
              _csvEscape(categoryNames[fromLeg.categoryId] ?? 'Transfer'),
              'transfer',
              amount.toStringAsFixed(2),
              _csvEscape(fromLeg.notes ?? ''),
            ].join(','),
          );
          continue;
        }

        lines.add(
          [
            _csvDate(t.date),
            _csvEscape(accountNames[t.accountId] ?? ''),
            _csvEscape(t.name),
            _csvEscape(categoryNames[t.categoryId] ?? ''),
            t.type.name,
            t.amount.abs().toStringAsFixed(2),
            _csvEscape(t.notes ?? ''),
          ].join(','),
        );
      }

      final csv = lines.join('\n');

      final docs = await getApplicationDocumentsDirectory();
      final exportDir = Directory(p.join(docs.path, 'BudgetApp', 'exports'));
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }

      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final filePath = p.join(exportDir.path, 'transactions_$stamp.csv');
      await File(filePath).writeAsString(csv);

      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Exported ${lines.length - 1} rows to:\n$filePath'),
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _exportProjectionsCsv() async {
    final messenger = ScaffoldMessenger.of(context);

    try {
      // Prefer the already-expanded provider when available; fall back to repo + service.
      final occurrencesAsync = ref.read(projectionOccurrencesProvider);
      final paidIdsAsync = ref.read(paidOccurrenceIdsProvider);
      final skippedIdsAsync = ref.read(skippedOccurrenceIdsProvider);
      final accountsAsync = ref.read(accountsProvider);
      final categoriesAsync = ref.read(categoriesProvider);
      final templatesAsync = ref.read(
        projectedTransactionsProvider,
      ); // list of ProjectedTransaction
      final range = ref.read(projectionRangeProvider);

      final occurrences = occurrencesAsync.valueOrNull;
      final paidIds = paidIdsAsync.valueOrNull ?? <String>{};
      final skippedIds = skippedIdsAsync.valueOrNull ?? <String>{};
      final accounts = accountsAsync.valueOrNull;
      final categories = categoriesAsync.valueOrNull;
      final templates = templatesAsync.valueOrNull;

      if (occurrences == null ||
          accounts == null ||
          categories == null ||
          templates == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Still loading data — try again in a moment'),
          ),
        );
        return;
      }

      final accountNames = {for (final a in accounts) a.id: a.name};
      final categoryNames = {for (final c in categories) c.id: c.name};
      final templateById = {for (final t in templates) t.id: t};

      final lines = <String>[
        'date,account,description,category,type,amount,notes,paid,skipped,recurrence,series_id',
      ];

      // occurrences are already sorted by ProjectionService
      for (final occ in occurrences) {
        final template = templateById[occ.templateId];
        final accountName = accountNames[template?.accountId] ?? '';
        final isPaid = paidIds.contains(occ.id);
        final isSkipped = skippedIds.contains(occ.id);

        lines.add(
          [
            _csvDate(occ.date),
            _csvEscape(accountName),
            _csvEscape(occ.name),
            _csvEscape(categoryNames[occ.categoryId] ?? ''),
            occ.type.name,
            occ.amount.abs().toStringAsFixed(2),
            _csvEscape(template?.notes ?? ''),
            isPaid ? 'true' : 'false',
            isSkipped ? 'true' : 'false',
            occ.recurrence.name,
            occ.templateId,
          ].join(','),
        );
      }

      final csv = lines.join('\n');

      final docs = await getApplicationDocumentsDirectory();
      final exportDir = Directory(p.join(docs.path, 'BudgetApp', 'exports'));
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }

      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final filePath = p.join(exportDir.path, 'projections_$stamp.csv');
      await File(filePath).writeAsString(csv);

      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Exported ${lines.length - 1} projected rows '
            '(${_csvDate(range.start)} → ${_csvDate(range.end)}) to:\n$filePath',
          ),
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  String _csvDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _csvEscape(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  Future<void> _importTransactionsCsv() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.single;
    String text;
    if (file.bytes != null) {
      text = String.fromCharCodes(file.bytes!);
    } else if (file.path != null) {
      text = await File(file.path!).readAsString();
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not read file')));
      return;
    }

    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => PasteTransactionsDialog(initialText: text),
    );
  }

  Future<void> _switchBudgetDialog() async {
    final libraryPaths = await BudgetPaths.listBudgetPaths();
    final recents = await BudgetPaths.readRecents();
    if (!mounted) return;
    final current = DatabaseHelper.instance.currentPath;

    final chosen = await showDialog<String>(
      context: context,
      builder: (context) {
        final colors = AppColors.of(context);
        return AlertDialog(
          title: const Text('Switch budget'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Library',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (libraryPaths.isEmpty)
                    Text(
                      'No budgets in library folder.',
                      style: TextStyle(color: colors.textSecondary),
                    )
                  else
                    for (final path in libraryPaths)
                      ListTile(
                        dense: true,
                        title: Text(BudgetPaths.displayName(path)),
                        subtitle: Text(
                          p.basename(path),
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: path == current
                            ? Icon(Icons.check, color: colors.primary)
                            : null,
                        onTap: () => Navigator.pop(context, path),
                      ),
                  if (recents.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Recent',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final path in recents)
                      ListTile(
                        dense: true,
                        title: Text(BudgetPaths.displayName(path)),
                        subtitle: Text(
                          path,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: path == current
                            ? Icon(Icons.check, color: colors.primary)
                            : null,
                        onTap: () => Navigator.pop(context, path),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );

    if (chosen == null || chosen == current) return;
    try {
      await switchBudget(ref, chosen);
      // If switchBudget only handles library paths, use:
      // await DatabaseHelper.instance.openBudgetAt(chosen);
      ref.read(activeBudgetPathProvider.notifier).state =
          DatabaseHelper.instance.currentPath;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Switched to ${BudgetPaths.displayName(chosen)}'),
        ),
      );
    } catch (e) {
      // Recent file missing, etc.
      try {
        await DatabaseHelper.instance.openBudgetAt(chosen);
        await _afterBudgetChange();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Opened ${BudgetPaths.displayName(chosen)}')),
        );
      } catch (e2) {
        await BudgetPaths.removeRecent(chosen);
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e2')));
      }
    }
  }

  Future<void> _createBudgetDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Create budget'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Household',
            ),
            onSubmitted: (v) => Navigator.pop(context, v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    if (name == null || name.isEmpty) return;
    try {
      await createBudget(ref, name);
      ref.read(activeBudgetPathProvider.notifier).state =
          DatabaseHelper.instance.currentPath;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Created "$name"')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  String _lookbackShort(ProjectionLookbackMode m) {
    switch (m) {
      case ProjectionLookbackMode.monthStart:
        return '1st';
      case ProjectionLookbackMode.lastPay:
        return '\$←';
      case ProjectionLookbackMode.custom:
        return 'Custom';
    }
  }

  String _lookbackLabel(ProjectionLookbackMode m) {
    switch (m) {
      case ProjectionLookbackMode.monthStart:
        return 'Start of this month';
      case ProjectionLookbackMode.lastPay:
        return 'Since last projected income';
      case ProjectionLookbackMode.custom:
        return 'Custom date (set on Projection)';
    }
  }

  String _horizonShort(ProjectionHorizonMode m) {
    switch (m) {
      case ProjectionHorizonMode.eom:
        return 'EOM';
      case ProjectionHorizonMode.nextPay:
        return '→\$';
      case ProjectionHorizonMode.custom:
        return 'Custom';
    }
  }

  String _horizonLabel(ProjectionHorizonMode m) {
    switch (m) {
      case ProjectionHorizonMode.eom:
        return 'End of this month';
      case ProjectionHorizonMode.nextPay:
        return 'Day before next projected income';
      case ProjectionHorizonMode.custom:
        return 'Custom date (set on Projection)';
    }
  }

  Future<void> _cycleLookback(AppSettings settings) async {
    const order = ProjectionLookbackMode.values;
    final i = order.indexOf(settings.lookbackMode);
    final next = order[(i + 1) % order.length];
    await _save(settings.copyWith(lookbackMode: next));
    ref.read(projectionLookbackModeProvider.notifier).state = next;
  }

  Future<void> _cycleHorizon(AppSettings settings) async {
    const order = ProjectionHorizonMode.values;
    final i = order.indexOf(settings.horizonMode);
    final next = order[(i + 1) % order.length];
    await _save(settings.copyWith(horizonMode: next));
    ref.read(projectionHorizonModeProvider.notifier).state = next;
  }

  Future<void> _save(AppSettings updated) async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.updateSettings(updated);
    ref.invalidate(settingsProvider);
  }

  Future<void> _editNumber({
    required String title,
    required double current,
    required Future<void> Function(double) onSaved,
  }) async {
    final controller = TextEditingController(text: current.toStringAsFixed(2));

    final result = await showDialog<double>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount',
              prefixText: '\$ ',
            ),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final value = double.tryParse(controller.text);
                if (value != null) {
                  Navigator.pop(context, value);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (result != null) {
      await onSaved(result);
    }
  }

  Future<void> _changeMode(AppSettings current, AppMode newMode) async {
    await changeAppMode(ref, current, newMode);
  }

  Future<void> _updateTheme(AppSettings current, bool isDark) async {
    await _save(
      current.copyWith(
        themeMode: isDark ? ThemeModeSetting.dark : ThemeModeSetting.light,
      ),
    );
  }

  String _schemeLabel(AppColorScheme s) => switch (s) {
    AppColorScheme.defaultBlue => 'Ocean Breeze',
    AppColorScheme.neonNights => 'Tokyo Neon Nights',
    AppColorScheme.orange => 'Orange',
    AppColorScheme.neutral => 'Neutral',
    AppColorScheme.sky => 'Midnight Sky and Daytime Sky',
    AppColorScheme.modern => 'Modern',
    AppColorScheme.azeroth => 'Warcraft inspired',
  };

  String _schemeShort(AppColorScheme s) => switch (s) {
    AppColorScheme.defaultBlue => 'Ocean',
    AppColorScheme.neonNights => 'Neon',
    AppColorScheme.orange => 'Orange',
    AppColorScheme.neutral => 'Neutral',
    AppColorScheme.sky => 'Sky',
    AppColorScheme.modern => 'Modern',
    AppColorScheme.azeroth => 'Azeroth',
  };

  Future<void> _cycleColorScheme(AppSettings settings) async {
    final unlocked =
        ref.read(unlockedSchemesProvider).valueOrNull ?? <AppColorScheme>{};
    final order = visibleSchemes(unlocked);
    if (order.isEmpty) return;

    var i = order.indexOf(settings.colorScheme);
    if (i < 0) i = 0; // locked scheme no longer visible → start of free list
    final next = order[(i + 1) % order.length];
    await _save(settings.copyWith(colorScheme: next));
  }

  Future<void> _renameDescription(
    DescriptionCount description,
    List<DescriptionCount> allDescriptions,
  ) async {
    final controller = TextEditingController(text: description.name);
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename description'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Description',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (entered == null || entered.isEmpty || entered == description.name) {
      return;
    }
    if (!mounted) return;

    final existingMatch = findMatchingDescription(
      entered,
      allDescriptions,
      exclude: description.name,
    );

    final txWord = description.count == 1 ? 'transaction' : 'transactions';

    if (existingMatch != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Merge into existing description?'),
          content: Text(
            '"$entered" matches existing description "$existingMatch". '
            'This will merge "${description.name}" into "$existingMatch" '
            'and update ${description.count} $txWord.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Merge'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      final updated = await ref
          .read(actualTransactionsProvider.notifier)
          .renameOrMergeDescription(
            fromName: description.name,
            toName: existingMatch,
          );
      if (!mounted) return;
      final updatedWord = updated == 1 ? 'transaction' : 'transactions';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Merged "${description.name}" into "$existingMatch" ($updated $updatedWord updated)',
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename description?'),
        content: Text(
          'Rename "${description.name}" to "$entered"? '
          'This will update ${description.count} $txWord.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final updated = await ref
        .read(actualTransactionsProvider.notifier)
        .renameOrMergeDescription(
          fromName: description.name,
          toName: entered,
        );
    if (!mounted) return;
    final updatedWord = updated == 1 ? 'transaction' : 'transactions';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Renamed "${description.name}" to "$entered" ($updated $updatedWord updated)',
        ),
      ),
    );
  }

  Future<void> _mergeDescription(
    DescriptionCount source,
    List<DescriptionCount> allDescriptions,
  ) async {
    final targets = allDescriptions
        .where((d) => d.name != source.name)
        .toList();
    if (targets.isEmpty) return;

    var selectedTarget = targets.first.name;
    final txWord = source.count == 1 ? 'transaction' : 'transactions';

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text('Merge "${source.name}" into…'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownMenu<String>(
                    initialSelection: selectedTarget,
                    width: 380,
                    enableFilter: true,
                    requestFocusOnTap: true,
                    menuHeight: 280,
                    label: const Text('Target description'),
                    dropdownMenuEntries: [
                      for (final t in targets)
                        DropdownMenuEntry(
                          value: t.name,
                          label: '${t.name} (${t.count})',
                        ),
                    ],
                    onSelected: (v) {
                      if (v == null) return;
                      setDialogState(() => selectedTarget = v);
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'All ${source.count} $txWord with "${source.name}" will be '
                    'changed to "$selectedTarget", and "${source.name}" will '
                    'be removed from the list.',
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, selectedTarget),
                child: const Text('Merge'),
              ),
            ],
          );
        },
      ),
    );

    if (chosen == null || !mounted) return;

    final updated = await ref
        .read(actualTransactionsProvider.notifier)
        .renameOrMergeDescription(
          fromName: source.name,
          toName: chosen,
        );
    if (!mounted) return;
    final updatedWord = updated == 1 ? 'transaction' : 'transactions';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Merged "${source.name}" into "$chosen" ($updated $updatedWord updated)',
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final Widget child;
  const _SettingsCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: child,
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  const _SettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: colors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: colors.textSecondary),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _ValueButton extends StatelessWidget {
  final String value;
  final VoidCallback onTap;

  const _ValueButton({required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        backgroundColor: colors.surfaceElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        value,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ModeOption({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: colors.primary, size: 22),
          ],
        ),
      ),
    );
  }
}

class _UnlockThemeDialog extends StatefulWidget {
  const _UnlockThemeDialog();

  @override
  State<_UnlockThemeDialog> createState() => _UnlockThemeDialogState();
}

class _UnlockThemeDialogState extends State<_UnlockThemeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      title: const Text('Unlock theme'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Code',
          hintText: 'Enter unlock code',
        ),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}
