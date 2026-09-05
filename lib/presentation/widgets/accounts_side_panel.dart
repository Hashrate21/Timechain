import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money_format.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';

class AccountsSidePanel extends ConsumerWidget {
  const AccountsSidePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    String money(double v) => formatMoneyFromSettings(v, settings);

    final accountsAsync = ref.watch(accountsProvider);
    final balancesAsync = ref.watch(accountBalancesProvider);
    final txAsync = ref.watch(actualTransactionsProvider);
    final range = ref.watch(accountsChartRangeProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 28, 24, 16),
      child: accountsAsync.when(
        data: (accounts) {
          return balancesAsync.when(
            data: (balances) {
              return txAsync.when(
                data: (transactions) {
                  final tracked = accounts
                      .where((a) => !a.isUntracked && a.isActive)
                      .toList();

                  double net = 0;
                  double assets = 0;
                  double liabilities = 0;
                  for (final a in tracked) {
                    final b = balances[a.id] ?? a.startingBalance;
                    if (a.type == AccountType.asset) {
                      assets += b;
                      net += b;
                    } else if (a.type == AccountType.liability) {
                      liabilities += b.abs();
                      net += b;
                    }
                  }

                  final bounds = _rangeBounds(range);
                  final movers = <_Mover>[];
                  double rangeDeltaTotal = 0;

                  for (final a in tracked) {
                    final delta = _deltaForAccount(
                      account: a,
                      transactions: transactions,
                      rangeStart: bounds.$1,
                      rangeEnd: bounds.$2,
                    );
                    rangeDeltaTotal += delta;
                    movers.add(_Mover(name: a.name, delta: delta));
                  }
                  movers.sort((a, b) => b.delta.abs().compareTo(a.delta.abs()));
                  final top3 = movers.take(3).toList();

                  final totalAL = assets + liabilities;
                  final assetFrac = totalAL > 0
                      ? (assets / totalAL).clamp(0.0, 1.0)
                      : 0.0;

                  final rangeLabel = switch (range) {
                    AccountsChartRange.d30 => '30d',
                    AccountsChartRange.d90 => '90d',
                    AccountsChartRange.ytd => 'YTD',
                    AccountsChartRange.all => 'All',
                  };

                  final externals = accounts
                      .where((a) => a.isUntracked && a.isActive)
                      .toList();

                  final externalNets = <_Mover>[];
                  for (final a in externals) {
                    final n = _netTransfersForAccount(
                      accountId: a.id,
                      transactions: transactions,
                      rangeStart: bounds.$1,
                      rangeEnd: bounds.$2,
                    );
                    externalNets.add(_Mover(name: a.name, delta: n));
                  }
                  externalNets.sort((a, b) => b.delta.compareTo(a.delta));
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Net worth',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                            color: colors.siderail,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          money(_snap0(net)),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: _signedColor(colors, net),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: colors.border),
                        const SizedBox(height: 14),
                        Text(
                          'Breakdown',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.siderail,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _kv(
                          colors,
                          'Assets',
                          money(_snap0(assets)),
                          _signedColor(colors, assets),
                        ),
                        const SizedBox(height: 8),
                        _kv(
                          colors,
                          'Liabilities',
                          money(_snap0(liabilities)),
                          liabilities.abs() < 0.005
                              ? colors.textPrimary
                              : colors.dangerColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Allocation',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: colors.siderail,
                          ),
                        ),
                        const SizedBox(height: 1),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 10,
                            child: totalAL <= 0
                                ? ColoredBox(
                                    color: colors.border.withValues(alpha: 0.4),
                                  )
                                : Row(
                                    children: [
                                      if (assetFrac > 0)
                                        Expanded(
                                          flex: (assetFrac * 1000)
                                              .round()
                                              .clamp(1, 1000),
                                          child: ColoredBox(
                                            color: colors.successColor,
                                          ),
                                        ),
                                      if (assetFrac < 1)
                                        Expanded(
                                          flex: ((1 - assetFrac) * 1000)
                                              .round()
                                              .clamp(1, 1000),
                                          child: ColoredBox(
                                            color: colors.dangerColor
                                                .withValues(alpha: 0.85),
                                          ),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          totalAL <= 0
                              ? '—'
                              : 'Assets ${(assetFrac * 100).toStringAsFixed(0)}%  ·  Liabilities ${((1 - assetFrac) * 100).toStringAsFixed(0)}%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: colors.border),
                        const SizedBox(height: 14),
                        Text(
                          'This range ($rangeLabel)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.siderail,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${_snap0(rangeDeltaTotal) > 0 ? '+' : ''}${money(_snap0(rangeDeltaTotal))}',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: _signedColor(colors, rangeDeltaTotal),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: colors.border),
                        const SizedBox(height: 14),
                        Text(
                          'Top movers',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.siderail,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (top3.isEmpty)
                          Text(
                            'No movement',
                            style: TextStyle(
                              fontSize: 15,
                              color: colors.textSecondary,
                            ),
                          )
                        else
                          ...top3.map((m) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      m.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_snap0(m.delta) > 0 ? '+' : ''}${money(_snap0(m.delta))}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: _signedColor(colors, m.delta),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        const SizedBox(height: 16),
                        Divider(height: 1, color: colors.border),
                        const SizedBox(height: 14),
                        Text(
                          'External transfers ($rangeLabel)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.siderail,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Net transferred · not in net worth',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (externalNets.isEmpty)
                          Text(
                            'No external accounts',
                            style: TextStyle(
                              fontSize: 15,
                              color: colors.textSecondary,
                            ),
                          )
                        else
                          ...externalNets.map((m) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      m.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_snap0(m.delta) > 0 ? '+' : ''}${money(_snap0(m.delta))}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: _signedColor(colors, m.delta),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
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

  double _snap0(double v) => v.abs() < 0.005 ? 0.0 : v;

  Color _signedColor(AppColors colors, double v) {
    final n = _snap0(v);
    if (n == 0) return colors.textPrimary;
    return n > 0 ? colors.successColor : colors.dangerColor;
  }

  Widget _kv(AppColors colors, String k, String v, Color vColor) {
    return Row(
      children: [
        Expanded(
          child: Text(
            k,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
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

  (DateTime, DateTime) _rangeBounds(AccountsChartRange r) {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day);
    switch (r) {
      case AccountsChartRange.d30:
        return (end.subtract(const Duration(days: 29)), end);
      case AccountsChartRange.d90:
        return (end.subtract(const Duration(days: 89)), end);
      case AccountsChartRange.ytd:
        return (DateTime(now.year, 1, 1), end);
      case AccountsChartRange.all:
        return (DateTime(2000, 1, 1), end);
    }
  }

  double _deltaForAccount({
    required Account account,
    required List<ActualTransaction> transactions,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    final start = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final end = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);

    final txs = transactions.where((t) => t.accountId == account.id).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    double balance = account.startingBalance;
    for (final t in txs) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(start)) balance = _apply(balance, t);
    }
    final startBal = balance;

    for (final t in txs) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(start) || d.isAfter(end)) continue;
      balance = _apply(balance, t);
    }
    return balance - startBal;
  }

  double _netTransfersForAccount({
    required String accountId,
    required List<ActualTransaction> transactions,
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) {
    final start = DateTime(rangeStart.year, rangeStart.month, rangeStart.day);
    final end = DateTime(rangeEnd.year, rangeEnd.month, rangeEnd.day);

    double net = 0;
    for (final t in transactions) {
      if (t.type != TransactionType.transfer) continue;
      if (t.accountId != accountId) continue;
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(start) || d.isAfter(end)) continue;
      net += t.amount;
    }
    return net;
  }

  double _apply(double balance, ActualTransaction t) {
    switch (t.type) {
      case TransactionType.income:
        return balance + t.amount;
      case TransactionType.expense:
        return balance - t.amount;
      case TransactionType.transfer:
        return balance + t.amount;
    }
  }
}

class _Mover {
  final String name;
  final double delta;
  _Mover({required this.name, required this.delta});
}
