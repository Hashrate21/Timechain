import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';

class DashboardActualsSidePanel extends ConsumerWidget {
  const DashboardActualsSidePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final categoriesAsync = ref.watch(categoriesProvider);
    final txAsync = ref.watch(actualTransactionsProvider);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final now = DateTime.now();

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: categoriesAsync.when(
        data: (categories) {
          return txAsync.when(
            data: (transactions) {
              final nameById = {for (final c in categories) c.id: c.name};

              // Expense actuals this calendar month, non-transfer categories
              final monthTx = transactions.where((t) {
                if (t.type != TransactionType.expense) return false;
                if (t.date.year != now.year || t.date.month != now.month) {
                  return false;
                }
                return true;
              }).toList();

              final byCat = <String, List<ActualTransaction>>{};
              for (final t in monthTx) {
                byCat.putIfAbsent(t.categoryId, () => []).add(t);
              }

              // Exclude single-txn categories; rank by total spend
              final ranked = <_CatSpend>[];
              for (final entry in byCat.entries) {
                final list = entry.value;
                if (list.length < 2) continue;
                final total = list.fold<double>(0, (s, t) => s + t.amount);
                ranked.add(
                  _CatSpend(
                    categoryId: entry.key,
                    name: nameById[entry.key] ?? 'Unknown',
                    total: total,
                    txns: list,
                  ),
                );
              }
              ranked.sort((a, b) => b.total.compareTo(a.total));
              final top3 = ranked.take(3).toList();

              return Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Top spending',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.15,
                          color: colors.siderail,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'This month',
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (top3.isEmpty)
                        Text(
                          'No multi-transaction categories yet',
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.textSecondary,
                          ),
                        )
                      else
                        for (var i = 0; i < top3.length; i++) ...[
                          if (i > 0) ...[
                            const SizedBox(height: 4),
                            Divider(height: 1, color: colors.border),
                            const SizedBox(height: 14),
                          ],
                          _categoryBlock(colors, money, top3[i]),
                        ],
                    ],
                  ),
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
      ),
    );
  }

  Widget _categoryBlock(
    AppColors colors,
    String Function(double) money,
    _CatSpend cat,
  ) {
    final sorted = [...cat.txns]..sort((a, b) => b.amount.compareTo(a.amount));
    final top = sorted.take(3).toList();
    final rest = sorted.skip(3).toList();
    final restTotal = rest.fold<double>(0, (s, t) => s + t.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          cat.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          '${money(cat.total)} · ${cat.txns.length} txns',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        for (final t in top)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    money(t.amount),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.dangerColor,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    t.name.trim().isEmpty ? '—' : t.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (rest.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    money(restTotal),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    '${rest.length} other transaction${rest.length == 1 ? '' : 's'}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CatSpend {
  final String categoryId;
  final String name;
  final double total;
  final List<ActualTransaction> txns;

  _CatSpend({
    required this.categoryId,
    required this.name,
    required this.total,
    required this.txns,
  });
}
