import 'package:flutter/material.dart';

import '../models/item.dart';
import '../services/cooklang.dart';
import '../services/geocoding_service.dart';

class _Field {
  final String key, label, hint;
  final bool multiline, date, optional;

  /// A fixed set of values to pick from, instead of typing.
  final List<String>? options;
  const _Field(this.key, this.label,
      {this.hint = '', this.multiline = false, this.date = false, this.optional = true, this.options});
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
          _Field('category', 'Meal', options: Recipe.categories),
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
        [
          _Field('name', 'Name'),
          _Field('tip', 'What to order or do'),
          _Field('kind', 'Kind', options: Place.kindIcons.keys.toList()),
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
          _Field('focus', 'Focus', options: Workout.focuses),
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
          _Field('start', 'Starts', date: true),
          _Field('end', 'Ends', date: true),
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
        [
          _Field('name', 'Title'),
          _Field('kind', 'Kind', options: Work.kinds, optional: false),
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

  // Everything typed so far, to tell whether leaving would lose changes.
  String _snapshot() => [
        for (final c in _header.values) c.text,
        for (final e in _entries) [for (final c in e.$2.values) c.text].join('\u0000'),
      ].join('\u0001');
  late final String _initial = _snapshot();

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

  Widget _field(_Field f, TextEditingController c) {
    final options = f.options;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: options != null
          ? DropdownButtonFormField<String>(
              key: ObjectKey(c),
              // A value from before, such as a typo, stays pickable.
              initialValue: c.text,
              decoration: InputDecoration(labelText: f.label),
              items: [
                if (f.optional) const DropdownMenuItem(value: '', child: Text('None')),
                for (final o in [...options, if (c.text.isNotEmpty && !options.contains(c.text)) c.text])
                  DropdownMenuItem(value: o, child: Text(o)),
              ],
              onChanged: (v) => setState(() => c.text = v ?? ''),
            )
          : TextField(
              controller: c,
              readOnly: f.date,
              minLines: f.multiline ? 4 : 1,
              maxLines: f.multiline ? null : 1,
              onChanged: (_) => setState(() {}),
              onTap: f.date
                  ? () async {
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.tryParse(c.text) ?? now,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() => c.text = picked.toIso8601String().substring(0, 10));
                      }
                    }
                  : null,
              decoration: InputDecoration(
                labelText: f.label,
                helperText: f.hint.isEmpty ? null : f.hint,
                helperMaxLines: 2,
                suffixIcon: !f.date
                    ? null
                    : c.text.isEmpty
                        ? const Icon(Icons.calendar_today_outlined)
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => c.clear()),
                          ),
              ),
            ),
    );
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard changes?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Discard')),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _snapshot() == _initial,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: _scaffold(),
    );
  }

  Widget _scaffold() {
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
