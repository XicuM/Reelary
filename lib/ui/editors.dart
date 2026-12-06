import 'package:flutter/material.dart';

import '../models/item.dart';
import '../services/cooklang.dart';
import '../services/geocoding_service.dart';

class _Field {
  final String key, label, hint;
  final bool multiline;
  const _Field(this.key, this.label, {this.hint = '', this.multiline = false});
}

const _cooklangHint = 'One step per paragraph. Mark ingredients as @flour{200%g} or @salt.';

/// Opens the editor for [section] of [item] and returns the changed item, or
/// null when cancelled. Removing every entry removes the section.
Future<Item?> editSection(BuildContext context, Section section, Item item) async {
  final (title, header, headerFields, entries, entryFields, entryName) = switch (section) {
    Section.recipe => (
        'Recipe',
        {
          'category': item.recipe?.category ?? '',
          'servings': item.recipe?.servings ?? '',
          'equipment': item.recipe?.equipment.join(', ') ?? '',
        },
        const [
          _Field('category', 'Meal', hint: 'Breakfast, Mains, Sides, Desserts, Drinks or Snacks'),
          _Field('servings', 'Servings'),
          _Field('equipment', 'Equipment', hint: 'Separate with commas'),
        ],
        [
          for (final v in item.recipe?.variations ?? <Variation>[])
            <String, dynamic>{
              'name': v.name,
              'text': writeCooklang(meta: {}, steps: v.steps, ingredients: v.ingredients)
                  .replaceFirst(RegExp(r'^---\n[\s\S]*?\n---\n\n'), '')
                  .trim(),
            },
        ],
        const [_Field('name', 'Variation'), _Field('text', 'Steps', hint: _cooklangHint, multiline: true)],
        'variation',
      ),
    Section.place => (
        'Places',
        <String, String>{},
        const <_Field>[],
        [for (final p in item.places) p.toMap()],
        const [
          _Field('name', 'Name'),
          _Field('tip', 'What to order or do'),
          _Field('kind', 'Kind', hint: 'Eat & drink, Sights, Outdoors or Activities'),
          _Field('address', 'Address'),
          _Field('city', 'City'),
          _Field('country', 'Country'),
        ],
        'place',
      ),
    Section.workout => (
        'Workout',
        {'focus': item.workout?.focus ?? '', 'equipment': item.workout?.equipment.join(', ') ?? ''},
        const [
          _Field('focus', 'Focus', hint: 'Full body, Upper body, Legs, Core, Cardio or Mobility'),
          _Field('equipment', 'Equipment', hint: 'Separate with commas'),
        ],
        [for (final e in item.workout?.exercises ?? <Exercise>[]) e.toMap()],
        const [
          _Field('name', 'Exercise'),
          _Field('sets', 'Sets'),
          _Field('reps', 'Reps'),
          _Field('duration', 'Duration'),
          _Field('rest', 'Rest'),
          _Field('notes', 'Notes'),
        ],
        'exercise',
      ),
    Section.event => (
        'Events',
        <String, String>{},
        const <_Field>[],
        [for (final e in item.events) e.toMap()],
        const [
          _Field('name', 'Name'),
          _Field('start', 'Starts', hint: 'YYYY-MM-DD'),
          _Field('end', 'Ends', hint: 'YYYY-MM-DD'),
          _Field('time', 'Time'),
          _Field('place', 'Where'),
          _Field('price', 'Price'),
          _Field('link', 'Link'),
        ],
        'event',
      ),
    Section.work => (
        'Watch & read',
        <String, String>{},
        const <_Field>[],
        [for (final w in item.works) w.toMap()],
        const [
          _Field('name', 'Title'),
          _Field('kind', 'Kind', hint: 'book, film, show, music, podcast or game'),
          _Field('creator', 'By'),
          _Field('year', 'Year'),
          _Field('why', 'Why'),
        ],
        'title',
      ),
  };

  final result = await Navigator.push<(Map<String, String>, List<Map<String, dynamic>>)>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _Editor(
        title: title,
        header: header,
        headerFields: headerFields,
        entries: entries.isEmpty ? [<String, dynamic>{}] : entries,
        entryFields: entryFields,
        entryName: entryName,
        // Coordinates belong to the old name and address.
        resetOnChange: section == Section.place ? const ['latitude', 'longitude'] : const [],
      ),
    ),
  );
  if (result == null) return null;
  final (h, e) = result;
  List<String> list(String? s) => (s ?? '').split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

  switch (section) {
    case Section.recipe:
      final variations = [
        for (final m in e)
          () {
            final doc = parseCooklang(m['text'] as String? ?? '');
            return Variation(
              name: (m['name'] as String? ?? '').isEmpty ? 'Original' : m['name'] as String,
              ingredients: doc.ingredients,
              steps: doc.steps,
            );
          }(),
      ]..removeWhere((v) => v.ingredients.isEmpty && v.steps.isEmpty);
      return item.copyWith(
        recipe: variations.isEmpty
            ? null
            : Recipe(category: h['category']!, servings: h['servings']!, equipment: list(h['equipment']), variations: variations),
      );
    case Section.place:
      final geocoding = GeocodingService();
      return item.copyWith(places: [
        for (final p in e.map(Place.fromMap).where((p) => p.name.isNotEmpty))
          p.onMap ? p : await geocoding.locate(p) ?? p,
      ]);
    case Section.workout:
      return item.copyWith(
        workout: Workout.fromMap({
          'focus': h['focus'],
          'equipment': list(h['equipment']),
          'exercises': e,
          'completed': item.workout?.completed ?? [],
        }),
      );
    case Section.event:
      return item.copyWith(events: e.map(Event.fromMap).where((x) => x.name.isNotEmpty).toList());
    case Section.work:
      return item.copyWith(works: e.map(Work.fromMap).where((x) => x.name.isNotEmpty).toList());
  }
}

