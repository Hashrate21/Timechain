import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';

class CategoryBudgetRepository {
  final DatabaseHelper dbHelper;

  CategoryBudgetRepository(this.dbHelper);

  static String yearMonthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  Future<void> _ensureFlags(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS budget_month_flags (
        year_month TEXT PRIMARY KEY,
        cleared INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  Future<bool> _isCleared(Database db, String yearMonth) async {
    await _ensureFlags(db);
    final rows = await db.query(
      'budget_month_flags',
      where: 'year_month = ?',
      whereArgs: [yearMonth],
    );
    if (rows.isEmpty) return false;
    return (rows.first['cleared'] as int) == 1;
  }

  Future<void> _setCleared(Database db, String yearMonth, bool cleared) async {
    await _ensureFlags(db);
    await db.insert('budget_month_flags', {
      'year_month': yearMonth,
      'cleared': cleared ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, double>> getBudgetsForMonth(String yearMonth) async {
    final db = await dbHelper.database;
    await _ensureFlags(db);

    var maps = await db.query(
      'category_budgets',
      where: 'year_month = ?',
      whereArgs: [yearMonth],
    );

    if (maps.isEmpty && !await _isCleared(db, yearMonth)) {
      await _copyPriorInto(db, yearMonth);
      maps = await db.query(
        'category_budgets',
        where: 'year_month = ?',
        whereArgs: [yearMonth],
      );
    }

    final result = <String, double>{};
    for (final m in maps) {
      result[m['category_id'] as String] = (m['amount'] as num).toDouble();
    }
    return result;
  }

  Future<void> _copyPriorInto(Database db, String yearMonth) async {
    final prior = await db.query(
      'category_budgets',
      where: 'year_month < ?',
      whereArgs: [yearMonth],
      orderBy: 'year_month DESC',
      limit: 1,
    );
    if (prior.isEmpty) {
      await _setCleared(db, yearMonth, false);
      return;
    }
    final srcYm = prior.first['year_month'] as String;
    final src = await db.query(
      'category_budgets',
      where: 'year_month = ?',
      whereArgs: [srcYm],
    );
    final now = DateTime.now().toIso8601String();
    for (final r in src) {
      final amount = (r['amount'] as num).toDouble();
      if (amount <= 0) continue;
      final categoryId = r['category_id'] as String;
      await db.insert('category_budgets', {
        'id': 'budget_${categoryId}_$yearMonth',
        'category_id': categoryId,
        'year_month': yearMonth,
        'amount': amount,
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await _setCleared(db, yearMonth, false);
  }

  Future<Map<String, double>> getAllBudgets() async {
    return getBudgetsForMonth(yearMonthKey(DateTime.now()));
  }

  Future<double?> getBudget(String categoryId, {String? yearMonth}) async {
    final ym = yearMonth ?? yearMonthKey(DateTime.now());
    final db = await dbHelper.database;
    final maps = await db.query(
      'category_budgets',
      where: 'category_id = ? AND year_month = ?',
      whereArgs: [categoryId, ym],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return (maps.first['amount'] as num).toDouble();
  }

  Future<void> setBudget({
    required String categoryId,
    required double amount,
    String? yearMonth,
  }) async {
    final ym = yearMonth ?? yearMonthKey(DateTime.now());
    final db = await dbHelper.database;
    await db.insert('category_budgets', {
      'id': 'budget_${categoryId}_$ym',
      'category_id': categoryId,
      'year_month': ym,
      'amount': amount,
      'created_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _setCleared(db, ym, false);
  }

  Future<void> clearBudget(String categoryId, {String? yearMonth}) async {
    final db = await dbHelper.database;
    if (yearMonth != null) {
      await db.delete(
        'category_budgets',
        where: 'category_id = ? AND year_month = ?',
        whereArgs: [categoryId, yearMonth],
      );
    } else {
      await db.delete(
        'category_budgets',
        where: 'category_id = ?',
        whereArgs: [categoryId],
      );
    }
  }

  Future<void> clearMonth(String yearMonth) async {
    final db = await dbHelper.database;
    await db.delete(
      'category_budgets',
      where: 'year_month = ?',
      whereArgs: [yearMonth],
    );
    await _setCleared(db, yearMonth, true);
  }

  Future<void> recopyMonth(String yearMonth) async {
    final db = await dbHelper.database;
    await db.delete(
      'category_budgets',
      where: 'year_month = ?',
      whereArgs: [yearMonth],
    );
    await _setCleared(db, yearMonth, false);
    await _copyPriorInto(db, yearMonth);
  }
}
