import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/description_utils.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/actual_template.dart';
import '../../domain/entities/actual_transaction.dart';
import '../../domain/entities/projected_transaction.dart';
import '../providers/app_providers.dart';
import 'add_account_dialog.dart';
import 'add_category_dialog.dart';

class AddActualTransactionDialog extends ConsumerStatefulWidget {
  final ActualTransaction? existing;
  final String? initialTemplateId;
  final ActualTransaction? copyFrom; // NEW: for Copy action

  const AddActualTransactionDialog({
    super.key,
    this.existing,
    this.initialTemplateId,
    this.copyFrom,
  });

  @override
  ConsumerState<AddActualTransactionDialog> createState() =>
      _AddActualTransactionDialogState();
}

enum _EntryKind { expense, income, transfer, savings }

class _AddActualTransactionDialogState
    extends ConsumerState<AddActualTransactionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nameFocusNode = FocusNode();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController(); // NEW

  late TransactionType _type;
  late DateTime _date;
  String? _selectedAccountId;
  String? _selectedCategoryId;
  String? _fromAccountId;
  String? _toAccountId;
  String? _editPairId;
  String? _appliedTemplateId;
  bool _isSavingsOutflow = false;

  bool get isEditing => widget.existing != null;
  bool get isTransfer => _type == TransactionType.transfer;

  _EntryKind get _kind {
    if (isTransfer) return _EntryKind.transfer;
    if (_type == TransactionType.income) return _EntryKind.income;
    if (_isSavingsOutflow) return _EntryKind.savings;
    return _EntryKind.expense;
  }

  static const _fieldGap = 16.0;
  static const _labelGap = 6.0;
  static const _arrowGap = 10.0;

  @override
  void initState() {
    super.initState();

    // Prefer existing (edit), then copyFrom, then blank
    final source = widget.existing ?? widget.copyFrom;

    if (source != null) {
      _date = source.date;
      _notesController.text = source.notes ?? '';

      if (source.type == TransactionType.transfer ||
          source.transferPairId != null) {
        _type = TransactionType.transfer;
        _editPairId =
            widget.existing?.transferPairId; // only keep pair id when editing
        _amountController.text = source.amount.abs().toStringAsFixed(2);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _hydrateTransferLegs(source);
        });
      } else {
        _type = source.type;
        _nameController.text = source.name;
        _amountController.text = source.amount.toStringAsFixed(2);
        _selectedAccountId = source.accountId;
        _selectedCategoryId = source.categoryId;
      }
    } else {
      _type = TransactionType.expense;
      _date = DateTime.now();
    }

    final initialId = widget.initialTemplateId;
    if (!isEditing && widget.copyFrom == null && initialId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final templates = ref.read(actualTemplatesProvider).valueOrNull ?? [];
        for (final t in templates) {
          if (t.id == initialId) {
            _applyTemplate(t);
            return;
          }
        }
      });
    }
  }

  void _hydrateTransferLegs(ActualTransaction tx) {
    final all = ref.read(actualTransactionsProvider).valueOrNull ?? [];
    final pairId = tx.transferPairId;
    if (pairId == null) return;

    final legs = all.where((t) => t.transferPairId == pairId).toList();
    ActualTransaction? fromLeg;
    ActualTransaction? toLeg;

    for (final leg in legs) {
      if (leg.amount < 0) {
        fromLeg = leg;
      } else {
        toLeg = leg;
      }
    }

    fromLeg ??= legs.where((l) => l.name.startsWith('Transfer to')).firstOrNull;
    toLeg ??= legs.where((l) => l.name.startsWith('Transfer from')).firstOrNull;

    if (!mounted) return;
    setState(() {
      _fromAccountId = fromLeg?.accountId ?? tx.accountId;
      _toAccountId = toLeg?.accountId;
      final amt = (fromLeg ?? toLeg ?? tx).amount.abs();
      _amountController.text = amt.toStringAsFixed(2);
      _date = (fromLeg ?? tx).date;
      if (isEditing) _editPairId = pairId;
    });
  }

  void _applyTemplate(ActualTemplate t) {
    final cats = ref.read(categoriesProvider).valueOrNull ?? [];
    var savings = false;
    for (final c in cats) {
      if (c.id == t.categoryId) {
        savings = c.isSavings;
        break;
      }
    }
    setState(() {
      _appliedTemplateId = t.id;
      _type = t.type;
      _isSavingsOutflow = t.type == TransactionType.expense && savings;
      _nameController.text = t.description;
      _amountController.text = t.amount.toStringAsFixed(2);
      _selectedAccountId = t.accountId;
      _selectedCategoryId = t.categoryId;
      _fromAccountId = null;
      _toAccountId = null;
      // notes intentionally left alone so user can keep or clear them
    });
  }

  Future<void> _saveAsTemplate() async {
    if (isTransfer) return;
    if (_selectedAccountId == null || _selectedCategoryId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Set account and category first')),
      );
      return;
    }
    final amount = double.tryParse(_amountController.text);
    if (amount == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
      return;
    }
    final desc = _nameController.text.trim();
    if (desc.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a description first')),
      );
      return;
    }

    final labelController = TextEditingController(text: desc);
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Save as template'),
          content: TextField(
            controller: labelController,
            decoration: const InputDecoration(labelText: 'Template name'),
            autofocus: true,
            onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, labelController.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    if (label == null || label.isEmpty) return;

    try {
      await ref
          .read(actualTemplatesProvider.notifier)
          .add(
            name: label,
            description: desc,
            amount: amount,
            type: _type,
            categoryId: _selectedCategoryId!,
            accountId: _selectedAccountId!,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Template "$label" saved')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _updateTemplate() async {
    final id = _appliedTemplateId;
    if (id == null || isTransfer) return;
    if (_selectedAccountId == null || _selectedCategoryId == null) return;
    final amount = double.tryParse(_amountController.text);
    if (amount == null) return;
    final desc = _nameController.text.trim();
    if (desc.isEmpty) return;

    final all = ref.read(actualTemplatesProvider).valueOrNull ?? [];
    ActualTemplate? current;
    for (final t in all) {
      if (t.id == id) current = t;
    }
    if (current == null) return;

    await ref
        .read(actualTemplatesProvider.notifier)
        .updateTemplate(
          ActualTemplate(
            id: current.id,
            name: current.name,
            description: desc,
            amount: amount,
            type: _type,
            categoryId: _selectedCategoryId!,
            accountId: _selectedAccountId!,
            notes: current.notes,
            sortOrder: current.sortOrder,
            createdAt: current.createdAt,
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Template "${current.name}" updated')),
    );
  }

  Future<void> _deleteTemplate() async {
    final id = _appliedTemplateId;
    if (id == null) return;
    await ref.read(actualTemplatesProvider.notifier).remove(id);
    if (!mounted) return;
    setState(() => _appliedTemplateId = null);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Template deleted')));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _accountName(List<Account> accounts, String? id) {
    for (final a in accounts) {
      if (a.id == id) return a.name;
    }
    return 'Account';
  }

  bool _isUntrackedId(List<Account> accounts, String? id) {
    if (id == null) return false;
    for (final a in accounts) {
      if (a.id == id) return a.isUntracked;
    }
    return id == Account.untrackedId;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final accountsAsync = ref.watch(accountsProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final descriptionNames = ref
        .watch(actualDescriptionsProvider)
        .map((d) => d.name)
        .toList();
    final templatesAsync = ref.watch(actualTemplatesProvider);
    final isIncome = _type == TransactionType.income;

    final labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: colors.textSecondary,
    );

    return Dialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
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
                    isEditing
                        ? (isTransfer
                              ? 'Edit Transfer'
                              : (_isSavingsOutflow
                                    ? 'Edit Savings'
                                    : 'Edit Transaction'))
                        : (widget.copyFrom != null
                              ? 'Copy Transaction'
                              : (_isSavingsOutflow
                                    ? 'Add Savings'
                                    : 'Add Actual Transaction')),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Templates (add only, income/expense)
                  if (!isEditing && !isTransfer)
                    templatesAsync.when(
                      data: (templates) {
                        final usable = templates
                            .whereType<ActualTemplate>()
                            .where(
                              (t) =>
                                  t.type == TransactionType.expense ||
                                  t.type == TransactionType.income,
                            )
                            .toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String?>(
                              key: ValueKey(_appliedTemplateId ?? 'none'),
                              initialValue: _appliedTemplateId,
                              decoration: _inputDecoration('Template', colors),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('None'),
                                ),
                                for (final t in usable)
                                  DropdownMenuItem(
                                    value: t.id,
                                    child: Text(
                                      '${t.name} · ${t.amount.toStringAsFixed(2)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (id) {
                                if (id == null) {
                                  setState(() => _appliedTemplateId = null);
                                  return;
                                }
                                for (final t in usable) {
                                  if (t.id == id) {
                                    _applyTemplate(t);
                                    return;
                                  }
                                }
                              },
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Wrap(
                                spacing: 8,
                                children: [
                                  TextButton.icon(
                                    onPressed: _saveAsTemplate,
                                    icon: const Icon(
                                      Icons.bookmark_add_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Save as template'),
                                  ),
                                  if (_appliedTemplateId != null) ...[
                                    TextButton(
                                      onPressed: _updateTemplate,
                                      child: const Text('Update template'),
                                    ),
                                    TextButton(
                                      onPressed: _deleteTemplate,
                                      child: Text(
                                        'Delete',
                                        style: TextStyle(
                                          color: colors.dangerColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                  DropdownButtonFormField<_EntryKind>(
                    key: ValueKey(_kind),
                    initialValue: _kind,
                    decoration: _inputDecoration('Type', colors),
                    items: [
                      if (!isTransfer || !isEditing) ...[
                        const DropdownMenuItem(
                          value: _EntryKind.expense,
                          child: Text('Expense'),
                        ),
                        const DropdownMenuItem(
                          value: _EntryKind.income,
                          child: Text('Income'),
                        ),
                        const DropdownMenuItem(
                          value: _EntryKind.savings,
                          child: Text('Savings'),
                        ),
                      ],
                      if (!isEditing || isTransfer)
                        const DropdownMenuItem(
                          value: _EntryKind.transfer,
                          child: Text('Transfer'),
                        ),
                    ],
                    onChanged: isEditing
                        ? null
                        : (k) {
                            if (k == null) return;
                            setState(() {
                              _appliedTemplateId = null;
                              _selectedCategoryId = null;
                              switch (k) {
                                case _EntryKind.transfer:
                                  _type = TransactionType.transfer;
                                  _isSavingsOutflow = false;
                                case _EntryKind.income:
                                  _type = TransactionType.income;
                                  _isSavingsOutflow = false;
                                case _EntryKind.savings:
                                  _type = TransactionType.expense;
                                  _isSavingsOutflow = true;
                                case _EntryKind.expense:
                                  _type = TransactionType.expense;
                                  _isSavingsOutflow = false;
                              }
                              if (_type != TransactionType.transfer) {
                                final accounts =
                                    ref.read(accountsProvider).valueOrNull ??
                                    <Account>[];
                                if (_isUntrackedId(
                                  accounts,
                                  _selectedAccountId,
                                )) {
                                  _selectedAccountId = null;
                                }
                                _fromAccountId = null;
                                _toAccountId = null;
                              }
                            });
                          },
                  ),
                  const SizedBox(height: _fieldGap),
                  if (_isSavingsOutflow) ...[
                    Text(
                      'Counts toward your savings target. Use Transfer if you only moved money between accounts.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: _fieldGap),
                  ],
                  if (!isTransfer) ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        return RawAutocomplete<String>(
                          textEditingController: _nameController,
                          focusNode: _nameFocusNode,
                          optionsBuilder: (TextEditingValue textEditingValue) {
                            return suggestDescriptions(
                              textEditingValue.text,
                              descriptionNames,
                            );
                          },
                          fieldViewBuilder: (
                            context,
                            controller,
                            focusNode,
                            onFieldSubmitted,
                          ) {
                            return TextFormField(
                              controller: controller,
                              focusNode: focusNode,
                              decoration: _inputDecoration(
                                'Description',
                                colors,
                              ),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'Required'
                                  : null,
                              onFieldSubmitted: (_) => onFieldSubmitted(),
                            );
                          },
                          optionsViewBuilder: (context, onSelected, options) {
                            final optionList = options.toList();
                            return Align(
                              alignment: Alignment.topLeft,
                              child: Material(
                                elevation: 4,
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  width: constraints.maxWidth,
                                  constraints: const BoxConstraints(
                                    maxHeight: 180,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: ListView.builder(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    shrinkWrap: true,
                                    itemCount: optionList.length,
                                    itemBuilder: (context, index) {
                                      final option = optionList[index];
                                      return InkWell(
                                        onTap: () => onSelected(option),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          child: Text(
                                            option,
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: colors.textPrimary,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    const SizedBox(height: _fieldGap),
                    TextFormField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: _inputDecoration('Amount', colors),
                      validator: (v) {
                        if (v == null || v.isEmpty) return 'Required';
                        if (double.tryParse(v) == null) {
                          return 'Enter a valid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: _fieldGap),
                    accountsAsync.when(
                      data: (accounts) => _accountRow(
                        colors: colors,
                        accounts: accounts
                            .where((a) => !a.isUntracked && a.isActive)
                            .toList(),
                        value: _selectedAccountId,
                        onChanged: (v) =>
                            setState(() => _selectedAccountId = v),
                        onCreated: (id) =>
                            setState(() => _selectedAccountId = id),
                        validator: (v) =>
                            v == null ? 'Select an account' : null,
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const Text('Error loading accounts'),
                    ),
                    const SizedBox(height: _fieldGap),
                    categoriesAsync.when(
                      data: (categories) {
                        final filtered = categories.where((c) {
                          if (c.isTransfer) return false;
                          if (isIncome) return c.isIncome;
                          if (_isSavingsOutflow) return c.isSavings;
                          return c.isExpense;
                        }).toList();

                        if (!isIncome &&
                            _selectedCategoryId != null &&
                            !_isSavingsOutflow) {
                          final match = categories
                              .where((c) => c.id == _selectedCategoryId)
                              .toList();
                          if (match.isNotEmpty && match.first.isSavings) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) {
                                setState(() => _isSavingsOutflow = true);
                              }
                            });
                          }
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                value:
                                    filtered.any(
                                      (c) => c.id == _selectedCategoryId,
                                    )
                                    ? _selectedCategoryId
                                    : null,
                                decoration: _inputDecoration(
                                  'Category',
                                  colors,
                                ),
                                items: filtered
                                    .map(
                                      (c) => DropdownMenuItem(
                                        value: c.id,
                                        child: Text(c.name),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (value) =>
                                    setState(() => _selectedCategoryId = value),
                                validator: (v) =>
                                    v == null ? 'Select a category' : null,
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Add category',
                              onPressed: () async {
                                final id = await showDialog<String>(
                                  context: context,
                                  builder: (ctx) => AddCategoryDialog(
                                    forceIsIncome: isIncome ? true : null,
                                  ),
                                );
                                if (id != null && mounted) {
                                  setState(() => _selectedCategoryId = id);
                                }
                              },
                              icon: Icon(
                                Icons.add_circle_outline,
                                color: colors.primary,
                              ),
                            ),
                          ],
                        );
                      },
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const Text('Error loading categories'),
                    ),
                    const SizedBox(height: _fieldGap),
                    // NOTES FIELD
                    TextFormField(
                      controller: _notesController,
                      decoration: _inputDecoration('Notes (optional)', colors),
                      maxLines: 2,
                      minLines: 1,
                    ),
                    const SizedBox(height: _fieldGap),
                  ] else ...[
                    accountsAsync.when(
                      data: (accounts) {
                        final active = accounts
                            .where((a) => a.isActive)
                            .toList();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('From', style: labelStyle),
                            const SizedBox(height: _labelGap),
                            _accountRow(
                              colors: colors,
                              accounts: active,
                              value: _fromAccountId,
                              onChanged: (v) =>
                                  setState(() => _fromAccountId = v),
                              onCreated: (id) =>
                                  setState(() => _fromAccountId = id),
                              validator: (v) {
                                if (v == null) return 'Select account';
                                if (v == _toAccountId) {
                                  return 'Must differ from To';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: _arrowGap),
                            Center(
                              child: Icon(
                                Icons.arrow_downward_rounded,
                                size: 20,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(height: _arrowGap),
                            Text('Amount', style: labelStyle),
                            const SizedBox(height: _labelGap),
                            TextFormField(
                              controller: _amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _inputDecoration(
                                null,
                                colors,
                              ).copyWith(hintText: '0.00'),
                              validator: (v) {
                                if (v == null || v.isEmpty) {
                                  return 'Required';
                                }
                                final n = double.tryParse(v);
                                if (n == null || n <= 0) {
                                  return 'Enter amount > 0';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: _arrowGap),
                            Center(
                              child: Icon(
                                Icons.arrow_downward_rounded,
                                size: 20,
                                color: colors.primary,
                              ),
                            ),
                            const SizedBox(height: _arrowGap),
                            Text('To', style: labelStyle),
                            const SizedBox(height: _labelGap),
                            _accountRow(
                              colors: colors,
                              accounts: active,
                              value: _toAccountId,
                              onChanged: (v) =>
                                  setState(() => _toAccountId = v),
                              onCreated: (id) =>
                                  setState(() => _toAccountId = id),
                              validator: (v) {
                                if (v == null) return 'Select account';
                                if (v == _fromAccountId) {
                                  return 'Must differ from From';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Moves money between accounts. Not counted as income or spending.',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        );
                      },
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const Text('Error loading accounts'),
                    ),
                    const SizedBox(height: _fieldGap),
                  ],

                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Date'),
                    subtitle: Text(_fmt(_date)),
                    trailing: const Icon(Icons.calendar_today_rounded),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setState(() => _date = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 24),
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

  Widget _accountRow({
    required AppColors colors,
    required List<Account> accounts,
    required String? value,
    required ValueChanged<String?> onChanged,
    required ValueChanged<String> onCreated,
    required String? Function(String?) validator,
  }) {
    final validValue = value != null && accounts.any((a) => a.id == value)
        ? value
        : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: accounts.isEmpty
              ? InputDecorator(
                  decoration: _inputDecoration('Account', colors),
                  child: Text(
                    'No accounts yet — tap +',
                    style: TextStyle(fontSize: 14, color: colors.textSecondary),
                  ),
                )
              : DropdownButtonFormField<String>(
                  value: validValue,
                  decoration: _inputDecoration('Account', colors),
                  items: accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            a.isUntracked ? '${a.name} · untracked' : a.name,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: onChanged,
                  validator: validator,
                ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Add account',
          onPressed: () async {
            final id = await showDialog<String>(
              context: context,
              builder: (ctx) => const AddAccountDialog(),
            );
            if (id != null && mounted) onCreated(id);
          },
          icon: Icon(Icons.add_circle_outline, color: colors.primary),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String? label, AppColors colors) {
    return InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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

    final notifier = ref.read(actualTransactionsProvider.notifier);
    final accounts = ref.read(accountsProvider).valueOrNull ?? <Account>[];
    final notes = _notesController.text.trim();
    final notesValue = notes.isEmpty ? null : notes;

    if (isTransfer) {
      if (_fromAccountId == null || _toAccountId == null) return;
      if (_fromAccountId == _toAccountId) return;

      final amount = double.parse(_amountController.text);

      if (_editPairId != null) {
        await notifier.updateTransfer(
          pairId: _editPairId!,
          date: _date,
          fromAccountId: _fromAccountId!,
          toAccountId: _toAccountId!,
          fromAccountName: _accountName(accounts, _fromAccountId),
          toAccountName: _accountName(accounts, _toAccountId),
          amount: amount,
        );
      } else {
        await notifier.addTransfer(
          date: _date,
          fromAccountId: _fromAccountId!,
          toAccountId: _toAccountId!,
          fromAccountName: _accountName(accounts, _fromAccountId),
          toAccountName: _accountName(accounts, _toAccountId),
          amount: amount,
        );
      }
    } else {
      if (_selectedAccountId == null || _selectedCategoryId == null) {
        return;
      }

      final descriptionValue = resolveCanonicalDescription(
        _nameController.text,
        ref.read(actualDescriptionsProvider),
      );

      if (isEditing) {
        final updated = ActualTransaction(
          id: widget.existing!.id,
          date: _date,
          accountId: _selectedAccountId!,
          name: descriptionValue,
          categoryId: _selectedCategoryId!,
          amount: double.parse(_amountController.text),
          type: _type,
          notes: notesValue,
          transferPairId: widget.existing!.transferPairId,
          createdAt: widget.existing!.createdAt,
          updatedAt: DateTime.now(),
        );
        await notifier.updateTransaction(updated);
      } else {
        final newTx = ActualTransaction(
          id: const Uuid().v4(),
          date: _date,
          accountId: _selectedAccountId!,
          name: descriptionValue,
          categoryId: _selectedCategoryId!,
          amount: double.parse(_amountController.text),
          type: _type,
          notes: notesValue,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        await notifier.add(newTx);
      }
    }

    if (mounted) Navigator.pop(context);
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    final i = iterator;
    if (!i.moveNext()) return null;
    return i.current;
  }
}
