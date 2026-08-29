import 'package:equatable/equatable.dart';

enum CategoryKind { income, expense, savings, transfer }

class Category extends Equatable {
  final String id;
  final String name;
  final String color;
  final String? icon;
  final bool isIncome;
  final bool isTransfer;
  final bool isSavings;
  final int sortOrder;
  final DateTime createdAt;

  const Category({
    required this.id,
    required this.name,
    required this.color,
    this.icon,
    this.isIncome = false,
    this.isTransfer = false,
    this.isSavings = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  CategoryKind get kind {
    if (isTransfer) return CategoryKind.transfer;
    if (isIncome) return CategoryKind.income;
    if (isSavings) return CategoryKind.savings;
    return CategoryKind.expense;
  }

  bool get isExpense => !isIncome && !isTransfer && !isSavings;

  @override
  List<Object?> get props => [
    id,
    name,
    color,
    icon,
    isIncome,
    isTransfer,
    isSavings,
    sortOrder,
    createdAt,
  ];
}
