import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/app_colors.dart';
import '../../data/database/budget_paths.dart';

/// Stable keys for each Analytics tab's saved card order.
class AnalyticsTabKeys {
  AnalyticsTabKeys._();

  static const budget = 'budget';
  static const activity = 'activity';
  static const comparison = 'comparison';
}

/// Stable ids for the Analytics cards that can be shown or hidden.
class AnalyticsCardIds {
  AnalyticsCardIds._();

  // Budget tab
  static const budgetsByCategory = 'budget.budgets_by_category';
  static const budgetPerformance = 'budget.budget_performance';
  static const spentVsBudget = 'budget.spent_vs_budget';
  static const projectedExpenseMix = 'budget.projected_expense_mix';

  // Activity tab
  static const actualSpendingByCategory =
      'activity.actual_spending_by_category';
  static const spendingDetail = 'activity.spending_detail';
  static const descriptionHistory = 'activity.description_history';
  static const netTransfers = 'activity.net_transfers';
  static const netTransferHistory = 'activity.net_transfer_history';
  static const categoryTrends = 'activity.category_trends';
  static const categoryBudgetHistory = 'activity.category_budget_history';

  // Comparison tab
  static const comparisonMonth = 'comparison.projected_actual_targeted';
  static const comparisonHistory = 'comparison.projected_vs_actual';
}

/// Which Analytics cards are hidden and their per-tab order. Stored in a small
/// JSON file in the app's own folder (Documents/BudgetApp), next to the
/// recent-budgets list, so the choice is kept after the app is closed and
/// applies to every budget.
class AnalyticsCardVisibility {
  AnalyticsCardVisibility._();

  static const _fileName = 'analytics_hidden_cards.json';

  /// Hidden card ids. Starts empty (every card visible).
  static final ValueNotifier<Set<String>> hidden = ValueNotifier<Set<String>>(
    <String>{},
  );

  /// Saved card id order per tab key. Missing tabs use their default order.
  static final ValueNotifier<Map<String, List<String>>> orders =
      ValueNotifier<Map<String, List<String>>>(<String, List<String>>{});

  /// Fires whenever either hidden cards or card order changes.
  static final Listenable listenable = Listenable.merge([hidden, orders]);

  static Future<void>? _loading;

  /// Loads the saved hidden cards and orders once per app run.
  static Future<void> ensureLoaded() => _loading ??= _load();

  static Future<File> _file() async {
    final dir = await BudgetPaths.appMetaDir();
    return File(p.join(dir.path, _fileName));
  }

  static Future<void> _load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final raw = jsonDecode(await f.readAsString());
      if (raw is List) {
        // Legacy format: plain list of hidden ids.
        hidden.value = {
          for (final e in raw)
            if (e is String && e.isNotEmpty) e,
        };
        return;
      }
      if (raw is! Map) return;
      final rawHidden = raw['hidden'];
      if (rawHidden is List) {
        hidden.value = {
          for (final e in rawHidden)
            if (e is String && e.isNotEmpty) e,
        };
      }
      final rawOrder = raw['order'];
      if (rawOrder is Map) {
        final parsed = <String, List<String>>{};
        for (final entry in rawOrder.entries) {
          final k = entry.key;
          final v = entry.value;
          if (k is String && v is List) {
            parsed[k] = [
              for (final id in v)
                if (id is String && id.isNotEmpty) id,
            ];
          }
        }
        orders.value = parsed;
      }
    } catch (_) {
      // Unreadable file: keep defaults.
    }
  }

  static bool isVisible(String id) => !hidden.value.contains(id);

  /// Returns [defaultIds] ordered according to the saved order for [tabKey].
  /// Any unknown or newly added ids are appended in their default position.
  static List<String> orderedIds(String tabKey, List<String> defaultIds) {
    final saved = orders.value[tabKey];
    if (saved == null || saved.isEmpty) return List<String>.of(defaultIds);
    final allowed = defaultIds.toSet();
    final seen = <String>{};
    final result = <String>[];
    for (final id in saved) {
      if (allowed.contains(id) && seen.add(id)) {
        result.add(id);
      }
    }
    for (final id in defaultIds) {
      if (seen.add(id)) result.add(id);
    }
    return result;
  }

  /// Orders [options] according to the saved order for [tabKey].
  static List<AnalyticsCardOption> orderedOptions(
    String tabKey,
    List<AnalyticsCardOption> options,
  ) {
    final byId = {for (final o in options) o.id: o};
    final ids = orderedIds(tabKey, [for (final o in options) o.id]);
    return [for (final id in ids) byId[id]!];
  }

  static Future<void> setVisible(String id, bool visible) async {
    final next = {...hidden.value};
    if (visible) {
      next.remove(id);
    } else {
      next.add(id);
    }
    hidden.value = next;
    await _save();
  }

  /// Reorders the currently available [visibleIds] within the tab's full
  /// [allDefaultIds], keeping mode-hidden cards in their existing slots.
  static Future<void> reorder(
    String tabKey,
    List<String> allDefaultIds,
    List<String> visibleIds,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex < 0 || oldIndex >= visibleIds.length) return;
    if (newIndex < 0 || newIndex >= visibleIds.length) return;
    if (oldIndex == newIndex) return;

    final full = orderedIds(tabKey, allDefaultIds);
    final visibleSet = visibleIds.toSet();
    final slots = <int>[
      for (var i = 0; i < full.length; i++)
        if (visibleSet.contains(full[i])) i,
    ];
    final reorderedVisible = List<String>.of(visibleIds);
    final moved = reorderedVisible.removeAt(oldIndex);
    reorderedVisible.insert(newIndex, moved);

    for (var i = 0; i < slots.length && i < reorderedVisible.length; i++) {
      full[slots[i]] = reorderedVisible[i];
    }

    orders.value = {...orders.value, tabKey: full};
    await _save();
  }

  /// Resets the saved card order for [tabKey] back to its default.
  static Future<void> resetOrder(String tabKey) async {
    if (!orders.value.containsKey(tabKey)) return;
    final next = {...orders.value}..remove(tabKey);
    orders.value = next;
    await _save();
  }

  /// Shows every card in [ids] again.
  static Future<void> showAll(Iterable<String> ids) async {
    final next = {...hidden.value}..removeAll(ids);
    hidden.value = next;
    await _save();
  }

  static Future<void> _save() async {
    try {
      final f = await _file();
      final payload = <String, dynamic>{
        'hidden': hidden.value.toList()..sort(),
        'order': orders.value,
      };
      await f.writeAsString(jsonEncode(payload));
    } catch (_) {
      // Could not save: the choice still applies while the app is open.
    }
  }
}

