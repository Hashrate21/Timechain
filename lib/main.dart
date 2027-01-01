import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/layout/breakpoints.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_colors.dart';
import 'domain/entities/app_settings.dart';
import 'domain/entities/projected_transaction.dart';
import 'presentation/navigation/sidebar.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/providers/settings_provider.dart';
import 'presentation/session_view_state.dart';
import 'presentation/screens/accounts_screen.dart';
import 'presentation/screens/actual_transactions_screen.dart';
import 'presentation/screens/actuals_dashboard_screen.dart';
import 'presentation/screens/analytics_screen.dart';
import 'presentation/screens/calendar_screen.dart';
import 'presentation/screens/categories_screen.dart';
import 'presentation/screens/dashboard_screen.dart';
import 'presentation/screens/help_screen.dart';
import 'presentation/screens/month_dashboard_screen.dart';
import 'presentation/screens/outlook_screen.dart';
import 'presentation/screens/projected_list_screen.dart';
import 'presentation/screens/projection_screen.dart';
import 'presentation/screens/settings_screen.dart';
import 'presentation/screens/tools_screen.dart';
import 'presentation/widgets/accounts_side_panel.dart';
import 'presentation/widgets/projection_summary_side_panel.dart';
import 'presentation/widgets/categories_side_panel.dart';
import 'presentation/widgets/dashboard_projection_side_panel.dart';
import 'presentation/widgets/dashboard_actuals_side_panel.dart';
import 'presentation/widgets/transactions_side_panel.dart';
import 'presentation/widgets/projected_series_side_panel.dart';
import 'presentation/widgets/add_actual_transaction_dialog.dart';
import 'presentation/widgets/add_projected_dialog.dart';
import 'core/constants/theme_unlock.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();

    const size = Size(1280, 920);
    const options = WindowOptions(
      size: size,
      minimumSize: Size(1100, 700),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      title: 'Timechain',
    );

    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const ProviderScope(child: BudgetApp()));
}

