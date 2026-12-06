import 'package:flutter_test/flutter_test.dart';
import 'package:reelary/models/item.dart';
import 'package:reelary/services/gemini_service.dart';

void main() {
  test('an item survives a round trip through its row', () {
    final item = Item(
      id: 3,
      title: 'Lisbon weekend',
      summary: 'Where to eat and what to see',
      createdAt: DateTime(2024, 5, 1),
      media: ['/a.mp4'],
      recipe: Recipe(category: 'Desserts', variations: [
        Variation(name: 'Original', ingredients: [Ingredient(name: 'egg', quantity: '2')], steps: ['Whisk.'], completedSteps: [0]),
      ]),
      places: [Place(name: 'Manteigaria', city: 'Lisbon', tip: 'Pastel de nata', latitude: 38.7, longitude: -9.1)],
      workout: Workout(focus: 'Legs', exercises: [Exercise(name: 'Squat', sets: '3', reps: '12')], completed: [0]),
      events: [Event(name: 'Santo António', start: DateTime(2024, 6, 12), end: DateTime(2024, 6, 13))],
      works: [Work(kind: 'book', name: 'Pessoa', done: true)],
    );
    final back = Item.fromRow(item.toRow());
    expect(back.sections, Section.values.toSet());
    expect(back.recipe!.variations.single.completedSteps, [0]);
    expect(back.places.single.onMap, isTrue);
    expect(back.workout!.exercises.single.dose, '3 × 12');
    expect(back.events.single.end, DateTime(2024, 6, 13));
    expect(back.events.single.isPast, isTrue);
    expect(back.works.single.done, isTrue);
    expect(back.facets(Section.place), {'Lisbon'});
    expect(back.searchText, contains('pastel de nata'));
  });

  test('copyWith can clear a section', () {
    final item = Item(title: 'x', createdAt: DateTime.now(), workout: Workout(exercises: [Exercise(name: 'Plank')]));
    expect(item.copyWith(workout: null).sections, isEmpty);
    expect(item.copyWith(title: 'y').workout, isNotNull);
  });

  group('parseExtraction', () {
    final restaurant = {
      'title': 'Best ramen in Tokyo',
      'summary': 'A ramen shop',
      'creator': '@foodie',
      'recipe': {
        'variations': [
          {'name': 'Original', 'ingredients': [], 'steps': ['Order the tonkotsu']},
        ],
      },
      'places': [
        {'name': 'Ichiran', 'city': 'Tokyo', 'tip': 'Tonkotsu ramen'},
        {'name': ''},
      ],
      'works': [
        {'kind': 'film', 'name': 'Tampopo'},
      ],
      'events': [
        {'name': 'Ramen fest', 'start': 'not a date'},
      ],
    };

    test('auto keeps every complete section and drops incomplete ones', () {
      final item = parseExtraction(restaurant, ContentType.auto);
      expect(item.recipe, isNull, reason: 'a recipe needs ingredients and steps');
      expect(item.places.single.name, 'Ichiran');
      expect(item.works.single.name, 'Tampopo');
      expect(item.events.single.start, isNull);
      expect(item.creator, '@foodie');
    });

    test('a chosen type keeps only its section', () {
      final item = parseExtraction(restaurant, ContentType.place);
      expect(item.sections, {Section.place});
    });

    test('a work type keeps only its kinds', () {
      expect(() => parseExtraction(restaurant, ContentType.book), throwsException);
      expect(parseExtraction(restaurant, ContentType.screen).works.single.kind, 'film');
    });

    test('a chosen type that is missing is an error', () {
      expect(() => parseExtraction(restaurant, ContentType.workout), throwsException);
    });

    test('auto with nothing recognised still saves the summary', () {
      final item = parseExtraction({'title': 'A joke', 'summary': 'Funny', 'creator': 'null'}, ContentType.auto);
      expect(item.sections, isEmpty);
      expect(item.creator, isNull);
    });
  });

  test('the prompt names the chosen section', () {
    final prompt = extractionPrompt(caption: 'yum', type: ContentType.screen, today: DateTime(2026, 1, 2));
    expect(prompt, contains('Fill only "works" with kind film or show'));
    expect(prompt, contains('today is 2026-01-02'));
    expect(prompt, contains('yum'));
  });
}
