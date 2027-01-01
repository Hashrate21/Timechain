import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/category_color.dart';
import '../../data/repositories/category_budget_repository.dart';
import '../../domain/entities/category.dart';
import '../providers/app_providers.dart';
import '../session_view_state.dart';
import '../../core/utils/category_color_options.dart';

class AddCategoryDialog extends ConsumerStatefulWidget {
  final Category? existing;
  final bool?
  forceIsIncome; // true = income, false = expense, null = user picks

  /// Month the "Budget applies to" selector starts on. When null (opened
  /// from a screen with no Categories month), it starts on the current month.
  final DateTime? initialMonth;

  const AddCategoryDialog({
    super.key,
    this.existing,
    this.forceIsIncome,
    this.initialMonth,
  });

  @override
  ConsumerState<AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends ConsumerState<AddCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _budgetController = TextEditingController();

  CategoryKind _kind = CategoryKind.expense;
  String _color = '#3B82F6';
  late DateTime _budgetMonth; // first of month

  bool get isEditing => widget.existing != null;
  bool get _isIncome => _kind == CategoryKind.income;
  bool get _isSavings => _kind == CategoryKind.savings;
  bool get _showBudget => !_isIncome;

  static const _monthNames = [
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

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMonth ?? SessionViewState.focusMonth;
    _budgetMonth = DateTime(initial.year, initial.month);

    if (isEditing) {
      final c = widget.existing!;
      _nameController.text = c.name;
      _kind = c.kind;
      _color = c.color;
      _loadBudget(c.id);
    }
    if (widget.forceIsIncome != null) {
      _kind = widget.forceIsIncome!
          ? CategoryKind.income
          : CategoryKind.expense;
    }
  }

  String get _yearMonth => CategoryBudgetRepository.yearMonthKey(_budgetMonth);

  String _kindLabel(CategoryKind k) => switch (k) {
    CategoryKind.income => 'Income',
    CategoryKind.expense => 'Expense',
    CategoryKind.savings => 'Savings',
    CategoryKind.transfer => 'Transfer',
  };

  Future<void> _loadBudget(String categoryId) async {
    try {
      final repo = ref.read(categoryBudgetRepositoryProvider);
      final amount = await repo.getBudget(categoryId, yearMonth: _yearMonth);
      if (!mounted) return;
      _budgetController.text = amount != null ? amount.toStringAsFixed(2) : '';
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Dialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEditing ? 'Edit Category' : 'Add Category',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _nameController,
                    decoration: _inputDecoration('Category Name', colors),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                  const SizedBox(height: 16),
                  if (widget.forceIsIncome == null) ...[
                    DropdownButtonFormField<CategoryKind>(
                      initialValue: _kind,
                      decoration: _inputDecoration('Type', colors),
                      items: const [
                        DropdownMenuItem(
                          value: CategoryKind.expense,
                          child: Text('Expense'),
                        ),
                        DropdownMenuItem(
                          value: CategoryKind.income,
                          child: Text('Income'),
                        ),
                        DropdownMenuItem(
                          value: CategoryKind.savings,
                          child: Text('Savings'),
                        ),
                      ],
                      onChanged: widget.existing?.isTransfer == true
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _kind = value);
                              }
                            },
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    Text(
                      'Type: ${_kindLabel(_kind)}',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_showBudget) ...[
                    Text(
                      'Budget applies to',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Previous month',
                          onPressed: () {
                            setState(() {
                              _budgetMonth = DateTime(
                                _budgetMonth.year,
                                _budgetMonth.month - 1,
                              );
                            });
                            if (isEditing) {
                              _loadBudget(widget.existing!.id);
                            } else {
                              _budgetController.clear();
                            }
                          },
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Expanded(
                          child: Text(
                            '${_monthNames[_budgetMonth.month - 1]} ${_budgetMonth.year}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next month',
                          onPressed: () {
                            setState(() {
                              _budgetMonth = DateTime(
                                _budgetMonth.year,
                                _budgetMonth.month + 1,
                              );
                            });
                            if (isEditing) {
                              _loadBudget(widget.existing!.id);
                            } else {
                              _budgetController.clear();
                            }
                          },
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _budgetController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: _inputDecoration(
                        _isSavings
                            ? 'Monthly funding (optional)'
                            : 'Monthly Budget (optional)',
                        colors,
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        if (double.tryParse(v) == null) {
                          return 'Enter a valid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Only applies to ${_monthNames[_budgetMonth.month - 1]} ${_budgetMonth.year}. '
                      'You can set next month early without changing this month.',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  const Text(
                    'Color',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final c in CategoryColorOptions.solids)
                        _colorDot(c, colors),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Gradients',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final c in CategoryColorOptions.gradients)
                        _colorDot(c, colors),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(isEditing ? 'Update' : 'Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _colorDot(String value, AppColors colors) {
    final selected = _color == value;
    final parsed = CategoryColor.parse(value, fallback: colors.primary);

    return GestureDetector(
      onTap: () => setState(() => _color = value),
      child: Container(
        width: 32,
        height: 32,
        decoration: parsed.decoration().copyWith(
          border: selected ? Border.all(color: Colors.white, width: 3) : null,
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: parsed.start.withValues(alpha: 0.45),
                    blurRadius: 6,
                  ),
                ]
              : null,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, AppColors colors) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: colors.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.border),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final categoryRepo = ref.read(categoryRepositoryProvider);
    final budgetRepo = ref.read(categoryBudgetRepositoryProvider);
    final ym = _yearMonth;

    String categoryId;

    if (isEditing) {
      categoryId = widget.existing!.id;
      final updated = Category(
        id: categoryId,
        name: _nameController.text.trim(),
        color: _color,
        icon: widget.existing!.icon,
        isIncome: _kind == CategoryKind.income,
        isTransfer: widget.existing!.isTransfer,
        isSavings:
            _kind == CategoryKind.savings && !widget.existing!.isTransfer,
        sortOrder: widget.existing!.sortOrder,
        createdAt: widget.existing!.createdAt,
      );
      await categoryRepo.update(updated);
    } else {
      final newCategory = await categoryRepo.create(
        name: _nameController.text.trim(),
        color: _color,
        isIncome: _kind == CategoryKind.income,
        isSavings: _kind == CategoryKind.savings,
      );
      categoryId = newCategory.id;
    }

    final budgetText = _budgetController.text.trim();
    if (_showBudget && budgetText.isNotEmpty) {
      final amount = double.parse(budgetText);
      await budgetRepo.setBudget(
        categoryId: categoryId,
        amount: amount,
        yearMonth: ym,
      );
    } else if (_showBudget) {
      await budgetRepo.clearBudget(categoryId, yearMonth: ym);
    }

    ref.invalidate(categoriesProvider);
    ref.invalidate(categoryBudgetsProvider(ym));
    ref.invalidate(currentMonthCategoryBudgetsProvider);

    if (mounted) Navigator.pop(context, categoryId);
  }
}
