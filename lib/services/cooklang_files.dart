import 'dart:io';
import 'package:path/path.dart';

import '../models/item.dart';
import 'cooklang.dart';
import 'ingest.dart';

String _safeName(String s, String fallback) {
  final cleaned = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  return cleaned.isEmpty ? fallback : cleaned;
}

/// Writes one folder per item with a recipe, holding one .cook file per
/// variation. Returns how many recipes were written.
Future<int> exportRecipesToDirectory(String dir, List<Item> items) async {
  final usedFolders = <String>{};
  var count = 0;
  for (final item in items) {
    final recipe = item.recipe;
    if (recipe == null) continue;
    final base = _safeName(item.title, 'Recipe');
    var folderName = base;
    var n = 2;
    while (usedFolders.contains(folderName)) {
      folderName = '$base ${n++}';
    }
    usedFolders.add(folderName);

    final folder = Directory(join(dir, folderName));
    await folder.create(recursive: true);

    final usedFiles = <String>{};
    for (final v in recipe.variations) {
      final vBase = _safeName(v.name, 'Original');
      var fileName = vBase;
      var m = 2;
      while (usedFiles.contains(fileName)) {
        fileName = '$vBase ${m++}';
      }
      usedFiles.add(fileName);

      final text = writeCooklang(
        meta: {
          'title': item.title,
          'variation': v.name,
          'category': recipe.category,
          'servings': recipe.servings,
          if (recipe.equipment.isNotEmpty) 'equipment': recipe.equipment.join(', '),
          if (item.origin != null) 'origin': item.origin!,
          if (item.sourceUrl != null) 'source': item.sourceUrl!,
        },
        steps: v.steps,
        ingredients: v.ingredients,
      );
      await File(join(folder.path, '$fileName.cook')).writeAsString(text);
    }
    count++;
  }
  return count;
}

/// Reads .cook files, one per variation, as an item with only a recipe.
/// Without an `origin` in the metadata, the title is the origin, so
/// importing the same recipe twice is refused.
Future<Item> readCooklangItem(List<String> paths) async {
  final files = [...paths]..sort();
  final meta = <String, String>{};
  final variations = <Variation>[];
  for (final path in files) {
    final doc = parseCooklang(await File(path).readAsString());
    doc.meta.forEach((k, v) {
      if (v.isNotEmpty) meta.putIfAbsent(k, () => v);
    });
    variations.add(Variation(
      name: doc.meta['variation'] ?? (files.length == 1 ? 'Original' : basenameWithoutExtension(path)),
      ingredients: doc.ingredients,
      steps: doc.steps,
    ));
  }
  final title = meta['title'] ?? (files.length == 1 ? basenameWithoutExtension(files.single) : basename(dirname(files.first)));
  return Item(
    title: title,
    createdAt: DateTime.now(),
    origin: meta['origin'] ?? 'cook:$title',
    sourceUrl: meta['source'],
    recipe: Recipe(
      category: meta['category'] ?? '',
      servings: meta['servings'] ?? '',
      equipment: [for (final e in (meta['equipment'] ?? '').split(',')) if (e.trim().isNotEmpty) e.trim()],
      variations: variations,
    ),
  );
}

/// Imports each subfolder of [dir] that holds .cook files as one recipe,
/// and each .cook file directly in [dir] as a recipe of its own. Returns how
/// many were new and how many could not be read.
Future<({int imported, int failed})> importRecipesFromDirectory(String dir) async {
  bool isCook(FileSystemEntity f) => f is File && f.path.endsWith('.cook');
  final recipes = <List<String>>[];
  await for (final entry in Directory(dir).list()) {
    if (isCook(entry)) {
      recipes.add([entry.path]);
    } else if (entry is Directory) {
      final files = await entry.list().where(isCook).map((f) => f.path).toList();
      if (files.isNotEmpty) recipes.add(files);
    }
  }
  var imported = 0, failed = 0;
  for (final files in recipes) {
    try {
      await importItem(files);
      imported++;
    } on AlreadySaved {
      continue;
    } catch (_) {
      failed++;
    }
  }
  return (imported: imported, failed: failed);
}
