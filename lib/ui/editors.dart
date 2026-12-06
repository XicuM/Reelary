import 'package:flutter/material.dart';

import '../models/item.dart';
import '../services/cooklang.dart';
import '../services/geocoding_service.dart';

class _Field {
  final String key, label, hint;
  final IconData? icon;
  final bool multiline, date, optional;

  /// Sits beside the next half field, for short values such as sets and reps.
  final bool half;

  /// A fixed set of values to pick from, by value, with how each shows.
  final Map<String, String>? options;
  const _Field(this.key, this.label,
      {this.hint = '',
      this.icon,
      this.multiline = false,
      this.date = false,
      this.optional = true,
      this.half = false,
      this.options});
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
        [
          _Field('category', 'Meal', options: {for (final c in Recipe.categories) c: c}),
          const _Field('servings', 'Servings', icon: Icons.people_outline),
          const _Field('equipment', 'Equipment', hint: 'Separate with commas', icon: Icons.blender_outlined),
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
        const [
          _Field('name', 'Variation', icon: Icons.restaurant_menu, hint: 'Leave empty for the original'),
          _Field('text', 'Steps', hint: _cooklangHint, multiline: true),
        ],
        'variation',
      ),
    Section.place => (
        'Places',
        <String, String>{},
        const <_Field>[],
        [for (final p in item.places) p.toMap()],
        [
          const _Field('name', 'Name', icon: Icons.storefront_outlined),
          _Field('kind', 'Kind', options: {for (final k in Place.kindIcons.keys) k: Place.kindLabel(k)}),
          const _Field('tip', 'What to order or do', icon: Icons.lightbulb_outline),
          const _Field('address', 'Address', icon: Icons.place_outlined),
          const _Field('city', 'City', icon: Icons.location_city, half: true),
          const _Field('country', 'Country', icon: Icons.flag_outlined, half: true),
        ],
        'place',
      ),
    Section.workout => (
        'Workout',
        {'focus': item.workout?.focus ?? '', 'equipment': item.workout?.equipment.join(', ') ?? ''},
        [
          _Field('focus', 'Focus', options: {for (final f in Workout.focuses) f: f}),
          const _Field('equipment', 'Equipment', hint: 'Separate with commas', icon: Icons.fitness_center),
        ],
        [for (final e in item.workout?.exercises ?? <Exercise>[]) e.toMap()],
        const [
          _Field('name', 'Exercise', icon: Icons.directions_run),
          _Field('sets', 'Sets', icon: Icons.layers_outlined, half: true),
          _Field('reps', 'Reps', icon: Icons.repeat, half: true),
          _Field('duration', 'Duration', icon: Icons.timer_outlined, half: true),
          _Field('rest', 'Rest', icon: Icons.hourglass_empty, half: true),
          _Field('notes', 'Notes', icon: Icons.notes),
        ],
        'exercise',
      ),
    Section.event => (
        'Events',
        <String, String>{},
        const <_Field>[],
        [for (final e in item.events) e.toMap()],
        const [
          _Field('name', 'Name', icon: Icons.celebration_outlined),
          _Field('start', 'Starts', date: true, half: true),
          _Field('end', 'Ends', date: true, half: true),
          _Field('time', 'Time', icon: Icons.schedule, half: true),
          _Field('price', 'Price', icon: Icons.sell_outlined, half: true),
          _Field('place', 'Where', icon: Icons.place_outlined),
          _Field('link', 'Link', icon: Icons.link),
        ],
        'event',
      ),
    Section.work => (
        'Watch & read',
        <String, String>{},
        const <_Field>[],
        [for (final w in item.works) w.toMap()],
        [
          _Field('kind', 'Kind', optional: false, options: {
            for (final MapEntry(key: k, value: (emoji, _)) in Work.kindInfo.entries)
              k: '$emoji ${k[0].toUpperCase()}${k.substring(1)}',
          }),
          const _Field('name', 'Title', icon: Icons.title),
          const _Field('creator', 'By', icon: Icons.person_outline, half: true),
          const _Field('year', 'Year', icon: Icons.event_outlined, half: true),
          const _Field('why', 'Why save it', icon: Icons.notes),
        ],
        'title',
      ),
  };

  final result = await Navigator.push<(Map<String, String>, List<Map<String, dynamic>>)>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _Editor(
        title: '${section.icon} ${entries.isEmpty ? 'New' : 'Edit'} ${title.toLowerCase()}',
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
        title: 'Edit details',
        header: {'title': item.title, 'summary': item.summary, 'creator': item.creator ?? '', 'note': item.note ?? ''},
        headerFields: const [
          _Field('title', 'Title', icon: Icons.title),
          _Field('creator', 'Creator', icon: Icons.person_outline),
          _Field('summary', 'Summary', icon: Icons.short_text, multiline: true),
          _Field('note', 'My note', icon: Icons.sticky_note_2_outlined, multiline: true, hint: 'Only you see this'),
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

  // The entry whose first field takes the keyboard: a fresh one when adding.
  late int? _focus = widget.entries.length == 1 && widget.entries.first.isEmpty ? 0 : null;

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

  Widget _field(_Field f, TextEditingController c, {bool autofocus = false}) {
    final options = f.options;
    if (options != null) {
      // A value from before, such as a typo, stays pickable.
      final all = {...options, if (c.text.isNotEmpty && !options.containsKey(c.text)) c.text: c.text};
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(f.label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final MapEntry(key: value, value: label) in all.entries)
                  ChoiceChip(
                    label: Text(label),
                    selected: c.text == value,
                    // Tapping the picked one again clears an optional field.
                    onSelected: (on) => setState(() => c.text = on ? value : (f.optional ? '' : value)),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        autofocus: autofocus,
        readOnly: f.date,
        minLines: f.multiline ? 4 : 1,
        maxLines: f.multiline ? null : 1,
        textCapitalization: TextCapitalization.sentences,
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
          border: const OutlineInputBorder(),
          alignLabelWithHint: f.multiline,
          prefixIcon: f.date ? const Icon(Icons.calendar_today_outlined) : (f.icon == null ? null : Icon(f.icon)),
          helperText: f.hint.isEmpty ? null : f.hint,
          helperMaxLines: 2,
          suffixIcon: f.date && c.text.isNotEmpty
              ? IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => setState(() => c.clear()))
              : null,
        ),
      ),
    );
  }

  /// [fields] in order, with each pair of half fields side by side.
  List<Widget> _fields(List<_Field> fields, Map<String, TextEditingController> controllers, {bool focus = false}) {
    final firstText = fields.where((f) => f.options == null).firstOrNull;
    Widget one(_Field f) => _field(f, controllers[f.key]!, autofocus: focus && f == firstText);
    return [
      for (var i = 0; i < fields.length; i++)
        if (fields[i].half && i + 1 < fields.length && fields[i + 1].half)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Expanded(child: one(fields[i])), const SizedBox(width: 12), Expanded(child: one(fields[++i]))],
          )
        else
          one(fields[i]),
    ];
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
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(onPressed: _done, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        children: [
          ..._fields(widget.headerFields, _header),
          if (widget.headerFields.isNotEmpty && widget.entryFields.isNotEmpty) const SizedBox(height: 8),
          for (var i = 0; i < _entries.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              color: Colors.transparent,
              // The app's card theme has no border: draw one to set entries apart.
              shape: RoundedRectangleBorder(
                side: BorderSide(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                child: Column(
                  children: [
                    // A lone entry needs no name or delete: clearing it removes it.
                    if (_entries.length > 1)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              switch (_entries[i].$2['name']?.text.trim()) {
                                final String name when name.isNotEmpty => name,
                                _ => '${widget.entryName[0].toUpperCase()}${widget.entryName.substring(1)} ${i + 1}',
                              },
                              style: theme.textTheme.titleSmall,
                              overflow: TextOverflow.ellipsis,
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
                    Padding(
                      padding: EdgeInsets.only(right: 12, top: _entries.length > 1 ? 4 : 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: _fields(widget.entryFields, _entries[i].$2, focus: i == _focus),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.entryFields.isNotEmpty)
            FilledButton.tonalIcon(
              onPressed: () => setState(() {
                _entries.add(({}, _controllers({})));
                _focus = _entries.length - 1;
              }),
              icon: const Icon(Icons.add),
              label: Text(_entries.isEmpty ? 'Add ${widget.entryName}' : 'Add another ${widget.entryName}'),
            ),
        ],
      ),
    );
  }
}
