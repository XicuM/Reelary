import 'package:flutter_test/flutter_test.dart';
import 'package:reelary/models/recipe.dart';
import 'package:reelary/services/cooklang.dart';

const example = '''
---
title: Baked Chicken Thighs & Veggies with Couscous
servings: 1
prep_time: 10 min
---

= Oven Bake =
Preheat #oven{} to 200°C.

On a large #baking tray{}, arrange @boneless skinless chicken thighs{180%g}, chopped @bell pepper{1}, and chopped @red onion{1/2}.

Drizzle with @olive oil{15%ml} and season generously with @dried Italian herbs{1%tsp}, @salt, and @black pepper{}.

Bake for ~{25%minutes} until chicken reaches 74°C internal temp.
''';

void main() {
  test('parses front matter, steps and ingredients', () {
    final doc = parseCooklang(example);

    expect(doc.meta['title'], 'Baked Chicken Thighs & Veggies with Couscous');
    expect(doc.meta['prep_time'], '10 min');
    expect(doc.steps, [
      'Preheat oven to 200°C.',
      'On a large baking tray, arrange boneless skinless chicken thighs, chopped bell pepper, and chopped red onion.',
      'Drizzle with olive oil and season generously with dried Italian herbs, salt, and black pepper.',
      'Bake for 25 minutes until chicken reaches 74°C internal temp.',
    ]);
    expect(doc.ingredients.map((i) => i.name), [
      'boneless skinless chicken thighs',
      'bell pepper',
      'red onion',
      'olive oil',
      'dried Italian herbs',
      'salt',
      'black pepper',
    ]);

    final chicken = doc.ingredients.first;
    expect(chicken.quantity, '180');
    expect(chicken.unit, 'g');
    final salt = doc.ingredients.firstWhere((i) => i.name == 'salt');
    expect(salt.quantity, '');
    expect(salt.unit, '');
  });

  test('round trip keeps steps and ingredients', () {
    final doc = parseCooklang(example);
    final written = writeCooklang(
      meta: doc.meta,
      steps: doc.steps,
      ingredients: doc.ingredients,
    );
    final again = parseCooklang(written);

    expect(again.steps, doc.steps);
    expect(again.ingredients.map((i) => '${i.name}|${i.quantity}|${i.unit}').toList(),
        doc.ingredients.map((i) => '${i.name}|${i.quantity}|${i.unit}').toList());
    expect(again.meta['title'], doc.meta['title']);
  });

  test('writes ingredients not named in any step as a leading paragraph', () {
    final written = writeCooklang(
      meta: {'title': 'Oil'},
      steps: ['Drizzle with oil and salt.'],
      ingredients: [
        Ingredient(name: 'olive oil', quantity: '15', unit: 'ml'),
        Ingredient(name: 'salt', quantity: '', unit: ''),
      ],
    );

    expect(written, contains('@olive oil{15%ml}\n\nDrizzle with oil and @salt.'));
  });

  test('keeps text quantities inside the ingredient braces', () {
    final written = writeCooklang(
      meta: {'title': 'Pepper'},
      steps: ['Season with pepper.'],
      ingredients: [Ingredient(name: 'pepper', quantity: 'to taste', unit: '')],
    );

    expect(written, contains('Season with @pepper{to taste}.'));
    final again = parseCooklang(written);
    expect(again.ingredients.single.quantity, 'to taste');
  });
}
