import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:reelary/data/database_helper.dart';
import 'package:reelary/models/recipe.dart';
import 'package:reelary/services/cooklang_files.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    DatabaseHelper.setDbName(inMemoryDatabasePath);
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  test('exports one folder per recipe and imports it back', () async {
    final dir = Directory.systemTemp.createTempSync('cooklang_test');
    final oats = Recipe(
      title: 'Overnight Oats',
      videoUrl: '',
      reelId: 'reel-oats',
      dateCreated: DateTime(2024),
      variations: [
        RecipeVariation(
          name: 'Strawberry',
          ingredients: [Ingredient(name: 'oats', quantity: '100', unit: 'g')],
          steps: ['Mix oats with milk.', 'Top with strawberries.'],
        ),
        RecipeVariation(
          name: 'Chocolate',
          ingredients: [Ingredient(name: 'cocoa', quantity: '1', unit: 'tbsp')],
          steps: ['Mix oats with milk.', 'Stir in cocoa.'],
        ),
      ],
    );
    final toast = Recipe(
      title: 'Cheese Toast',
      videoUrl: '',
      dateCreated: DateTime(2024),
      variations: [
        RecipeVariation(
          name: 'Original',
          ingredients: [Ingredient(name: 'bread', quantity: '2', unit: '')],
          steps: ['Toast the bread.'],
        ),
      ],
    );

    expect(await exportRecipesToDirectory(dir.path, [oats, toast]), 2);
    expect(File(join(dir.path, 'Overnight Oats', 'Strawberry.cook')).existsSync(), isTrue);
    expect(File(join(dir.path, 'Overnight Oats', 'Chocolate.cook')).existsSync(), isTrue);
    expect(File(join(dir.path, 'Cheese Toast', 'Original.cook')).existsSync(), isTrue);

    expect(await importRecipesFromDirectory(dir.path), 2);
    final imported = await DatabaseHelper.instance.readAllRecipes();
    final byTitle = {for (final r in imported) r.title: r};

    final importedOats = byTitle['Overnight Oats']!;
    expect(importedOats.reelId, 'reel-oats');
    expect(importedOats.variations.map((v) => v.name), ['Chocolate', 'Strawberry']);
    final strawberry = importedOats.variations.firstWhere((v) => v.name == 'Strawberry');
    expect(strawberry.steps, ['Mix oats with milk.', 'Top with strawberries.']);
    expect(strawberry.ingredients.first.name, 'oats');
    expect(strawberry.ingredients.first.quantity, '100');

    expect(byTitle['Cheese Toast']!.variations.first.steps, ['Toast the bread.']);

    expect(await importRecipesFromDirectory(dir.path), 0);
    dir.deleteSync(recursive: true);
  });
}
