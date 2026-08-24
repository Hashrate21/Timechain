import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class BudgetPaths {
  static const lastFileName = 'last_budget_path.txt';
  static const libraryRootFileName = 'library_root.txt';
  static const recentsFileName = 'recent_budgets.json';
  static const legacyDbName = 'budget_v2.db';
  static const maxRecents = 5;

  static Future<Directory> documentsDir() async {
    return getApplicationDocumentsDirectory();
  }

  static Future<Directory> appMetaDir() async {
    final docs = await documentsDir();
    final dir = Directory(p.join(docs.path, 'BudgetApp'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  // —— Library root ——

  static Future<String> defaultLibraryPath() async {
    final docs = await documentsDir();
    return p.join(docs.path, 'BudgetApp', 'budgets');
  }

  static Future<String?> readLibraryRoot() async {
    try {
      final f = File(p.join((await appMetaDir()).path, libraryRootFileName));
      if (!await f.exists()) return null;
      final path = (await f.readAsString()).trim();
      if (path.isEmpty) return null;
      return path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeLibraryRoot(String? path) async {
    final f = File(p.join((await appMetaDir()).path, libraryRootFileName));
    if (path == null || path.trim().isEmpty) {
      if (await f.exists()) await f.delete();
      return;
    }
    await f.writeAsString(path.trim());
  }

  /// Effective library directory (custom or default). Ensures it exists.
  static Future<Directory> budgetsDir() async {
    final custom = await readLibraryRoot();
    final path = custom ?? await defaultLibraryPath();
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<bool> isUsingDefaultLibrary() async {
    final custom = await readLibraryRoot();
    return custom == null || custom.isEmpty;
  }

  // —— Last path ——

  static Future<String> lastPathFile() async {
    return p.join((await appMetaDir()).path, lastFileName);
  }

  static Future<String?> readLastPath() async {
    try {
      final f = File(await lastPathFile());
      if (!await f.exists()) return null;
      final path = (await f.readAsString()).trim();
      if (path.isEmpty) return null;
      if (await File(path).exists()) return path;
    } catch (_) {}
    return null;
  }

  static Future<void> writeLastPath(String path) async {
    final file = File(await lastPathFile());
    await file.parent.create(recursive: true);
    await file.writeAsString(path);
    await pushRecent(path);
  }

  // —— Recents (last 5) ——

  static Future<String> _recentsFilePath() async {
    return p.join((await appMetaDir()).path, recentsFileName);
  }

  static Future<List<String>> readRecents() async {
    try {
      final f = File(await _recentsFilePath());
      if (!await f.exists()) return [];
      final raw = jsonDecode(await f.readAsString());
      if (raw is! List) return [];
      final out = <String>[];
      for (final e in raw) {
        if (e is! String) continue;
        final path = e.trim();
        if (path.isEmpty) continue;
        if (await File(path).exists()) out.add(path);
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _writeRecents(List<String> paths) async {
    final f = File(await _recentsFilePath());
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(paths));
  }

  static Future<void> pushRecent(String path) async {
    final normalized = p.normalize(path);
    var list = await readRecents();
    list = [normalized, ...list.where((e) => p.normalize(e) != normalized)];
    if (list.length > maxRecents) {
      list = list.sublist(0, maxRecents);
    }
    await _writeRecents(list);
  }

  static Future<void> removeRecent(String path) async {
    final normalized = p.normalize(path);
    final list = (await readRecents())
        .where((e) => p.normalize(e) != normalized)
        .toList();
    await _writeRecents(list);
  }

  // —— Resolve / list / names ——

  static Future<String> legacyPath() async {
    final docs = await documentsDir();
    return p.join(docs.path, legacyDbName);
  }

  static Future<String> resolveInitialPath() async {
    final last = await readLastPath();
    if (last != null) return last;

    final legacy = await legacyPath();
    if (await File(legacy).exists()) return legacy;

    final dir = await budgetsDir();
    return p.join(dir.path, 'Default.db');
  }

  static String displayName(String path) {
    return p.basenameWithoutExtension(path);
  }

  static String safeFileName(String name) {
    var s = name.trim();
    if (s.isEmpty) s = 'Budget';
    s = s.replaceAll(RegExp(r'[^\w\s\-]'), '');
    s = s.replaceAll(RegExp(r'\s+'), '_');
    if (s.isEmpty) s = 'Budget';
    return '$s.db';
  }

  static Future<List<String>> listBudgetPaths() async {
    final dir = await budgetsDir();
    final files = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.db')) {
        files.add(entity);
      }
    }

    final paths = files.map((f) => f.path).toList();

    final legacy = await legacyPath();
    if (await File(legacy).exists() && !paths.contains(legacy)) {
      paths.insert(0, legacy);
    }

    paths.sort(
      (a, b) =>
          displayName(a).toLowerCase().compareTo(displayName(b).toLowerCase()),
    );
    return paths;
  }

  static Future<String> pathForNewName(String name) async {
    final dir = await budgetsDir();
    return p.join(dir.path, safeFileName(name));
  }
}
