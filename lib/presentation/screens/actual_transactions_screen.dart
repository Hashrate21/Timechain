import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../core/utils/snackbars.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';
import '../widgets/add_actual_transaction_dialog.dart';
import '../../core/utils/account_icons.dart';

class ActualTransactionsScreen extends ConsumerStatefulWidget {
  const ActualTransactionsScreen({super.key});

  @override
  ConsumerState<ActualTransactionsScreen> createState() =>
      _ActualTransactionsScreenState();
}

class _ActualTransactionsScreenState
    extends ConsumerState<ActualTransactionsScreen> {
  String _query = SessionViewState.transactionsSearch.trim().toLowerCase();
  late final TextEditingController _searchController = TextEditingController(
    text: SessionViewState.transactionsSearch,
  );
  String? _selectedAccountId = SessionViewState.transactionsAccountId;
  TransactionType? _typeFilter = SessionViewState.transactionsTypeFilter == null
      ? null
      : TransactionType.values[SessionViewState.transactionsTypeFilter!];
  bool _savingsFilter = SessionViewState.transactionsSavingsFilter;
  bool _byMonth = SessionViewState.transactionsByMonth;
  DateTime _month = SessionViewState.transactionsMonth ??
      DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Remember the current filters for as long as the app is open.
    SessionViewState.transactionsAccountId = _selectedAccountId;
    SessionViewState.transactionsTypeFilter = _typeFilter?.index;
    SessionViewState.transactionsSavingsFilter = _savingsFilter;
    SessionViewState.transactionsByMonth = _byMonth;
    SessionViewState.transactionsMonth = _month;

    final colors = AppColors.of(context);
    final transactionsAsync = ref.watch(actualTransactionsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final selectedCategoryId = ref.watch(transactionsCategoryFilterProvider);

    final categoryNames = <String, String>{
      for (final c in categoriesAsync.valueOrNull ?? []) c.id: c.name,
    };
    final categoryIsSavings = <String, bool>{
      for (final c in categoriesAsync.valueOrNull ?? []) c.id: c.isSavings,
    };
    final accountNames = <String, String>{
      for (final a in accountsAsync.valueOrNull ?? []) a.id: a.name,
    };

    void setCategoryFilter(String? id) {
      ref.read(transactionsCategoryFilterProvider.notifier).state = id;
    }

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
                    onChanged: (value) {
                      SessionViewState.transactionsSearch = value;
                      setState(() => _query = value.trim().toLowerCase());
                    },
                    decoration: const InputDecoration(
                      hintText: 'Search transactions...',
                      prefixIcon: Icon(Icons.search, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
              if (selectedCategoryId != null) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => setCategoryFilter(null),
                  icon: const Icon(Icons.filter_alt_off, size: 18),
                  label: const Text('Clear category'),
                ),
              ],
              if (_selectedAccountId != null) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => setState(() => _selectedAccountId = null),
                  icon: const Icon(Icons.filter_alt_off, size: 18),
                  label: const Text('Clear account'),
                ),
              ],
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (context) => const AddActualTransactionDialog(),
                  );
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Transaction'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
          child: Row(
            children: [
              Expanded(
                child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _IconFilterChip(
                    tooltip: 'All types',
                    icon: Icons.filter_alt_off_rounded,
                    selected: _typeFilter == null,
                    onTap: () => setState(() {
                      _typeFilter = null;
                      _savingsFilter = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _IconFilterChip(
                    tooltip: 'Income',
                    icon: Icons.arrow_upward_rounded,
                    selected: _typeFilter == TransactionType.income,
                    iconColor: colors.successColor,
                    onTap: () => setState(() {
                      _typeFilter = TransactionType.income;
                      _savingsFilter = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _IconFilterChip(
                    tooltip: 'Expense',
                    icon: Icons.arrow_downward_rounded,
                    selected:
                        _typeFilter == TransactionType.expense &&
                        !_savingsFilter,
                    iconColor: colors.dangerColor,
                    onTap: () => setState(() {
                      _typeFilter = TransactionType.expense;
                      _savingsFilter = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _IconFilterChip(
                    tooltip: 'Transfer',
                    icon: Icons.swap_horiz_rounded,
                    selected: _typeFilter == TransactionType.transfer,
                    onTap: () => setState(() {
                      _typeFilter = TransactionType.transfer;
                      _savingsFilter = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _IconFilterChip(
                    tooltip: 'Savings',
                    icon: Icons.savings_outlined,
                    selected: _savingsFilter,
                    iconColor: colors.compliment3,
                    onTap: () => setState(() {
                      _savingsFilter = !_savingsFilter;
                      _typeFilter = null;
                    }),
                  ),
                ],
              ),
            ),
                ),
              ),
              const SizedBox(width: 12),
              _ViewModeToggle(
                byMonth: _byMonth,
                onChanged: (v) => setState(() => _byMonth = v),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 12),
          child: accountsAsync.when(
            data: (accounts) {
              if (accounts.isEmpty) return const SizedBox.shrink();
              return Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _IconFilterChip(
                        tooltip: 'All accounts',
                        icon: Icons.filter_alt_off_rounded,
                        selected: _selectedAccountId == null,
                        onTap: () => setState(() => _selectedAccountId = null),
                      ),
                      const SizedBox(width: 8),
                      for (final a in accounts) ...[
                        _IconFilterChip(
                          tooltip: a.name,
                          icon: AccountIcons.data(a.iconKey),
                          selected: _selectedAccountId == a.id,
                          iconColor: AccountIcons.colorFor(a.type),
                          onTap: () => setState(() {
                            _selectedAccountId = _selectedAccountId == a.id
                                ? null
                                : a.id;
                          }),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
          ),
        ),
        if (_byMonth) ...[
          _MonthPickerBar(
            month: _month,
            onChanged: (m) => setState(() => _month = m),
          ),
        ] else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 90,
                  child: Text(
                    'Date',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Description',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                SizedBox(width: 6),
                SizedBox(
                  width: 110,
                  child: Text(
                    'Account',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: Text(
                    'Category',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                SizedBox(width: 40),
              ],
            ),
          ),
        ),
        if (!_byMonth) const SizedBox(height: 8),
        Expanded(
          child: transactionsAsync.when(
            data: (transactions) {
              final rows = _buildRows(transactions, accountNames);

              var filtered = rows;
              if (_query.isNotEmpty) {
                filtered = filtered
                    .where((r) => r.searchText.contains(_query))
                    .toList();
              }
              if (selectedCategoryId != null) {
                filtered = filtered
                    .where(
                      (r) =>
                          !r.isTransfer && r.categoryId == selectedCategoryId,
                    )
                    .toList();
              }
              if (_selectedAccountId != null) {
                filtered = filtered.where((r) {
                  if (r.isTransfer) {
                    return r.fromAccountId == _selectedAccountId ||
                        r.toAccountId == _selectedAccountId;
                  }
                  return r.accountId == _selectedAccountId;
                }).toList();
              }
              if (_savingsFilter) {
                filtered = filtered
                    .where(
                      (r) =>
                          !r.isTransfer &&
                          categoryIsSavings[r.categoryId] == true,
                    )
                    .toList();
              } else if (_typeFilter == TransactionType.expense) {
                filtered = filtered
                    .where(
                      (r) =>
                          r.type == TransactionType.expense &&
                          categoryIsSavings[r.categoryId] != true,
                    )
                    .toList();
              } else if (_typeFilter != null) {
                filtered = filtered
                    .where((r) => r.type == _typeFilter)
                    .toList();
              }

              if (_byMonth) {
                final monthHasAny = rows.any(
                  (r) =>
                      r.date.year == _month.year &&
                      r.date.month == _month.month,
                );
                return _buildMonthView(
                  filtered: filtered,
                  monthHasAny: monthHasAny,
                  categoryNames: categoryNames,
                  categoryIsSavings: categoryIsSavings,
                  selectedCategoryId: selectedCategoryId,
                  setCategoryFilter: setCategoryFilter,
                );
              }

              final noFilters =
                  _query.isEmpty &&
                  selectedCategoryId == null &&
                  _selectedAccountId == null &&
                  _typeFilter == null &&
                  !_savingsFilter;
              if (filtered.isEmpty) {
                return Center(
                  child: Text(
                    noFilters ? 'No actual transactions yet' : 'No matches',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final row = filtered[index];
                  return _TransactionRowCard(
                    row: row,
                    categoryName: row.isTransfer
                        ? 'Transfer'
                        : (categoryNames[row.categoryId] ?? 'Unknown'),
                    isSavings: categoryIsSavings[row.categoryId] == true,
                    selectedCategoryId: selectedCategoryId,
                    selectedAccountId: _selectedAccountId,
                    onCategoryTap: (id) {
                      setCategoryFilter(selectedCategoryId == id ? null : id);
                    },
                    onAccountTap: (id) {
                      if (id == null) return;
                      setState(() {
                        _selectedAccountId = _selectedAccountId == id
                            ? null
                            : id;
                      });
                    },
                    onTransferTap: () {
                      setState(() {
                        _savingsFilter = false;
                        _typeFilter = _typeFilter == TransactionType.transfer
                            ? null
                            : TransactionType.transfer;
                      });
                      setCategoryFilter(null);
                    },
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(child: Text('Error: $err')),
          ),
        ),
      ],
    );
  }

  List<_ListRow> _buildRows(
    List<ActualTransaction> transactions,
    Map<String, String> accountNames,
  ) {
    final rows = <_ListRow>[];
    final seenPairs = <String>{};

    for (final t in transactions) {
      if (t.type == TransactionType.transfer && t.transferPairId != null) {
        final pairId = t.transferPairId!;
        if (seenPairs.contains(pairId)) continue;
        seenPairs.add(pairId);

        final legs = transactions
            .where((x) => x.transferPairId == pairId)
            .toList();
        ActualTransaction? fromLeg;
        ActualTransaction? toLeg;
        for (final leg in legs) {
          if (leg.amount < 0) {
            fromLeg = leg;
          } else if (leg.amount > 0) {
            toLeg = leg;
          }
        }

        if (fromLeg == null || toLeg == null) {
          final only = fromLeg ?? toLeg ?? t;
          final name = accountNames[only.accountId] ?? 'Account';
          rows.add(
            _ListRow(
              isTransfer: true,
              type: TransactionType.transfer,
              date: only.date,
              description: '$name  →  ?',
              accountLabel: name,
              accountId: only.accountId,
              fromAccountId: only.accountId,
              toAccountId: null,
              searchText: only.name.toLowerCase(),
              categoryId: only.categoryId,
              amount: only.amount.abs(),
              primary: only,
              pairId: pairId,
            ),
          );
          continue;
        }

        final fromName = accountNames[fromLeg.accountId] ?? 'Account';
        final toName = accountNames[toLeg.accountId] ?? 'Account';

        rows.add(
          _ListRow(
            isTransfer: true,
            type: TransactionType.transfer,
            date: fromLeg.date,
            description: '$fromName  →  $toName',
            accountLabel: '—',
            accountId: null,
            fromAccountId: fromLeg.accountId,
            toAccountId: toLeg.accountId,
            searchText: '$fromName $toName transfer'.toLowerCase(),
            categoryId: fromLeg.categoryId,
            amount: fromLeg.amount.abs(),
            primary: fromLeg,
            pairId: pairId,
          ),
        );
      } else if (t.type != TransactionType.transfer) {
        rows.add(
          _ListRow(
            isTransfer: false,
            type: t.type,
            date: t.date,
            description: t.name,
            accountLabel: accountNames[t.accountId] ?? '—',
            accountId: t.accountId,
            fromAccountId: null,
            toAccountId: null,
            searchText: t.name.toLowerCase(),
            categoryId: t.categoryId,
            amount: t.amount,
            primary: t,
            pairId: null,
          ),
        );
      }
    }

    rows.sort((a, b) => b.date.compareTo(a.date));
    return rows;
  }

  Widget _buildMonthView({
    required List<_ListRow> filtered,
    required bool monthHasAny,
    required Map<String, String> categoryNames,
    required Map<String, bool> categoryIsSavings,
    required String? selectedCategoryId,
    required void Function(String?) setCategoryFilter,
  }) {
    final colors = AppColors.of(context);
    final monthLabel = '${_monthNames[_month.month - 1]} ${_month.year}';

    final inMonth = filtered
        .where(
          (r) => r.date.year == _month.year && r.date.month == _month.month,
        )
        .toList();

    // Totals for the rows shown. Transfers are left out of the totals.
    double income = 0;
    double expenses = 0;
    double savings = 0;
    for (final r in inMonth) {
      if (r.isTransfer) continue;
      if (r.type == TransactionType.income) {
        income += r.amount;
      } else if (categoryIsSavings[r.categoryId] == true) {
        savings += r.amount;
      } else {
        expenses += r.amount;
      }
    }
    final net = income - expenses - savings;

    final Widget body;
    if (inMonth.isEmpty) {
      body = Center(
        child: Text(
          monthHasAny ? 'No matches' : 'No transactions in $monthLabel',
          style: TextStyle(color: colors.textSecondary),
        ),
      );
    } else {
      // Newest first, keeping the existing order within each day.
      body = ListView.builder(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 32),
        itemCount: inMonth.length,
        itemBuilder: (context, index) {
          final row = inMonth[index];
          return _CompactTransactionRow(
            row: row,
            categoryName: row.isTransfer
                ? 'Transfer'
                : (categoryNames[row.categoryId] ?? 'Unknown'),
            isSavings: categoryIsSavings[row.categoryId] == true,
            selectedCategoryId: selectedCategoryId,
            selectedAccountId: _selectedAccountId,
            onCategoryTap: (id) {
              setCategoryFilter(selectedCategoryId == id ? null : id);
            },
            onAccountTap: (id) {
              if (id == null) return;
              setState(() {
                _selectedAccountId = _selectedAccountId == id ? null : id;
              });
            },
            onTransferTap: () {
              setState(() {
                _savingsFilter = false;
                _typeFilter = _typeFilter == TransactionType.transfer
                    ? null
                    : TransactionType.transfer;
              });
              setCategoryFilter(null);
            },
          );
        },
      );
    }

    return Column(
      children: [
        _MonthSummaryStrip(
          income: income,
          expenses: expenses,
          savings: savings,
          net: net,
          count: inMonth.length,
        ),
        if (inMonth.isNotEmpty) const _CompactHeader(),
        const SizedBox(height: 4),
        Expanded(child: body),
      ],
    );
  }
}

class _ListRow {
  final bool isTransfer;
  final TransactionType type;
  final DateTime date;
  final String description;
  final String accountLabel;
  final String? accountId;
  final String? fromAccountId;
  final String? toAccountId;
  final String searchText;
  final String categoryId;
  final double amount;
  final ActualTransaction primary;
  final String? pairId;

  _ListRow({
    required this.isTransfer,
    required this.type,
    required this.date,
    required this.description,
    required this.accountLabel,
    required this.accountId,
    required this.fromAccountId,
    required this.toAccountId,
    required this.searchText,
    required this.categoryId,
    required this.amount,
    required this.primary,
    required this.pairId,
  });
}

class _IconFilterChip extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;

  const _IconFilterChip({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? colors.primary.withValues(alpha: 0.25)
                : colors.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Icon(
            icon,
            size: 20,
            color:
                iconColor ?? (selected ? colors.primary : colors.textSecondary),
          ),
        ),
      ),
    );
  }
}

class _TransactionRowCard extends ConsumerWidget {
  final _ListRow row;
  final String categoryName;
  final String? selectedCategoryId;
  final String? selectedAccountId;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<String?> onAccountTap;
  final VoidCallback onTransferTap;
  final bool isSavings;

  const _TransactionRowCard({
    required this.row,
    required this.categoryName,
    required this.isSavings,
    required this.selectedCategoryId,
    required this.selectedAccountId,
    required this.onCategoryTap,
    required this.onAccountTap,
    required this.onTransferTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final isIncome = row.type == TransactionType.income;
    final isTransfer = row.isTransfer;
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final dimmedByCategory =
        !isTransfer &&
        selectedCategoryId != null &&
        selectedCategoryId != row.categoryId;
    final dimmedByAccount =
        selectedAccountId != null &&
        (isTransfer
            ? row.fromAccountId != selectedAccountId &&
                  row.toAccountId != selectedAccountId
            : row.accountId != selectedAccountId);
    final dimmed = dimmedByCategory || dimmedByAccount;

    final dateStr =
        '${row.date.year}-${row.date.month.toString().padLeft(2, '0')}-${row.date.day.toString().padLeft(2, '0')}';

    final String amountText;
    final Color amountColor;
    if (isTransfer) {
      amountText = money(row.amount);
      amountColor = colors.textPrimary;
    } else if (isIncome) {
      amountText = '+${money(row.amount)}';
      amountColor = colors.successColor;
    } else {
      amountText = money(-row.amount);
      amountColor = colors.dangerColor;
    }

    final accountSelected =
        !isTransfer &&
        row.accountId != null &&
        selectedAccountId == row.accountId;

    return Opacity(
      opacity: dimmed ? 0.35 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 90,
              child: Text(
                dateStr,
                style: TextStyle(fontSize: 13, color: colors.textSecondary),
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row.description,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (row.primary.notes != null &&
                      row.primary.notes!.trim().isNotEmpty)
                    Tooltip(
                      message: row.primary.notes!,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(
                          Icons.notes_rounded,
                          size: 16,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 110,
              child: isTransfer
                  ? Text(
                      row.accountLabel,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    )
                  : InkWell(
                      onTap: () => onAccountTap(row.accountId),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 4,
                        ),
                        child: Text(
                          row.accountLabel,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: accountSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: colors.cyan,
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 110,
              child: isTransfer
                  ? InkWell(
                      onTap: onTransferTap,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 4,
                        ),
                        child: Text(
                          'Transfer',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                row.type == TransactionType.transfer &&
                                    selectedCategoryId == null
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : InkWell(
                      onTap: () => onCategoryTap(row.categoryId),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: [
                            if (isSavings) ...[
                              Container(
                                width: 16,
                                height: 16,
                                alignment: Alignment.center,
                                margin: const EdgeInsets.only(right: 4),
                                decoration: BoxDecoration(
                                  color: colors.compliment3.withValues(
                                    alpha: 0.15,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  'S',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: colors.compliment3,
                                  ),
                                ),
                              ),
                            ],
                            Flexible(
                              child: Text(
                                categoryName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight:
                                      selectedCategoryId == row.categoryId
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),

            SizedBox(
              width: 110,
              child: Text(
                amountText,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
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
                final notifier = ref.read(actualTransactionsProvider.notifier);

                if (value == 'edit') {
                  showDialog(
                    context: context,
                    builder: (context) =>
                        AddActualTransactionDialog(existing: row.primary),
                  );
                }

                if (value == 'copy') {
                  showDialog(
                    context: context,
                    builder: (context) =>
                        AddActualTransactionDialog(copyFrom: row.primary),
                  );
                }

                if (value == 'delete') {
                  final label = isTransfer ? 'Transfer' : row.description;
                  final deleted = await notifier.delete(row.primary.id);

                  if (!context.mounted) return;
                  showUndoSnackBar(
                    context,
                    message: '"$label" deleted',
                    onUndo: () async {
                      await notifier.restoreMany(deleted);
                    },
                  );
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                const PopupMenuItem(value: 'copy', child: Text('Copy')),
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

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const _monthShortNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "All / By month" switch at the right end of the type filter row.
class _ViewModeToggle extends StatelessWidget {
  final bool byMonth;
  final ValueChanged<bool> onChanged;

  const _ViewModeToggle({required this.byMonth, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    Widget option(String label, bool value, String tooltip) {
      final selected = byMonth == value;
      return Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? colors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : colors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          option('All', false, 'All transactions'),
          option('By month', true, 'One month at a time, compact'),
        ],
      ),
    );
  }
}

/// Prev / next month arrows with a "December 2026" label.
class _MonthPickerBar extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;

  const _MonthPickerBar({required this.month, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          SizedBox(
            width: 150,
            child: Text(
              '${_monthNames[month.month - 1]} ${month.year}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: () => onChanged(DateTime(month.year, month.month + 1)),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// Income, Expenses, Savings, Net and count for the rows shown in the month.
class _MonthSummaryStrip extends ConsumerWidget {
  final double income;
  final double expenses;
  final double savings;
  final double net;
  final int count;

  const _MonthSummaryStrip({
    required this.income,
    required this.expenses,
    required this.savings,
    required this.net,
    required this.count,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    Widget item(String label, String value, Color? color) {
      return Padding(
        padding: const EdgeInsets.only(right: 24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
            const SizedBox(width: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color ?? colors.textPrimary,
              ),
            ),
          ],
        ),
      );
    }

    String plain(double v) => v.abs() < 0.005 ? '—' : money(v);
    Color? plainColor(double v) =>
        v.abs() < 0.005 ? colors.textSecondary : null;

    final netZero = net.abs() < 0.005;
    final netText = netZero ? '—' : '${net > 0 ? '+' : '−'}${money(net.abs())}';
    final netColor = netZero
        ? colors.textSecondary
        : (net > 0 ? colors.successColor : colors.dangerColor);

    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.border),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              item('Income', plain(income), plainColor(income)),
              item('Expenses', plain(expenses), plainColor(expenses)),
              item('Savings', plain(savings), plainColor(savings)),
              item('Net', netText, netColor),
              Text(
                '$count ${count == 1 ? 'transaction' : 'transactions'}',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactHeader extends StatelessWidget {
  const _CompactHeader();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontWeight: FontWeight.w600, fontSize: 12);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(
          children: [
            SizedBox(width: 60, child: Text('Date', style: style)),
            Expanded(child: Text('Description', style: style)),
            SizedBox(width: 6),
            SizedBox(width: 110, child: Text('Account', style: style)),
            SizedBox(width: 12),
            SizedBox(width: 110, child: Text('Category', style: style)),
            SizedBox(
              width: 110,
              child: Text('Amount', textAlign: TextAlign.right, style: style),
            ),
            SizedBox(width: 40),
          ],
        ),
      ),
    );
  }
}

/// Single-line row for the By month view. Same taps and ⋮ menu as the
/// normal row card.
class _CompactTransactionRow extends ConsumerWidget {
  final _ListRow row;
  final String categoryName;
  final String? selectedCategoryId;
  final String? selectedAccountId;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<String?> onAccountTap;
  final VoidCallback onTransferTap;
  final bool isSavings;

  const _CompactTransactionRow({
    required this.row,
    required this.categoryName,
    required this.isSavings,
    required this.selectedCategoryId,
    required this.selectedAccountId,
    required this.onCategoryTap,
    required this.onAccountTap,
    required this.onTransferTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final isIncome = row.type == TransactionType.income;
    final isTransfer = row.isTransfer;
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final dimmedByCategory =
        !isTransfer &&
        selectedCategoryId != null &&
        selectedCategoryId != row.categoryId;
    final dimmedByAccount =
        selectedAccountId != null &&
        (isTransfer
            ? row.fromAccountId != selectedAccountId &&
                  row.toAccountId != selectedAccountId
            : row.accountId != selectedAccountId);
    final dimmed = dimmedByCategory || dimmedByAccount;

    final String amountText;
    final Color amountColor;
    if (isTransfer) {
      amountText = money(row.amount);
      amountColor = colors.textPrimary;
    } else if (isIncome) {
      amountText = '+${money(row.amount)}';
      amountColor = colors.successColor;
    } else {
      amountText = money(-row.amount);
      amountColor = colors.dangerColor;
    }

    final accountSelected =
        !isTransfer &&
        row.accountId != null &&
        selectedAccountId == row.accountId;

    return Opacity(
      opacity: dimmed ? 0.35 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 60,
              child: Text(
                '${_monthShortNames[row.date.month - 1]} ${row.date.day}',
                maxLines: 1,
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      row.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (row.primary.notes != null &&
                      row.primary.notes!.trim().isNotEmpty)
                    Tooltip(
                      message: row.primary.notes!,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(
                          Icons.notes_rounded,
                          size: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 110,
              child: isTransfer
                  ? Text(
                      row.accountLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    )
                  : InkWell(
                      onTap: () => onAccountTap(row.accountId),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 3,
                          horizontal: 4,
                        ),
                        child: Text(
                          row.accountLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: accountSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: colors.cyan,
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 110,
              child: isTransfer
                  ? InkWell(
                      onTap: onTransferTap,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 3,
                          horizontal: 4,
                        ),
                        child: Text(
                          'Transfer',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                row.type == TransactionType.transfer &&
                                    selectedCategoryId == null
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : InkWell(
                      onTap: () => onCategoryTap(row.categoryId),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 3,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: [
                            if (isSavings) ...[
                              Container(
                                width: 16,
                                height: 16,
                                alignment: Alignment.center,
                                margin: const EdgeInsets.only(right: 4),
                                decoration: BoxDecoration(
                                  color: colors.compliment3.withValues(
                                    alpha: 0.15,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  'S',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    color: colors.compliment3,
                                  ),
                                ),
                              ),
                            ],
                            Flexible(
                              child: Text(
                                categoryName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      selectedCategoryId == row.categoryId
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                amountText,
                maxLines: 1,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 32,
              height: 30,
              child: PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 18,
                tooltip: 'Actions',
                icon: Icon(
                  Icons.more_vert,
                  size: 18,
                  color: colors.textSecondary,
                ),
                onSelected: (value) async {
                  final notifier = ref.read(
                    actualTransactionsProvider.notifier,
                  );

                  if (value == 'edit') {
                    showDialog(
                      context: context,
                      builder: (context) =>
                          AddActualTransactionDialog(existing: row.primary),
                    );
                  }

                  if (value == 'copy') {
                    showDialog(
                      context: context,
                      builder: (context) =>
                          AddActualTransactionDialog(copyFrom: row.primary),
                    );
                  }

                  if (value == 'delete') {
                    final label = isTransfer ? 'Transfer' : row.description;
                    final deleted = await notifier.delete(row.primary.id);

                    if (!context.mounted) return;
                    showUndoSnackBar(
                      context,
                      message: '"$label" deleted',
                      onUndo: () async {
                        await notifier.restoreMany(deleted);
                      },
                    );
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  const PopupMenuItem(value: 'copy', child: Text('Copy')),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
