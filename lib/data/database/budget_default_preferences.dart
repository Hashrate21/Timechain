import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'budget_paths.dart';

/// Remembers each budget's projection-default setting from before switching
/// to Actuals Only. Stored outside the budget database, which stays unchanged.
class BudgetDefaultPreferences {
  final Future<Directory> Function() _directory;

  BudgetDefaultPreferences({Future<Directory> Function()? directory})
      : _directory = directory ?? BudgetPaths.appMetaDir;

  static const fileName = 'budget_default_preferences.json';

  String _key(String budgetPath) {
    final normalized = p.normalize(p.absolute(budgetPath));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  Future<File> _file() async =>
      File(p.join((await _directory()).path, fileName));

  Future<Map<String, dynamic>> _readAll() async {
    final f = await _file();
    if (!await f.exists()) return <String, dynamic>{};
    try {
      final raw = jsonDecode(await f.readAsString());
      if (raw is Map<String, dynamic>) return raw;
    } on FormatException {
      // Treat an unreadable file as having no remembered preferences.
    }
    return <String, dynamic>{};
  }

  Future<bool?> read(String budgetPath) async {
    final value = (await _readAll())[_key(budgetPath)];
    return value is bool ? value : null;
  }

  Future<void> write(String budgetPath, bool value) async {
    final data = await _readAll();
    data[_key(budgetPath)] = value;
    final f = await _file();
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(data), flush: true);
  }
}
