import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../core/utils/snackbars.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';
import '../widgets/add_projected_dialog.dart';
import '../../core/utils/category_color.dart';

enum _PlanFilter { all, income, expense, savings }

bool _isEndedPriorMonth(ProjectedTransaction t, DateTime today) {
  final end = t.recurrenceEnd;
  if (end == null) return false;
  final endMonth = DateTime(end.year, end.month);
  final thisMonth = DateTime(today.year, today.month);
  return endMonth.isBefore(thisMonth);
}

bool _isDimmedActiveEnded(ProjectedTransaction t, DateTime today) {
  final end = t.recurrenceEnd;
  if (end == null) return false;
  if (_isEndedPriorMonth(t, today)) return false;
  final endDay = DateTime(end.year, end.month, end.day);
  final todayDay = DateTime(today.year, today.month, today.day);
  return !endDay.isAfter(todayDay);
}

class ProjectedListScreen extends ConsumerStatefulWidget {
  const ProjectedListScreen({super.key});

  @override
  ConsumerState<ProjectedListScreen> createState() =>
      _ProjectedListScreenState();
}

class _ProjectedListScreenState extends ConsumerState<ProjectedListScreen> {
  String _query = SessionViewState.planSearch.trim().toLowerCase();
  late final TextEditingController _searchController = TextEditingController(
    text: SessionViewState.planSearch,
  );
  final FocusNode _searchFocusNode = FocusNode();
  String? _selectedCategoryId = SessionViewState.planCategoryId;
  CostNature? _selectedCostNature = SessionViewState.planCostNature == null
      ? null
      : CostNature.values[SessionViewState.planCostNature!];
  bool _showEnded = SessionViewState.planShowEnded;
  _PlanFilter _filter = _PlanFilter.values[SessionViewState.planFilter];

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(searchFocusRequestProvider, (_, _) {
      _searchFocusNode.requestFocus();
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _searchController.text.length,
      );
    });

    // Remember the current filters for as long as the app is open.
    SessionViewState.planCategoryId = _selectedCategoryId;
    SessionViewState.planCostNature = _selectedCostNature?.index;
    SessionViewState.planShowEnded = _showEnded;
    SessionViewState.planFilter = _filter.index;

    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final today = DateTime.now();

    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final showCostNature = settings.showCostNature;

    if (!showCostNature && _selectedCostNature != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedCostNature = null);
      });
    }

    final incomesAsync = ref.watch(projectedIncomesProvider);
    final expensesAsync = ref.watch(projectedExpensesProvider);
    final categoriesAsync = ref.watch(categoriesProvider);

    final categoryNames = <String, String>{
      for (final c in categoriesAsync.valueOrNull ?? []) c.id: c.name,
    };
    final categoryColors = <String, String>{
      for (final c in categoriesAsync.valueOrNull ?? []) c.id: c.color,
    };
    final categoryIsSavings = <String, bool>{
      for (final c in categoriesAsync.valueOrNull ?? []) c.id: c.isSavings,
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 8, 32, 12),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.border),
                  ),
                  child: TextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    onChanged: (value) {
                      SessionViewState.planSearch = value;
                      setState(() => _query = value.trim().toLowerCase());
                    },
                    decoration: const InputDecoration(
                      hintText: 'Search...',
                      prefixIcon: Icon(Icons.search, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
              if (_selectedCategoryId != null ||
                  _selectedCostNature != null) ...[
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: () => setState(() {
                    _selectedCategoryId = null;
                    _selectedCostNature = null;
                  }),
                  icon: const Icon(Icons.filter_alt_off, size: 18),
                  label: const Text('Clear filter'),
                ),
              ],
              const SizedBox(width: 12),
              FilterChip(
                label: const Text('Show ended'),
                selected: _showEnded,
                onSelected: (v) => setState(() => _showEnded = v),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                backgroundColor: colors.surfaceElevated,
                selectedColor: colors.primary.withValues(
                  alpha: isDark ? 0.25 : 0.15,
                ),
                checkmarkColor: colors.primary,
                side: BorderSide(
                  color: _showEnded
                      ? colors.primary.withValues(alpha: isDark ? 0.7 : 0.9)
                      : colors.border,
                  width: 1,
                ),
                labelStyle: TextStyle(
                  fontSize: 14,
                  fontWeight: _showEnded ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
          child: Row(
            children: [
              _PlanChip(
                label: 'All',
                selected: _filter == _PlanFilter.all,
                onTap: () => setState(() => _filter = _PlanFilter.all),
              ),
              const SizedBox(width: 8),
              _PlanChip(
                label: 'Income',
                selected: _filter == _PlanFilter.income,
                onTap: () => setState(() => _filter = _PlanFilter.income),
              ),
              const SizedBox(width: 8),
              _PlanChip(
                label: 'Expense',
                selected: _filter == _PlanFilter.expense,
                onTap: () => setState(() => _filter = _PlanFilter.expense),
              ),
              const SizedBox(width: 8),
              _PlanChip(
                label: 'Savings',
                selected: _filter == _PlanFilter.savings,
                onTap: () => setState(() => _filter = _PlanFilter.savings),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) =>
                        const AddProjectedDialog(type: TransactionType.income),
                  );
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Income'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) => const AddProjectedDialog(
                      type: TransactionType.expense,
                      lockKind: true,
                    ),
                  );
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Expense'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) => const AddProjectedDialog(
                      type: TransactionType.expense,
                      initialSavings: true,
                      lockKind: true,
                    ),
                  );
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Savings'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: incomesAsync.when(
            data: (incomes) {
              return expensesAsync.when(
                data: (expenses) {
                  final living = expenses
                      .where((t) => categoryIsSavings[t.categoryId] != true)
                      .toList();
                  final savings = expenses
                      .where((t) => categoryIsSavings[t.categoryId] == true)
                      .toList();

                  List<ProjectedTransaction> applyCommon(
                    List<ProjectedTransaction> src,
                  ) {
                    var list = List<ProjectedTransaction>.from(src);
                    if (_query.isNotEmpty) {
                      list = list
                          .where((t) => t.name.toLowerCase().contains(_query))
                          .toList();
                    }
                    if (_selectedCategoryId != null) {
                      list = list
                          .where((t) => t.categoryId == _selectedCategoryId)
                          .toList();
                    }
                    if (_selectedCostNature != null) {
                      list = list
                          .where((t) => t.costNature == _selectedCostNature)
                          .toList();
                    }
                    return list;
                  }

                  final showIncome =
                      _filter == _PlanFilter.all ||
                      _filter == _PlanFilter.income;
                  final showExpense =
                      _filter == _PlanFilter.all ||
                      _filter == _PlanFilter.expense;
                  final showSavings =
                      _filter == _PlanFilter.all ||
                      _filter == _PlanFilter.savings;

                  final incomeList = showIncome
                      ? applyCommon(incomes)
                      : <ProjectedTransaction>[];
                  final expenseList = showExpense
                      ? applyCommon(living)
                      : <ProjectedTransaction>[];
                  final savingsList = showSavings
                      ? applyCommon(savings)
                      : <ProjectedTransaction>[];

                  List<ProjectedTransaction> splitActive(
                    List<ProjectedTransaction> src,
                  ) => src.where((t) => !_isEndedPriorMonth(t, today)).toList();
                  List<ProjectedTransaction> splitEnded(
                    List<ProjectedTransaction> src,
                  ) {
                    final list = src
                        .where((t) => _isEndedPriorMonth(t, today))
                        .toList();
                    list.sort(
                      (a, b) => b.recurrenceEnd!.compareTo(a.recurrenceEnd!),
                    );
                    return list;
                  }

                  final incomeActive = splitActive(incomeList);
                  final expenseActive = splitActive(expenseList);
                  final savingsActive = splitActive(savingsList);
                  final ended = [
                    ...splitEnded(incomeList),
                    ...splitEnded(expenseList),
                    ...splitEnded(savingsList),
                  ];

                  final items = <_PlanItem>[];
                  if (showIncome && incomeActive.isNotEmpty) {
                    items.add(const _PlanItem.header('Income'));
                    for (final t in incomeActive) {
                      items.add(_PlanItem.tx(t, isIncome: true));
                    }
                  }
                  if (showExpense && expenseActive.isNotEmpty) {
                    items.add(const _PlanItem.header('Expenses'));
                    for (final t in expenseActive) {
                      items.add(_PlanItem.tx(t, isIncome: false));
                    }
                  }
                  if (showSavings && savingsActive.isNotEmpty) {
                    items.add(const _PlanItem.header('Savings'));
                    for (final t in savingsActive) {
                      items.add(_PlanItem.tx(t, isIncome: false));
                    }
                  }
                  if (_showEnded && ended.isNotEmpty) {
                    items.add(const _PlanItem.header('Ended'));
                    for (final t in ended) {
                      items.add(
                        _PlanItem.tx(
                          t,
                          isIncome: t.type == TransactionType.income,
                          ended: true,
                        ),
                      );
                    }
                  }

                  if (items.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.list_alt_rounded,
                            size: 48,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            ended.isNotEmpty && !_showEnded
                                ? 'No active planned items'
                                : 'No planned items yet',
                            style: TextStyle(
                              fontSize: 16,
                              color: colors.textSecondary,
                            ),
                          ),
                          if (ended.isNotEmpty && !_showEnded) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _showEnded = true),
                              child: Text('Show ${ended.length} ended'),
                            ),
                          ],
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      if (item.header != null) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                          child: Text(
                            item.header!,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        );
                      }
                      final tx = item.tx!;
                      return _ProjectedCard(
                        key: ValueKey(tx.id),
                        transaction: tx,
                        isIncome: item.isIncome,
                        categoryName: categoryNames[tx.categoryId] ?? 'Unknown',
                        categoryColor: categoryColors[tx.categoryId],
                        isSavings: categoryIsSavings[tx.categoryId] == true,
                        selectedCategoryId: _selectedCategoryId,
                        selectedCostNature: _selectedCostNature,
                        showCostNature: showCostNature,
                        filterSavings: _filter == _PlanFilter.savings,
                        forceDim: item.ended || _isDimmedActiveEnded(tx, today),
                        onCategoryTap: (id) {
                          setState(() {
                            _selectedCategoryId = _selectedCategoryId == id
                                ? null
                                : id;
                          });
                        },
                        onCostNatureTap: (nature) {
                          setState(() {
                            _selectedCostNature = _selectedCostNature == nature
                                ? null
                                : nature;
                          });
                        },
                        onSavingsTap: () {
                          setState(() {
                            _filter = _filter == _PlanFilter.savings
                                ? _PlanFilter.all
                                : _PlanFilter.savings;
                            _selectedCostNature = null;
                          });
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }
}