/// One card listed in the Cards checklist.
class AnalyticsCardOption {
  final String id;
  final String label;
  const AnalyticsCardOption(this.id, this.label);
}

/// Small "Cards" button that opens a checklist to show, hide, or reorder cards.
class AnalyticsCardsButton extends StatelessWidget {
  final String tabKey;
  final List<String> allTabCardIds;
  final List<AnalyticsCardOption> options;

  const AnalyticsCardsButton({
    super.key,
    required this.tabKey,
    required this.allTabCardIds,
    required this.options,
  });

  Future<void> _open(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final colors = AppColors.of(ctx);
        return AlertDialog(
          title: const Text('Cards'),
          contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          content: SizedBox(
            width: 340,
            child: ListenableBuilder(
              listenable: AnalyticsCardVisibility.listenable,
              builder: (context, _) {
                final hidden = AnalyticsCardVisibility.hidden.value;
                final ordered = AnalyticsCardVisibility.orderedOptions(
                  tabKey,
                  options,
                );
                final visibleIds = [for (final o in ordered) o.id];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'Tick to show or hide. Drag handles to reorder.',
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ReorderableListView.builder(
                        shrinkWrap: true,
                        buildDefaultDragHandles: false,
                        itemCount: ordered.length,
                        onReorderItem: (oldIndex, newIndex) {
                          AnalyticsCardVisibility.reorder(
                            tabKey,
                            allTabCardIds,
                            visibleIds,
                            oldIndex,
                            newIndex,
                          );
                        },
                        itemBuilder: (context, index) {
                          final o = ordered[index];
                          final visible = !hidden.contains(o.id);
                          return Material(
                            key: ValueKey(o.id),
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => AnalyticsCardVisibility.setVisible(
                                o.id,
                                !visible,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Row(
                                  children: [
                                    Checkbox(
                                      value: visible,
                                      visualDensity: VisualDensity.compact,
                                      onChanged: (v) =>
                                          AnalyticsCardVisibility.setVisible(
                                            o.id,
                                            v ?? true,
                                          ),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        o.label,
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.grab,
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Icon(
                                            Icons.drag_handle_rounded,
                                            size: 20,
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
          actions: [
            TextButton(
              onPressed: () => AnalyticsCardVisibility.resetOrder(tabKey),
              child: const Text('Reset order'),
            ),
            TextButton(
              onPressed: () =>
                  AnalyticsCardVisibility.showAll(options.map((o) => o.id)),
              child: const Text('Show all'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Align(
      alignment: Alignment.centerRight,
      child: Tooltip(
        message: 'Show, hide, or reorder cards on this tab',
        child: TextButton.icon(
          onPressed: () => _open(context),
          icon: const Icon(Icons.tune_rounded, size: 18),
          label: const Text('Cards'),
          style: TextButton.styleFrom(
            foregroundColor: colors.textSecondary,
            visualDensity: VisualDensity.compact,
          ),
        ),
      ),
    );
  }
}

/// Shown when every card on a tab is hidden.
class AnalyticsAllCardsHidden extends StatelessWidget {
  const AnalyticsAllCardsHidden({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Text(
          'All cards are hidden. Use Cards to show them.',
          style: TextStyle(fontSize: 14, color: colors.textSecondary),
        ),
      ),
    );
  }
}

/// Lays out the visible cards of a tab with even gaps, and shows a hint
/// when all of them are hidden.
List<Widget> layoutAnalyticsCards(List<Widget?> cards) {
  final visible = [for (final c in cards) ?c];
  if (visible.isEmpty) return const [AnalyticsAllCardsHidden()];
  return [
    for (var i = 0; i < visible.length; i++) ...[
      if (i > 0) const SizedBox(height: 20),
      visible[i],
    ],
  ];
}

/// Lays out a tab's visible cards in its saved order, with even gaps.
List<Widget> layoutOrderedAnalyticsCards(
  String tabKey,
  List<String> defaultOrder,
  Map<String, Widget> cardsById,
) {
  final ids = AnalyticsCardVisibility.orderedIds(tabKey, defaultOrder);
  return layoutAnalyticsCards([for (final id in ids) cardsById[id]]);
}
