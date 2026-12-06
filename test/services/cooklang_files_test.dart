import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:reelary/data/db.dart';
import 'package:reelary/models/item.dart';
import 'package:reelary/services/cooklang_files.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() => Db.setName(inMemoryDatabasePath));
  tearDown(() => Db.instance.close());

  test('exports one folder per recipe and imports it back', () async {
    final dir = Directory.systemTemp.createTempSync('cooklang_test');
    final oats = Item(
      title: 'Overnight Oats',
      origin: 'reel-oats',
      createdAt: DateTime(2024),
      recipe: Recipe(category: 'Breakfast', servings: '2', variations: [
        Variation(
          name: 'Strawberry',
          ingredients: [Ingredient(name: 'oats', quantity: '100', unit: 'g')],
          steps: ['Mix oats with milk.', 'Top with strawberries.'],
        ),
        Variation(
          name: 'Chocolate',
          ingredients: [Ingredient(name: 'cocoa', quantity: '1', unit: 'tbsp')],
          steps: ['Mix oats with milk.', 'Stir in cocoa.'],
        ),
      ]),
    );
    final toast = Item(
      title: 'Cheese Toast',
      createdAt: DateTime(2024),
      recipe: Recipe(variations: [
        Variation(name: 'Original', ingredients: [Ingredient(name: 'bread', quantity: '2')], steps: ['Toast the bread.']),
      ]),
    );
    final place = Item(title: 'Cafe', createdAt: DateTime(2024), places: [Place(name: 'Cafe')]);

    expect(await exportRecipesToDirectory(dir.path, [oats, toast, place]), 2);
    expect(File(join(dir.path, 'Overnight Oats', 'Strawberry.cook')).existsSync(), isTrue);
    expect(File(join(dir.path, 'Overnight Oats', 'Chocolate.cook')).existsSync(), isTrue);
    expect(File(join(dir.path, 'Cheese Toast', 'Original.cook')).existsSync(), isTrue);

    expect(await importRecipesFromDirectory(dir.path), 2);
    final byTitle = {for (final i in await Db.instance.readItems()) i.title: i};

    final importedOats = byTitle['Overnight Oats']!;
    expect(importedOats.origin, 'reel-oats');
    expect(importedOats.recipe!.category, 'Breakfast');
    expect(importedOats.recipe!.servings, '2');
    expect(importedOats.recipe!.variations.map((v) => v.name), ['Chocolate', 'Strawberry']);
    final strawberry = importedOats.recipe!.variations.firstWhere((v) => v.name == 'Strawberry');
    expect(strawberry.steps, ['Mix oats with milk.', 'Top with strawberries.']);
    expect(strawberry.ingredients.first.name, 'oats');
    expect(strawberry.ingredients.first.quantity, '100');

    expect(byTitle['Cheese Toast']!.recipe!.variations.first.steps, ['Toast the bread.']);

    expect(await importRecipesFromDirectory(dir.path), 0);
    dir.deleteSync(recursive: true);
  });
}
