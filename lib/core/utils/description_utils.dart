class DescriptionCount {
  final String name;
  final int count;

  const DescriptionCount(this.name, this.count);
}

/// Normalizes a description for case-, punctuation-, and spacing-insensitive
/// matching (e.g. "Wendy's" and "wendys" both normalize to "wendys").
String normalizeDescriptionKey(String input) {
  return input
      .toLowerCase()
      .replaceAll(RegExp(r"[^\p{L}\p{N}\s]", unicode: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// True for auto-generated transfer descriptions ("Transfer to X",
/// "Transfer from X").
bool isAutoTransferDescription(String name) {
  final t = name.trim();
  return t.startsWith('Transfer to ') || t.startsWith('Transfer from ');
}

/// Returns the spelling to save for a typed description. If [raw] matches an
/// existing description (ignoring case, punctuation/apostrophes and extra
/// spaces), returns that existing spelling; when several existing spellings
/// share the key, the one used on the most transactions wins (ties: alphabetical,
/// case-insensitive). Otherwise returns the trimmed [raw].
String resolveCanonicalDescription(
  String raw,
  List<DescriptionCount> existing,
) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  final key = normalizeDescriptionKey(trimmed);
  if (key.isEmpty) return trimmed;

  DescriptionCount? best;
  for (final d in existing) {
    if (normalizeDescriptionKey(d.name) != key) continue;
    if (best == null ||
        d.count > best.count ||
        (d.count == best.count &&
            d.name.toLowerCase().compareTo(best.name.toLowerCase()) < 0)) {
      best = d;
    }
  }
  return best?.name ?? trimmed;
}

/// Finds an existing description matching [raw] (optionally excluding
/// [exclude]). When several spellings share the key, the most-used wins.
String? findMatchingDescription(
  String raw,
  List<DescriptionCount> existing, {
  String? exclude,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final key = normalizeDescriptionKey(trimmed);
  if (key.isEmpty) return null;

  DescriptionCount? best;
  for (final d in existing) {
    if (d.name == exclude) continue;
    if (normalizeDescriptionKey(d.name) != key) continue;
    if (best == null ||
        d.count > best.count ||
        (d.count == best.count &&
            d.name.toLowerCase().compareTo(best.name.toLowerCase()) < 0)) {
      best = d;
    }
  }
  return best?.name;
}

/// Filters [existing] by [query], matching case-insensitively and ignoring
/// apostrophes/punctuation and extra spaces. Prefix matches come first, then
/// contains matches. Returns at most [limit] suggestions. An empty query
/// returns no suggestions.
List<String> suggestDescriptions(
  String query,
  List<String> existing, {
  int limit = 8,
}) {
  final q = normalizeDescriptionKey(query);
  if (q.isEmpty) return const [];

  final prefixMatches = <String>[];
  final containsMatches = <String>[];

  for (final d in existing) {
    if (d == query.trim()) continue;
    final key = normalizeDescriptionKey(d);
    if (key.startsWith(q)) {
      prefixMatches.add(d);
    } else if (key.contains(q)) {
      containsMatches.add(d);
    }
  }

  return [...prefixMatches, ...containsMatches].take(limit).toList();
}
