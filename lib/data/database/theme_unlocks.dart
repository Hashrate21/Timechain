import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/entities/app_settings.dart';
import '../../data/database/budget_paths.dart';

class ThemeUnlocks {
  ThemeUnlocks._();

  static const _fileName = 'theme_unlocks.json';

  static Future<File> _file() async {
    final dir = await BudgetPaths.appMetaDir();
    return File(p.join(dir.path, _fileName));
  }

  static Future<Set<AppColorScheme>> readUnlockedSchemes() async {
    try {
      final f = await _file();
      if (!await f.exists()) return {};
      final raw = jsonDecode(await f.readAsString());
      if (raw is! List) return {};
      final out = <AppColorScheme>{};
      for (final e in raw) {
        if (e is! String) continue;
        for (final s in AppColorScheme.values) {
          if (s.name == e) {
            out.add(s);
            break;
          }
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static Future<void> addUnlockedScheme(AppColorScheme scheme) async {
    final set = await readUnlockedSchemes();
    if (set.contains(scheme)) return;
    set.add(scheme);
    final f = await _file();
    await f.writeAsString(jsonEncode(set.map((s) => s.name).toList()..sort()));
  }
}
