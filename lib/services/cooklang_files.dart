import 'dart:io';
import 'package:path/path.dart';

import '../data/database_helper.dart';
import '../models/recipe.dart';
import 'cooklang.dart';

String _safeName(String s, String fallback) {
  final cleaned = s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  return cleaned.isEmpty ? fallback : cleaned;
}

Future<int> exportRecipesToDirectory(String dir, List<Recipe> recipes) async {
  final usedFolders = <String>{};
  var count = 0;
  for (final recipe in recipes) {
    final base = _safeName(recipe.title, 'Recipe');
    var folderName = base;
    var n = 2;
    while (usedFolders.contains(folderName)) {
      folderName = '$base ${n++}';
    }
    usedFolders.add(folderName);

    final folder = Directory(join(dir, folderName));
    await folder.create(recursive: true);

    final usedFiles = <String>{};
    final variations = recipe.variations.isEmpty
        ? [RecipeVariation(name: 'Original', ingredients: [], steps: [])]
        : recipe.variations;
    for (final v in variations) {
      final vBase = _safeName(v.name, 'Original');
      var fileName = vBase;
      var m = 2;
      while (usedFiles.contains(fileName)) {
        fileName = '$vBase ${m++}';
      }
      usedFiles.add(fileName);

      final text = writeCooklang(
        meta: {
          'title': recipe.title,
          'variation': v.name,
          if (recipe.reelId != null) 'reel_id': recipe.reelId!,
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

Future<int> importRecipesFromDirectory(String dir) async {
  final existing = await DatabaseHelper.instance.readAllRecipes();
  var count = 0;
  await for (final entry in Directory(dir).list()) {
    if (entry is! Directory) continue;
    final files = await entry
        .list()
        .where((f) => f is File && f.path.endsWith('.cook'))
        .cast<File>()
        .toList();
    if (files.isEmpty) continue;
    files.sort((a, b) => a.path.compareTo(b.path));

    String? title;
    String? reelId;
    final variations = <RecipeVariation>[];
    for (final file in files) {
      final doc = parseCooklang(await file.readAsString());
      title ??= doc.meta['title'];
      final r = doc.meta['reel_id'];
      if (reelId == null && r != null && r.isNotEmpty) reelId = r;
      variations.add(RecipeVariation(
        name: doc.meta['variation'] ?? basenameWithoutExtension(file.path),
        ingredients: doc.ingredients,
        steps: doc.steps,
      ));
    }

    final recipeTitle = title ?? basename(entry.path);
    final duplicate = reelId != null
        ? existing.any((r) => r.reelId == reelId)
        : existing.any((r) => r.title == recipeTitle);
    if (duplicate) continue;

    final created = await DatabaseHelper.instance.create(Recipe(
      title: recipeTitle,
      videoUrl: '',
      variations: variations,
      dateCreated: DateTime.now(),
      reelId: reelId,
    ));
    existing.add(created);
    count++;
  }
  return count;
}
