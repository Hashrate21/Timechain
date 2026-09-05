import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/account_icons.dart';
import '../../core/utils/category_color.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/actual_template.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import 'add_actual_transaction_dialog.dart';

class TransactionsSidePanel extends ConsumerWidget {
  const TransactionsSidePanel({super.key});

  static const _maxQuickChips = 14;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final txAsync = ref.watch(actualTransactionsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final accountsAsync = ref.watch(accountsProvider);
    final templatesAsync = ref.watch(actualTemplatesProvider);

    final now = DateTime.now();

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: txAsync.when(
        data: (transactions) {
          return categoriesAsync.when(
            data: (categories) {
              return accountsAsync.when(
                data: (accounts) {
                  return templatesAsync.when(
                    data: (templates) {
                      var income = 0.0;
                      var expense = 0.0;
                      for (final t in transactions) {
                        if (t.date.year != now.year ||
                            t.date.month != now.month) {
                          continue;
                        }
                        if (t.type == TransactionType.income) {
                          income += t.amount;
                        } else if (t.type == TransactionType.expense) {
                          expense += t.amount;
                        }
                      }

                      final net = income - expense;
                      final balances =
                          ref.watch(accountBalancesProvider).valueOrNull ??
                          <String, double>{};

                      final expenseCats =
                          categories
                              .where((c) => !c.isIncome && !c.isTransfer)
                              .toList()
                            ..sort(
                              (a, b) => a.name.toLowerCase().compareTo(
                                b.name.toLowerCase(),
                              ),
                            );

                      final tracked =
                          accounts
                              .where((a) => !a.isUntracked && a.isActive)
                              .toList()
                            ..sort(
                              (a, b) => a.name.toLowerCase().compareTo(
                                b.name.toLowerCase(),
                              ),
                            );

                      final sortedTemplates = [...templates]
                        ..sort(
                          (a, b) => a.name.toLowerCase().compareTo(
                            b.name.toLowerCase(),
                          ),
                        );

                      final quick = sortedTemplates
                          .take(_maxQuickChips)
                          .toList();
                      final overflow = sortedTemplates
                          .skip(_maxQuickChips)
                          .toList();
                      final selectedCategoryId = ref.watch(
                        transactionsCategoryFilterProvider,
                      );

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
                              // —— Quick add ——
                              Text(
                                'Quick add',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                  color: colors.siderail,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (sortedTemplates.isEmpty)
                                Text(
                                  'No templates yet',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.textSecondary,
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final t in quick)
                                      _templateButton(
                                        context: context,
                                        ref: ref,
                                        colors: colors,
                                        label: t.name,
                                        onPressed: () =>
                                            _openFromTemplate(context, ref, t),
                                      ),
                                    if (overflow.isNotEmpty)
                                      PopupMenuButton<ActualTemplate>(
                                        tooltip: 'More templates',
                                        onSelected: (t) =>
                                            _openFromTemplate(context, ref, t),
                                        itemBuilder: (ctx) => [
                                          for (final t in overflow)
                                            PopupMenuItem(
                                              value: t,
                                              child: Text(t.name),
                                            ),
                                        ],
                                        child: Material(
                                          color: colors.primary,
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 10,
                                            ),
                                            child: Text(
                                              'More (${overflow.length})',
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              const SizedBox(height: 16),
                              Divider(height: 1, color: colors.border),
                              const SizedBox(height: 14),

                              // —— This month ——
                              Text(
                                'This month',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                  color: colors.siderail,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _kv(
                                colors,
                                'In',
                                money(income),
                                colors.successColor,
                              ),
                              const SizedBox(height: 8),
                              _kv(
                                colors,
                                'Out',
                                money(expense),
                                colors.dangerColor,
                              ),
                              const SizedBox(height: 8),
                              _kv(
                                colors,
                                'Net',
                                '${net >= 0 ? '+' : ''}${money(net)}',
                                net >= 0
                                    ? colors.successColor
                                    : colors.dangerColor,
                              ),
                              const SizedBox(height: 16),
                              Divider(height: 1, color: colors.border),
                              const SizedBox(height: 14),

                              // —— Categories ——
                              Text(
                                'Categories',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                  color: colors.siderail,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (expenseCats.isEmpty)
                                Text(
                                  'None',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.textSecondary,
                                  ),
                                )
                              else
                                for (final c in expenseCats)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: InkWell(
                                      onTap: () {
                                        final cur = ref.read(
                                          transactionsCategoryFilterProvider,
                                        );
                                        ref
                                            .read(
                                              transactionsCategoryFilterProvider
                                                  .notifier,
                                            )
                                            .state = cur == c.id
                                            ? null
                                            : c.id;
                                      },
                                      borderRadius: BorderRadius.circular(6),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 10,
                                              decoration: CategoryColor.parse(
                                                c.color,
                                                fallback: colors.primary,
                                              ).decoration(),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                c.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight:
                                                      selectedCategoryId == c.id
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color:
                                                      selectedCategoryId == c.id
                                                      ? colors.primary
                                                      : colors.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              const SizedBox(height: 8),
                              Divider(height: 1, color: colors.border),
                              const SizedBox(height: 14),

                              // —— Accounts ——
                              Text(
                                'Accounts',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                  color: colors.siderail,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (tracked.isEmpty)
                                Text(
                                  'None',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.textSecondary,
                                  ),
                                )
                              else
                                for (final a in tracked)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      children: [
                                        Icon(
                                          AccountIcons.data(a.iconKey),
                                          size: 17,
                                          color: AccountIcons.colorFor(a.type),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  a.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Builder(
                                          builder: (context) {
                                            final raw =
                                                balances[a.id] ??
                                                a.startingBalance;
                                            final bal = raw.abs() < 0.005
                                                ? 0.0
                                                : raw;
                                            final color = bal == 0
                                                ? colors.textPrimary
                                                : (bal > 0
                                                      ? colors.successColor
                                                      : colors.dangerColor);
                                            return Text(
                                              money(bal),
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: color,
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('$e')),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('$e')),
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

  Widget _templateButton({
    required BuildContext context,
    required WidgetRef ref,
    required AppColors colors,
    required String label,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  Future<void> _openFromTemplate(
    BuildContext context,
    WidgetRef ref,
    ActualTemplate template,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) =>
          AddActualTransactionDialog(initialTemplateId: template.id),
    );
    ref.invalidate(actualTransactionsProvider);
  }

  Widget _kv(AppColors colors, String k, String v, Color vColor) {
    return Row(
      children: [
        Expanded(
          child: Text(
            k,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: colors.textSecondary,
            ),
          ),
        ),
        Text(
          v,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: vColor,
          ),
        ),
      ],
    );
  }
}
