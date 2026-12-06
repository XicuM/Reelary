import '../models/recipe.dart';

class CooklangDocument {
  final Map<String, String> meta;
  final List<String> steps;
  final List<Ingredient> ingredients;

  CooklangDocument({
    required this.meta,
    required this.steps,
    required this.ingredients,
  });
}

final _markup = RegExp(
  r"@(\?)?(?:([^@#~{}\n]+?)\{([^}]*)\}|([\w'-]+))(\([^)\n]*\))?"
  r"|#\??(?:([^@#~{}\n]+?)\{[^}]*\}|([\w'-]+))"
  r"|~[^{}\n]*\{([^}]*)\}",
);

CooklangDocument parseCooklang(String source) {
  var text = source.replaceAll('\r\n', '\n');
  final meta = <String, String>{};
  final front = RegExp(r'^---\n([\s\S]*?)\n---\n?').firstMatch(text);
  if (front != null) {
    for (final line in front.group(1)!.split('\n')) {
      final i = line.indexOf(':');
      if (i > 0) meta[line.substring(0, i).trim()] = line.substring(i + 1).trim();
    }
    text = text.substring(front.end);
  }

  final lines = text
      .replaceAll(RegExp(r'\[-[\s\S]*?-\]'), '')
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('=') && !l.trimLeft().startsWith('>'))
      .map((l) => l.replaceFirst(RegExp(r'--.*$'), '').replaceFirst(RegExp(r'\\$'), '').trim());

  final ingredients = <String, Ingredient>{};
  final steps = <String>[];
  for (final raw in lines.join('\n').split(RegExp(r'\n\s*\n'))) {
    final p = raw.replaceAll('\n', ' ').trim();
    if (p.isEmpty) continue;
    for (final m in _markup.allMatches(p)) {
      if (!m.group(0)!.startsWith('@')) continue;
      final ing = _ingredient(m);
      final key = ing.name.toLowerCase();
      final existing = ingredients[key];
      if (existing == null || (existing.quantity.isEmpty && ing.quantity.isNotEmpty)) {
        ingredients[key] = ing;
      }
    }
    if (!p.replaceAll(_markup, '').contains(RegExp(r'\p{L}|\p{N}', unicode: true))) continue;
    steps.add(p.replaceAllMapped(_markup, _plain));
  }

  return CooklangDocument(
    meta: meta,
    steps: steps,
    ingredients: ingredients.values.toList(),
  );
}

Ingredient _ingredient(Match m) {
  final name = (m.group(2) ?? m.group(4))!.trim();
  final amount = m.group(3);
  if (amount == null) return Ingredient(name: name, quantity: '', unit: '');
  final parts = amount.split('%');
  return Ingredient(
    name: name,
    quantity: parts[0].trim(),
    unit: parts.length > 1 ? parts[1].trim() : '',
  );
}

String _plain(Match m) {
  final s = m.group(0)!;
  if (s.startsWith('@')) return m.group(2) ?? m.group(4)!;
  if (s.startsWith('#')) return m.group(6) ?? m.group(7)!;
  final parts = m.group(8)!.split('%');
  return parts.length == 2 ? '${parts[0]} ${parts[1]}' : m.group(8)!;
}

String writeCooklang({
  required Map<String, String> meta,
  required List<String> steps,
  required List<Ingredient> ingredients,
}) {
  final body = List<String>.from(steps);
  final unmatched = <String>[];
  final sorted = [...ingredients]..sort((a, b) => b.name.length.compareTo(a.name.length));

  for (final ing in sorted) {
    final name = ing.name.trim();
    if (name.isEmpty) continue;
    final pattern = RegExp('\\b${RegExp.escape(name)}\\b', caseSensitive: false);
    var placed = false;
    for (var i = 0; i < body.length && !placed; i++) {
      final s = body[i];
      for (final m in pattern.allMatches(s)) {
        if (_markup.allMatches(s).any((t) => m.start >= t.start && m.start < t.end)) continue;
        body[i] = s.replaceRange(m.start, m.end, _mention(m.group(0)!, ing));
        placed = true;
        break;
      }
    }
    if (!placed) unmatched.add(_mention(name, ing));
  }
  if (unmatched.isNotEmpty) body.insert(0, unmatched.join(', '));

  final front = meta.entries
      .where((e) => e.value.isNotEmpty)
      .map((e) => '${e.key}: ${e.value}')
      .join('\n');
  return '---\n$front\n---\n\n${body.join('\n\n')}\n';
}

String _mention(String word, Ingredient ing) {
  final multi = word.contains(' ');
  final qty = ing.quantity.trim();
  if (qty.isEmpty) return multi ? '@$word{}' : '@$word';
  return ing.unit.isEmpty ? '@$word{$qty}' : '@$word{$qty%${ing.unit}}';
}
