import 'dart:convert';

/// The sections an item can have. Every section is optional.
enum Section {
  recipe('Recipes', 'Recipe', '🍳'),
  place('Places', 'Places', '📍'),
  workout('Workouts', 'Workout', '💪'),
  event('Events', 'Events', '📅'),
  work('Watch & read', 'Watch & read', '🎬');

  const Section(this.label, this.heading, this.icon);

  /// The filter chip's name, and the heading on an item.
  final String label, heading;
  final String icon;
}

/// What to look for when saving. [auto] lets Gemini fill every section that
/// is clearly there; the others extract only that section.
enum ContentType {
  auto('Auto', '✨', null),
  recipe('Recipe', '🍳', Section.recipe),
  place('Place', '📍', Section.place),
  workout('Workout', '💪', Section.workout),
  event('Event', '📅', Section.event),
  book('Book', '📖', Section.work),
  screen('Film & TV', '🎬', Section.work),
  audio('Music & podcasts', '🎵', Section.work),
  game('Game', '🎮', Section.work);

  const ContentType(this.label, this.icon, this.section);
  final String label;
  final String icon;
  final Section? section;

  /// The [Work.kind] values this type allows, or null for any.
  List<String>? get workKinds => switch (this) {
        book => ['book'],
        screen => ['film', 'show'],
        audio => ['music', 'podcast'],
        game => ['game'],
        _ => null,
      };
}

String _s(Object? v) => v?.toString().trim() ?? '';
List<String> _strings(Object? v) => v is List ? [for (final e in v) if (_s(e).isNotEmpty) _s(e)] : [];
List<int> _ints(Object? v) => v is List ? v.whereType<num>().map((e) => e.toInt()).toList() : [];
List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
double? _double(Object? v) => v is num ? v.toDouble() : double.tryParse(_s(v));

class Ingredient {
  final String name, quantity, unit;
  Ingredient({required this.name, this.quantity = '', this.unit = ''});

  Map<String, dynamic> toMap() => {'name': name, 'quantity': quantity, 'unit': unit};
  factory Ingredient.fromMap(Map<String, dynamic> m) =>
      Ingredient(name: _s(m['name']), quantity: _s(m['quantity']), unit: _s(m['unit']));

  @override
  String toString() => [quantity, unit, name].where((s) => s.isNotEmpty).join(' ');
}

class Variation {
  final String name;
  final List<Ingredient> ingredients;
  final List<String> steps;
  final List<int> completedSteps;
  Variation({required this.name, this.ingredients = const [], this.steps = const [], this.completedSteps = const []});

  Variation copyWith({List<int>? completedSteps}) =>
      Variation(name: name, ingredients: ingredients, steps: steps, completedSteps: completedSteps ?? this.completedSteps);

  Map<String, dynamic> toMap() => {
        'name': name,
        'ingredients': [for (final i in ingredients) i.toMap()],
        'steps': steps,
        'completedSteps': completedSteps,
      };
  factory Variation.fromMap(Map<String, dynamic> m) => Variation(
        name: _s(m['name']).isEmpty ? 'Original' : _s(m['name']),
        ingredients: [for (final i in _maps(m['ingredients'])) Ingredient.fromMap(i)]
          ..removeWhere((i) => i.name.isEmpty),
        steps: _strings(m['steps']),
        completedSteps: _ints(m['completedSteps']),
      );
}

class Recipe {
  /// Meal type: Breakfast, Mains, Sides, Desserts, Drinks or Snacks.
  final String category;
  static const categories = ['Breakfast', 'Mains', 'Sides', 'Desserts', 'Drinks', 'Snacks'];
  final String servings;
  final List<String> equipment;
  final List<Variation> variations;
  Recipe({this.category = '', this.servings = '', this.equipment = const [], required this.variations});

  Recipe copyWith({List<Variation>? variations}) =>
      Recipe(category: category, servings: servings, equipment: equipment, variations: variations ?? this.variations);

  Map<String, dynamic> toMap() => {
        'category': category,
        'servings': servings,
        'equipment': equipment,
        'variations': [for (final v in variations) v.toMap()],
      };