class _PlanItem {
  final String? header;
  final ProjectedTransaction? tx;
  final bool isIncome;
  final bool ended;

  const _PlanItem.header(this.header)
    : tx = null,
      isIncome = false,
      ended = false;

  const _PlanItem.tx(this.tx, {required this.isIncome, this.ended = false})
    : header = null;
}

class _PlanChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PlanChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
      backgroundColor: colors.surfaceElevated,
      selectedColor: colors.primary.withValues(alpha: 0.2),
      checkmarkColor: colors.primary,
      side: BorderSide(color: selected ? colors.primary : colors.border),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class _ProjectedCard extends ConsumerWidget {
  final ProjectedTransaction transaction;
  final bool isIncome;
  final String categoryName;
  final String? categoryColor;
  final bool isSavings;
  final String? selectedCategoryId;
  final CostNature? selectedCostNature;
  final bool showCostNature;
  final bool filterSavings;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<CostNature> onCostNatureTap;
  final VoidCallback onSavingsTap;
  final bool forceDim;

  const _ProjectedCard({
    super.key,
    required this.transaction,
    required this.isIncome,
    required this.categoryName,
    this.categoryColor,
    required this.isSavings,
    required this.selectedCategoryId,
    required this.selectedCostNature,
    required this.showCostNature,
    required this.filterSavings,
    required this.onCategoryTap,
    required this.onCostNatureTap,
    required this.onSavingsTap,
    this.forceDim = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final filterDim =
        selectedCategoryId != null &&
        selectedCategoryId != transaction.categoryId;
    final natureDim =
        selectedCostNature != null &&
        selectedCostNature != transaction.costNature;
    final savingsDim = filterSavings && !isSavings;

    final opacity = (filterDim || natureDim || savingsDim)
        ? 0.35
        : (forceDim ? 0.55 : 1.0);

    String recurrenceText = switch (transaction.recurrence) {
      RecurrenceType.none => 'One-time',
      RecurrenceType.weekly => 'Weekly',
      RecurrenceType.biweekly => 'Bi-weekly',
      RecurrenceType.quarterly => 'Quarterly',
      RecurrenceType.monthly => 'Monthly',
      RecurrenceType.twiceMonthly => 'Twice a month',
      RecurrenceType.yearly => 'Yearly',
    };

    if (transaction.recurrenceEnd != null) {
      final e = transaction.recurrenceEnd!;
      final endStr =
          '${e.year}-${e.month.toString().padLeft(2, '0')}-${e.day.toString().padLeft(2, '0')}';
      recurrenceText = '$recurrenceText · ends $endStr';
    }

    return Opacity(
      opacity: opacity,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Builder(
              builder: (context) {
                final catColor = categoryColor == null
                    ? CategoryColor.parse('', fallback: colors.primary)
                    : CategoryColor.parse(
                        categoryColor!,
                        fallback: colors.primary,
                      );
                return Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: forceDim
                        ? colors.textSecondary
                        : (catColor.isGradient ? null : catColor.start),
                    gradient: forceDim || !catColor.isGradient
                        ? null
                        : LinearGradient(
                            colors: [catColor.start, catColor.end!],
                          ),
                  ),
                );
              },
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      InkWell(
                        onTap: () => onCategoryTap(transaction.categoryId),
                        borderRadius: BorderRadius.circular(4),
                        child: Text(
                          categoryName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                selectedCategoryId == transaction.categoryId
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '  ·  $recurrenceText',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      if (isSavings) ...[
                        const SizedBox(width: 6),
                        _ListSavingsBadge(
                          selected: filterSavings,
                          onTap: onSavingsTap,
                        ),
                      ] else if (showCostNature && !isIncome) ...[
                        const SizedBox(width: 6),
                        _ListCostBadge(
                          nature: transaction.costNature,
                          selected:
                              selectedCostNature == transaction.costNature,
                          onTap: () => onCostNatureTap(transaction.costNature),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Text(
              isIncome
                  ? '+${money(transaction.amount)}'
                  : money(-transaction.amount),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: isIncome ? colors.successColor : colors.dangerColor,
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              icon: Icon(
                Icons.more_vert,
                size: 20,
                color: colors.textSecondary,
              ),
              onSelected: (value) async {
                final notifier = ref.read(
                  projectedTransactionsProvider.notifier,
                );

                if (value == 'delete') {
                  final name = transaction.name;
                  final toRestore = transaction;

                  await notifier.delete(transaction.id);

                  if (!context.mounted) return;
                  showUndoSnackBar(
                    context,
                    message: '"$name" deleted',
                    onUndo: () async {
                      await notifier.restore(toRestore);
                    },
                  );
                }

                if (value == 'edit') {
                  showDialog(
                    context: context,
                    builder: (context) => AddProjectedDialog(
                      type: transaction.type,
                      existing: transaction,
                    ),
                  );
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete', style: TextStyle(color: Colors.red)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ListCostBadge extends StatelessWidget {
  final CostNature nature;
  final bool selected;
  final VoidCallback? onTap;

  const _ListCostBadge({
    required this.nature,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isFixed = nature == CostNature.fixed;
    final bg = isFixed
        ? colors.compliment1.withValues(alpha: selected ? 0.35 : 0.10)
        : colors.compliment2.withValues(alpha: selected ? 0.35 : 0.10);
    final fg = isFixed ? colors.compliment1 : colors.compliment2;

    return Tooltip(
      message: selected
          ? (isFixed
                ? 'Showing Fixed only · tap to clear'
                : 'Showing Variable only · tap to clear')
          : (isFixed ? 'Fixed · tap to filter' : 'Variable · tap to filter'),
      waitDuration: const Duration(milliseconds: 500),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: selected ? Border.all(color: fg, width: 1.5) : null,
          ),
          child: Text(
            isFixed ? 'F' : 'V',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _ListSavingsBadge extends StatelessWidget {
  final bool selected;
  final VoidCallback? onTap;

  const _ListSavingsBadge({this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final fg = colors.compliment3;
    final bg = fg.withValues(alpha: selected ? 0.35 : 0.10);

    return Tooltip(
      message: selected
          ? 'Showing Savings only · tap to clear'
          : 'Savings · tap to filter',
      waitDuration: const Duration(milliseconds: 500),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: selected ? Border.all(color: fg, width: 1.5) : null,
          ),
          child: Text(
            'S',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}