/// Opens the editor for an item's title, summary, creator and note.
Future<Item?> editDetails(BuildContext context, Item item) async {
  final result = await Navigator.push<(Map<String, String>, List<Map<String, dynamic>>)>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _Editor(
        title: 'Details',
        header: {'title': item.title, 'summary': item.summary, 'creator': item.creator ?? '', 'note': item.note ?? ''},
        headerFields: const [
          _Field('title', 'Title'),
          _Field('summary', 'Summary', multiline: true),
          _Field('creator', 'Creator'),
          _Field('note', 'My note', multiline: true),
        ],
        entries: const [],
        entryFields: const [],
        entryName: '',
      ),
    ),
  );
  if (result == null) return null;
  final h = result.$1;
  String? orNull(String s) => s.isEmpty ? null : s;
  return item.copyWith(
    title: h['title']!.isEmpty ? item.title : h['title'],
    summary: h['summary'],
    creator: orNull(h['creator']!),
    note: orNull(h['note']!),
  );
}

class _Editor extends StatefulWidget {
  final String title, entryName;
  final Map<String, String> header;
  final List<_Field> headerFields, entryFields;
  final List<Map<String, dynamic>> entries;
  final List<String> resetOnChange;

  const _Editor({
    required this.title,
    required this.header,
    required this.headerFields,
    required this.entries,
    required this.entryFields,
    required this.entryName,
    this.resetOnChange = const [],
  });

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final Map<String, TextEditingController> _header = {
    for (final f in widget.headerFields) f.key: TextEditingController(text: widget.header[f.key]),
  };
  late final List<(Map<String, dynamic>, Map<String, TextEditingController>)> _entries = [
    for (final e in widget.entries) (e, _controllers(e)),
  ];

  Map<String, TextEditingController> _controllers(Map<String, dynamic> e) => {
        for (final f in widget.entryFields) f.key: TextEditingController(text: e[f.key]?.toString() ?? ''),
      };

  @override
  void dispose() {
    for (final c in [..._header.values, for (final e in _entries) ...e.$2.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    final entries = [
      for (final (original, controllers) in _entries)
        () {
          final changed = controllers.entries.any((c) => c.value.text.trim() != (original[c.key]?.toString() ?? ''));
          return {
            ...original,
            if (changed) for (final k in widget.resetOnChange) k: null,
            for (final c in controllers.entries) c.key: c.value.text.trim(),
          };
        }(),
    ];
    Navigator.pop(context, ({for (final h in _header.entries) h.key: h.value.text.trim()}, entries));
  }

  Widget _field(_Field f, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          minLines: f.multiline ? 4 : 1,
          maxLines: f.multiline ? null : 1,
          decoration: InputDecoration(labelText: f.label, helperText: f.hint.isEmpty ? null : f.hint, helperMaxLines: 2),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Edit ${widget.title.toLowerCase()}'),
        actions: [TextButton(onPressed: _done, child: const Text('Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final f in widget.headerFields) _field(f, _header[f.key]!),
          for (var i = 0; i < _entries.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Column(children: [for (final f in widget.entryFields) _field(f, _entries[i].$2[f.key]!)]),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove ${widget.entryName}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => setState(() {
                        for (final c in _entries.removeAt(i).$2.values) {
                          c.dispose();
                        }
                      }),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.entryFields.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => setState(() => _entries.add(({}, _controllers({})))),
              icon: const Icon(Icons.add),
              label: Text('Add ${widget.entryName}'),
            ),
        ],
      ),
    );
  }
}