  /// Null when no variation has ingredients or steps.
  static Recipe? fromMap(Object? m) {
    if (m is! Map) return null;
    final variations = [for (final v in _maps(m['variations'])) Variation.fromMap(v)]
      ..removeWhere((v) => v.ingredients.isEmpty && v.steps.isEmpty);
    if (variations.isEmpty) return null;
    return Recipe(
      category: _s(m['category']),
      servings: _s(m['servings']),
      equipment: _strings(m['equipment']),
      variations: variations,
    );
  }
}

class Place {
  final String name, address, city, country;

  /// Eat & drink, Sights, Outdoors or Activities.
  final String kind;

  /// Each [kind] with its emoji.
  static const kindIcons = {'Eat & drink': '🍽️', 'Sights': '🏛️', 'Outdoors': '🌳', 'Activities': '🎟️'};

  /// [kind] as chips and lists show it.
  static String kindLabel(String kind) => kindIcons.containsKey(kind) ? '${kindIcons[kind]} $kind' : kind;

  /// What to order or do there.
  final String tip;
  final double? latitude, longitude;
  Place({
    required this.name,
    this.address = '',
    this.city = '',
    this.country = '',
    this.kind = '',
    this.tip = '',
    this.latitude,
    this.longitude,
  });

  bool get onMap => latitude != null && longitude != null;

  Place withCoordinates(double lat, double lng) => Place(
      name: name, address: address, city: city, country: country, kind: kind, tip: tip, latitude: lat, longitude: lng);

  String get mapsUrl =>
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent([name, address, city].where((s) => s.isNotEmpty).join(', '))}';

  Map<String, dynamic> toMap() => {
        'name': name,
        'address': address,
        'city': city,
        'country': country,
        'kind': kind,
        'tip': tip,
        'latitude': latitude,
        'longitude': longitude,
      };
  factory Place.fromMap(Map<String, dynamic> m) => Place(
        name: _s(m['name']),
        address: _s(m['address']),
        city: _s(m['city']),
        country: _s(m['country']),
        kind: _s(m['kind']),
        tip: _s(m['tip']),
        latitude: _double(m['latitude']),
        longitude: _double(m['longitude']),
      );
}

class Exercise {
  final String name, sets, reps, duration, rest, notes;
  Exercise({required this.name, this.sets = '', this.reps = '', this.duration = '', this.rest = '', this.notes = ''});

  /// "3 × 12 · rest 60 s", leaving out what is unknown.
  String get dose => [
        if (sets.isNotEmpty && reps.isNotEmpty) '$sets × $reps' else if (sets.isNotEmpty) '$sets sets' else if (reps.isNotEmpty) '$reps reps',
        if (duration.isNotEmpty) duration,
        if (rest.isNotEmpty) 'rest $rest',
      ].join(' · ');

  Map<String, dynamic> toMap() =>
      {'name': name, 'sets': sets, 'reps': reps, 'duration': duration, 'rest': rest, 'notes': notes};
  factory Exercise.fromMap(Map<String, dynamic> m) => Exercise(
        name: _s(m['name']),
        sets: _s(m['sets']),
        reps: _s(m['reps']),
        duration: _s(m['duration']),
        rest: _s(m['rest']),
        notes: _s(m['notes']),
      );
}

class Workout {
  /// What it trains: Full body, Legs, Core, Cardio, Mobility…
  final String focus;
  static const focuses = ['Full body', 'Upper body', 'Legs', 'Core', 'Cardio', 'Mobility'];
  final List<String> equipment;
  final List<Exercise> exercises;
  final List<int> completed;
  Workout({this.focus = '', this.equipment = const [], required this.exercises, this.completed = const []});

  Workout copyWith({List<int>? completed}) =>
      Workout(focus: focus, equipment: equipment, exercises: exercises, completed: completed ?? this.completed);

  Map<String, dynamic> toMap() => {
        'focus': focus,
        'equipment': equipment,
        'exercises': [for (final e in exercises) e.toMap()],
        'completed': completed,
      };

  /// Null when there are no exercises.
  static Workout? fromMap(Object? m) {
    if (m is! Map) return null;
    final exercises = [for (final e in _maps(m['exercises'])) Exercise.fromMap(e)]..removeWhere((e) => e.name.isEmpty);
    if (exercises.isEmpty) return null;
    return Workout(
      focus: _s(m['focus']),
      equipment: _strings(m['equipment']),
      exercises: exercises,
      completed: _ints(m['completed']),
    );
  }
}