class BudgetApp extends ConsumerWidget {
  const BudgetApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);

    return settingsAsync.when(
      data: (settings) {
        final themeMode = switch (settings.themeMode) {
          ThemeModeSetting.light => ThemeMode.light,
          ThemeModeSetting.dark => ThemeMode.dark,
          ThemeModeSetting.system => ThemeMode.system,
        };

        final unlocked =
            ref.watch(unlockedSchemesProvider).valueOrNull ??
            <AppColorScheme>{};
        final scheme = isSchemeUnlocked(settings.colorScheme, unlocked)
            ? settings.colorScheme
            : AppColorScheme.defaultBlue;

        return MaterialApp(
          title: 'Timechain',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(scheme),
          darkTheme: AppTheme.dark(scheme),
          themeMode: themeMode,
          home: const HomeShell(),
        );
      },
      loading: () => const MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      error: (err, stack) => MaterialApp(
        home: Scaffold(body: Center(child: Text('Error: $err'))),
      ),
    );
  }
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _selectedIndex = 0;
  // Combined Dashboards tab: 0 Projection, 1 Actuals, 2 Month.
  // Kept for the session only, like the other view choices.
  int _dashboardTab = SessionViewState.combinedDashboardTab;
  int _calendarView = SessionViewState.calendarView;
  bool _showHelp = false;
  AppMode? _screenMode;

  // HomeShell's own route is below every dialog, popup menu and dropdown route.
  bool get _hasBlockingOverlay => ModalRoute.of(context)?.isCurrent != true;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleShortcut);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleShortcut);
    super.dispose();
  }

  // Global so the shortcuts work even when focus leaves the shell's subtree,
  // for example after clicking outside a focused search field.
  bool _handleShortcut(KeyEvent event) {
    if (!mounted || !context.mounted || event is! KeyDownEvent) return false;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.keyN && key != LogicalKeyboardKey.keyF) {
      return false;
    }

    final keyboard = HardwareKeyboard.instance;
    final isMac = Platform.isMacOS;
    bool matches(LogicalKeyboardKey trigger, {bool shift = false}) {
      return SingleActivator(
        trigger,
        control: !isMac,
        meta: isMac,
        shift: shift,
      ).accepts(event, keyboard);
    }

    final isSearch = matches(LogicalKeyboardKey.keyF);
    final isAdd = matches(LogicalKeyboardKey.keyN);
    final isAddPlanned = matches(LogicalKeyboardKey.keyN, shift: true);
    if (!isSearch && !isAdd && !isAddPlanned) return false;
    if (_hasBlockingOverlay) return false;

    final mode = ref.read(appModeProvider);
    if (isSearch) {
      _triggerSearch(mode);
      return true;
    }
    if (isAdd) {
      _openPrimaryAdd(mode);
      return true;
    }
    if (mode != AppMode.actuals) {
      _openAddPlanned();
      return true;
    }
    return false;
  }

  void _openAddActual() {
    if (_hasBlockingOverlay) return;
    showDialog(
      context: context,
      builder: (context) => const AddActualTransactionDialog(),
    );
  }

  void _openAddPlanned() {
    if (_hasBlockingOverlay) return;
    showDialog(
      context: context,
      builder: (context) =>
          const AddProjectedDialog(type: TransactionType.expense),
    );
  }

  void _openPrimaryAdd(AppMode mode) {
    if (mode == AppMode.projection) {
      _openAddPlanned();
    } else {
      _openAddActual();
    }
  }

  void _triggerSearch(AppMode mode) {
    if (_hasBlockingOverlay) return;
    final eff = _effectiveIndex(mode, _selectedIndex);
    final hasSearchHere =
        _showHelp ||
        eff == 99 ||
        (mode == AppMode.actuals && eff == 1) ||
        (mode == AppMode.combined && eff == 4) ||
        (mode != AppMode.actuals && (eff == 1 || eff == 2));

    if (hasSearchHere) {
      ref.read(searchFocusRequestProvider.notifier).state++;
      return;
    }

    setState(() {
      _showHelp = false;
      _selectedIndex = mode == AppMode.combined ? 4 : 1;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasBlockingOverlay) return;
      ref.read(searchFocusRequestProvider.notifier).state++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final appMode = ref.watch(appModeProvider);
    final loadedMode = ref.watch(settingsProvider).valueOrNull?.appMode;
    if (loadedMode != null) {
      final previous = _screenMode;
      if (previous != null && previous != loadedMode) {
        _selectedIndex = _indexForNewMode(previous, loadedMode, _selectedIndex);
      }
      if (previous != loadedMode) {
        // Keep Month and shared tabs; otherwise use the new mode's main dashboard.
        if (loadedMode == AppMode.projection &&
            _dashboardTab != 0 &&
            _dashboardTab != 2) {
          _dashboardTab = 0;
        } else if (loadedMode == AppMode.actuals &&
            _dashboardTab != 1 &&
            _dashboardTab != 2) {
          _dashboardTab = 1;
        }
        SessionViewState.combinedDashboardTab = _dashboardTab;
      }
      _screenMode = loadedMode;
    }

    return Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              Sidebar(
                selectedIndex: _showHelp ? -1 : _selectedIndex,
                onItemSelected: (index) {
                  setState(() {
                    _showHelp = false;
                    _selectedIndex = index;
                  });
                },
                onHelpTap: () {
                  setState(() => _showHelp = true);
                },
                onAddTap: () => _openPrimaryAdd(appMode),
              ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final windowWidth = MediaQuery.sizeOf(context).width;
                final wide = windowWidth >= kWideSideBreakpoint;

                final showProjectionSide =
                    !_showHelp && _selectedIndex == 3 && wide;

                final showAccountsSide =
                    !_showHelp &&
                    wide &&
                    ((appMode == AppMode.actuals && _selectedIndex == 2) ||
                        (appMode == AppMode.combined && _selectedIndex == 5));

                final showCategoriesSide =
                    !_showHelp && wide && _selectedIndex == 90;

                final onDashboard =
                    !_showHelp &&
                    _effectiveIndex(appMode, _selectedIndex) == 0 &&
                    wide;
                final showDashboardProjectionSide =
                    onDashboard &&
                    ((appMode == AppMode.projection && _dashboardTab != 2) ||
                        (appMode == AppMode.combined && _dashboardTab == 0));
                final showDashboardActualsSide =
                    onDashboard &&
                    ((appMode == AppMode.actuals && _dashboardTab != 2) ||
                        (appMode == AppMode.combined && _dashboardTab == 1));
                final showTransactionsSide =
                    !_showHelp &&
                    wide &&
                    ((appMode == AppMode.actuals && _selectedIndex == 1) ||
                        (appMode == AppMode.combined && _selectedIndex == 4));
                final showPlanSide =
                    !_showHelp &&
                    wide &&
                    (appMode == AppMode.projection ||
                        appMode == AppMode.combined) &&
                    (_selectedIndex == 1 || _selectedIndex == 2);

                final showSide =
                    showProjectionSide ||
                    showAccountsSide ||
                    showCategoriesSide ||
                    showDashboardProjectionSide ||
                    showDashboardActualsSide ||
                    showTransactionsSide ||
                    showPlanSide;

                final sideWidth = showSide
                    ? (constraints.maxWidth - kContentMaxWidth - 16).clamp(
                        kSideRailMinWidth,
                        kSideRailMaxWidth,
                      )
                    : 0.0;

                final mainWidth = showSide
                    ? (constraints.maxWidth - sideWidth - 16).clamp(
                        0.0,
                        kContentMaxWidth,
                      )
                    : constraints.maxWidth.clamp(0.0, kContentMaxWidth);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: mainWidth,
                      height: constraints.maxHeight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(32, 28, 32, 8),
                            child: Row(
                              children: [
                                Text(
                                  _showHelp
                                      ? 'Guide'
                                      : _getTitle(
                                          appMode,
                                          _effectiveIndex(
                                            appMode,
                                            _selectedIndex,
                                          ),
                                        ),
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                if (!_showHelp &&
                                    _effectiveIndex(appMode, _selectedIndex) ==
                                        0) ...[
                                  const SizedBox(width: 24),
                                  _DashboardToggle(
                                    mode: appMode,
                                    selected: _dashboardTab,
                                    onChanged: (value) {
                                      setState(() {
                                        _dashboardTab = value;
                                        SessionViewState.combinedDashboardTab =
                                            value;
                                      });
                                    },
                                  ),
                                ],
                                if (!_showHelp &&
                                    _effectiveIndex(appMode, _selectedIndex) ==
                                        60) ...[
                                  const SizedBox(width: 24),
                                  _CalendarToggle(
                                    selected: _calendarView,
                                    onChanged: (value) {
                                      setState(() {
                                        _calendarView = value;
                                        SessionViewState.calendarView = value;
                                      });
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Expanded(
                            child: _showHelp
                                ? const HelpScreen()
                                : _buildContent(
                                    appMode,
                                    _effectiveIndex(appMode, _selectedIndex),
                                  ),
                          ),
                        ],
                      ),
                    ),
                    if (showSide) ...[
                      const SizedBox(width: 16),
                      SizedBox(
                        width: sideWidth,
                        child: showProjectionSide
                            ? const ProjectionSummarySidePanel()
                            : showAccountsSide
                            ? const AccountsSidePanel()
                            : showCategoriesSide
                            ? const CategoriesSidePanel()
                            : showDashboardProjectionSide
                            ? const DashboardProjectionSidePanel()
                            : showDashboardActualsSide
                            ? const DashboardActualsSidePanel()
                            : showPlanSide
                            ? const ProjectedSeriesSidePanel()
                            : const TransactionsSidePanel(),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
        ),
    );
  }

  /// Keeps the same screen when the new mode has it; otherwise Dashboard.
  int _indexForNewMode(AppMode from, AppMode to, int index) {
    if (index == 0 ||
        index == 60 ||
        index == 70 ||
        index == 80 ||
        index == 90 ||
        index == 99) {
      return index;
    }

    if (from != AppMode.actuals &&
        (index == 1 || index == 2 || index == 3 || index == 6)) {
      // Schedule, Projection and Outlook
      return to != AppMode.actuals ? index : 0;
    }

    final isTransactions =
        (from == AppMode.actuals && index == 1) ||
        (from == AppMode.combined && index == 4);
    final isAccounts =
        (from == AppMode.actuals && index == 2) ||
        (from == AppMode.combined && index == 5);
    if (isTransactions || isAccounts) {
      if (to == AppMode.actuals) return isTransactions ? 1 : 2;
      if (to == AppMode.combined) return isTransactions ? 4 : 5;
      return 0;
    }
    return 0;
  }

  /// Outlook (6) only exists in Projection and Combined modes.
  int _effectiveIndex(AppMode mode, int index) {
    if (mode == AppMode.actuals && index == 6) return 0;
    return index;
  }

  String _getTitle(AppMode mode, int index) {
    if (index == 0) {
      return 'Dashboards';
    }

    if (mode == AppMode.projection || mode == AppMode.combined) {
      switch (index) {
        case 1:
        case 2:
          return 'Schedule';
        case 3:
          return 'Projection';
        case 6:
          return 'Outlook';
      }
    }

    if (mode == AppMode.actuals) {
      switch (index) {
        case 1:
          return 'Transactions';
        case 2:
          return 'Accounts';
      }
    }

    if (mode == AppMode.combined) {
      switch (index) {
        case 4:
          return 'Transactions';
        case 5:
          return 'Accounts';
      }
    }
    if (index == 60) return 'Calendar';
    if (index == 80) return 'Analytics';
    if (index == 90) return 'Categories';
    if (index == 70) return 'Tools';
    if (index == 99) return 'Settings';

    return 'Budget';
  }

  Widget _buildContent(AppMode mode, int index) {
    if (index == 0) {
      if (mode == AppMode.combined) {
        return switch (_dashboardTab) {
          1 => const ActualsDashboardScreen(),
          2 => const MonthDashboardScreen(),
          _ => const DashboardScreen(),
        };
      }
      if (mode == AppMode.projection) {
        return _dashboardTab == 2
            ? const MonthDashboardScreen()
            : const DashboardScreen();
      }
      if (mode == AppMode.actuals) {
        return _dashboardTab == 2
            ? const MonthDashboardScreen()
            : const ActualsDashboardScreen();
      }
    }

    if (mode == AppMode.projection || mode == AppMode.combined) {
      switch (index) {
        case 1:
        case 2:
          return const ProjectedListScreen();
        case 3:
          return const ProjectionScreen();
        case 6:
          return const OutlookScreen();
      }
    }

    if (mode == AppMode.actuals) {
      switch (index) {
        case 1:
          return const ActualTransactionsScreen();
        case 2:
          return const AccountsScreen();
      }
    }

    if (mode == AppMode.combined) {
      switch (index) {
        case 4:
          return const ActualTransactionsScreen();
        case 5:
          return const AccountsScreen();
      }
    }

    if (index == 60) return CalendarScreen(agendaView: _calendarView == 1);
    if (index == 80) return const AnalyticsScreen();
    if (index == 90) return const CategoriesScreen();
    if (index == 70) return const ToolsScreen();
    if (index == 99) return const SettingsScreen();

    return const Center(child: Text('Coming soon'));
  }
}

class _DashboardToggle extends StatelessWidget {
  final AppMode mode;
  final int selected;
  final ValueChanged<int> onChanged;

  const _DashboardToggle({
    required this.mode,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mode != AppMode.actuals)
            _ToggleButton(
              label: 'Projection',
              selected: selected == 0,
              onTap: () => onChanged(0),
            ),
          if (mode != AppMode.projection)
            _ToggleButton(
              label: 'Actuals',
              selected: selected == 1,
              onTap: () => onChanged(1),
            ),
          _ToggleButton(
            label: 'Month',
            selected: selected == 2,
            onTap: () => onChanged(2),
          ),
        ],
      ),
    );
  }
}

class _CalendarToggle extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onChanged;

  const _CalendarToggle({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleButton(
            label: 'Grid',
            selected: selected == 0,
            onTap: () => onChanged(0),
          ),
          _ToggleButton(
            label: 'Agenda',
            selected: selected == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ToggleButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