class Event {
  final String name, time, place, link, price;

  /// Dates are only set when the post states them.
  final DateTime? start, end;
  Event({required this.name, this.start, this.end, this.time = '', this.place = '', this.link = '', this.price = ''});

  /// Past once its last day is over. Events without a date never are.
  bool get isPast {
    final last = end ?? start;
    if (last == null) return false;
    final now = DateTime.now();
    return last.isBefore(DateTime(now.year, now.month, now.day));
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'start': start == null ? '' : _date(start!),
        'end': end == null ? '' : _date(end!),
        'time': time,
        'place': place,
        'link': link,
        'price': price,
      };
  factory Event.fromMap(Map<String, dynamic> m) => Event(
        name: _s(m['name']),
        start: DateTime.tryParse(_s(m['start'])),
        end: DateTime.tryParse(_s(m['end'])),
        time: _s(m['time']),
        place: _s(m['place']),
        link: _s(m['link']),
        price: _s(m['price']),
      );
}

String _date(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A book, film, show, album, podcast or game.
class Work {
  /// Each kind with its emoji and its plural name.
  static const kindInfo = {
    'book': ('📖', 'Books'),
    'film': ('🎬', 'Films'),
    'show': ('📺', 'Shows'),
    'music': ('🎵', 'Music'),
    'podcast': ('🎙️', 'Podcasts'),
    'game': ('🎮', 'Games'),
  };
  static final kinds = kindInfo.keys.toList();

  final String kind, name, creator, year, why;
  final bool done;
  Work({required this.kind, required this.name, this.creator = '', this.year = '', this.why = '', this.done = false});

  Work copyWith({bool? done}) => Work(kind: kind, name: name, creator: creator, year: year, why: why, done: done ?? this.done);

  Map<String, dynamic> toMap() =>
      {'kind': kind, 'name': name, 'creator': creator, 'year': year, 'why': why, 'done': done};
  factory Work.fromMap(Map<String, dynamic> m) {
    final kind = _s(m['kind']).toLowerCase();
    return Work(
      kind: kinds.contains(kind) ? kind : 'book',
      name: _s(m['name']),
      creator: _s(m['creator']),
      year: _s(m['year']),
      why: _s(m['why']),
      done: m['done'] == true || m['done'] == 1,
    );
  }
}

const Object _keep = Object();

class Item {
  final int? id;
  final String title, summary;
  final String? creator, sourceUrl, origin, thumbnail, caption, transcript, note;
  final List<String> media;
  final DateTime createdAt;
  final Set<int> collectionIds;

  final Recipe? recipe;
  final List<Place> places;
  final Workout? workout;
  final List<Event> events;
  final List<Work> works;

  Item({
    this.id,
    required this.title,
    this.summary = '',
    this.creator,
    this.sourceUrl,
    this.origin,
    this.thumbnail,
    this.caption,
    this.transcript,
    this.note,
    this.media = const [],
    required this.createdAt,
    this.collectionIds = const {},
    this.recipe,
    this.places = const [],
    this.workout,
    this.events = const [],
    this.works = const [],
  });

  Set<Section> get sections => {
        if (recipe != null) Section.recipe,
        if (places.isNotEmpty) Section.place,
        if (workout != null) Section.workout,
        if (events.isNotEmpty) Section.event,
        if (works.isNotEmpty) Section.work,
      };

  /// The values the library can narrow [section] down by.
  Set<String> facets(Section section) => switch (section) {
        Section.recipe => {if (recipe != null && recipe!.category.isNotEmpty) recipe!.category},
        Section.place => {for (final p in places) if (p.city.isNotEmpty) p.city},
        Section.workout => {if (workout != null && workout!.focus.isNotEmpty) workout!.focus},
        Section.event => {for (final e in events) e.isPast ? 'Past' : 'Upcoming'},
        Section.work => {for (final w in works) w.kind},
      };

  /// Everything search looks through.
  String get searchText => [
        title,
        summary,
        creator,
        note,
        caption,
        transcript,
        for (final v in recipe?.variations ?? <Variation>[]) ...v.ingredients.map((i) => i.name),
        for (final p in places) '${p.name} ${p.city} ${p.tip}',
        for (final e in workout?.exercises ?? <Exercise>[]) e.name,
        for (final e in events) '${e.name} ${e.place}',
        for (final w in works) '${w.name} ${w.creator}',
      ].whereType<String>().join('\n').toLowerCase();

  /// Changes the given fields. Pass null to clear a nullable one.
  Item copyWith({
    int? id,
    String? title,
    String? summary,
    Object? creator = _keep,
    Object? sourceUrl = _keep,
    Object? origin = _keep,
    Object? thumbnail = _keep,
    Object? caption = _keep,
    Object? transcript = _keep,
    Object? note = _keep,
    List<String>? media,
    DateTime? createdAt,
    Set<int>? collectionIds,
    Object? recipe = _keep,
    List<Place>? places,
    Object? workout = _keep,
    List<Event>? events,
    List<Work>? works,
  }) {
    T pick<T>(Object? v, T current) => identical(v, _keep) ? current : v as T;
    return Item(
      id: id ?? this.id,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      creator: pick(creator, this.creator),
      sourceUrl: pick(sourceUrl, this.sourceUrl),
      origin: pick(origin, this.origin),
      thumbnail: pick(thumbnail, this.thumbnail),
      caption: pick(caption, this.caption),
      transcript: pick(transcript, this.transcript),
      note: pick(note, this.note),
      media: media ?? this.media,
      createdAt: createdAt ?? this.createdAt,
      collectionIds: collectionIds ?? this.collectionIds,
      recipe: pick(recipe, this.recipe),
      places: places ?? this.places,
      workout: pick(workout, this.workout),
      events: events ?? this.events,
      works: works ?? this.works,
    );
  }

  /// The row stored in the items table. Collections live in their own table.
  Map<String, Object?> toRow() => {
        'id': id,
        'title': title,
        'summary': summary,
        'creator': creator,
        'sourceUrl': sourceUrl,
        'origin': origin,
        'thumbnail': thumbnail,
        'caption': caption,
        'transcript': transcript,
        'note': note,
        'media': jsonEncode(media),
        'createdAt': createdAt.toIso8601String(),
        'recipe': recipe == null ? null : jsonEncode(recipe!.toMap()),
        'places': jsonEncode([for (final p in places) p.toMap()]),
        'workout': workout == null ? null : jsonEncode(workout!.toMap()),
        'events': jsonEncode([for (final e in events) e.toMap()]),
        'works': jsonEncode([for (final w in works) w.toMap()]),
      };

  factory Item.fromRow(Map<String, Object?> r, {Set<int> collectionIds = const {}}) {
    Object? json(String key) => r[key] == null ? null : jsonDecode(r[key] as String);
    return Item(
      id: r['id'] as int?,
      title: r['title'] as String,
      summary: r['summary'] as String? ?? '',
      creator: r['creator'] as String?,
      sourceUrl: r['sourceUrl'] as String?,
      origin: r['origin'] as String?,
      thumbnail: r['thumbnail'] as String?,
      caption: r['caption'] as String?,
      transcript: r['transcript'] as String?,
      note: r['note'] as String?,
      media: _strings(json('media')),
      createdAt: DateTime.parse(r['createdAt'] as String),
      collectionIds: collectionIds,
      recipe: Recipe.fromMap(json('recipe')),
      places: [for (final m in _maps(json('places'))) Place.fromMap(m)],
      workout: Workout.fromMap(json('workout')),
      events: [for (final m in _maps(json('events'))) Event.fromMap(m)],
      works: [for (final m in _maps(json('works'))) Work.fromMap(m)],
    );
  }
}

class Collection {
  final int? id;
  final String name, emoji;
  Collection({this.id, required this.name, this.emoji = '📁'});

  Map<String, Object?> toRow() => {'id': id, 'name': name, 'emoji': emoji};
  factory Collection.fromRow(Map<String, Object?> r) =>
      Collection(id: r['id'] as int, name: r['name'] as String, emoji: r['emoji'] as String);
}
