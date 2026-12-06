import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/item.dart';
import 'map_screen.dart';

void _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

String _join(List<String> parts) => parts.where((s) => s.isNotEmpty).join(' · ');

/// The body of [section] for [item]. Ticking things off calls [onChange].
Widget sectionBody(Section section, Item item, ValueChanged<Item> onChange) => switch (section) {
      Section.recipe => _RecipeBody(item: item, onChange: onChange),
      Section.place => _PlacesBody(item: item),
      Section.workout => _WorkoutBody(item: item, onChange: onChange),
      Section.event => _EventsBody(item: item),
      Section.work => _WorksBody(item: item, onChange: onChange),
    };

class _RecipeBody extends StatefulWidget {
  final Item item;
  final ValueChanged<Item> onChange;
  const _RecipeBody({required this.item, required this.onChange});

  @override
  State<_RecipeBody> createState() => _RecipeBodyState();
}

class _RecipeBodyState extends State<_RecipeBody> {
  int _variation = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recipe = widget.item.recipe!;
    final index = _variation.clamp(0, recipe.variations.length - 1);
    final v = recipe.variations[index];
    final info = _join([
      recipe.category,
      if (recipe.servings.isNotEmpty) 'Serves ${recipe.servings}',
      recipe.equipment.join(', '),
    ]);

    void toggle(int step) {
      final done = {...v.completedSteps};
      done.contains(step) ? done.remove(step) : done.add(step);
      final variations = [...recipe.variations]..[index] = v.copyWith(completedSteps: done.toList()..sort());
      widget.onChange(widget.item.copyWith(recipe: recipe.copyWith(variations: variations)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info.isNotEmpty) Text(info, style: theme.textTheme.bodySmall),
        if (recipe.variations.length > 1)
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < recipe.variations.length; i++)
                ChoiceChip(
                  label: Text(recipe.variations[i].name),
                  selected: i == index,
                  onSelected: (_) => setState(() => _variation = i),
                ),
            ],
          ),
        const SizedBox(height: 12),
        Text('Ingredients', style: theme.textTheme.titleSmall),
        for (final ingredient in v.ingredients)
          Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text('•  $ingredient')),
        const SizedBox(height: 12),
        Text('Steps', style: theme.textTheme.titleSmall),
        for (var i = 0; i < v.steps.length; i++)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: v.completedSteps.contains(i),
            onChanged: (_) => toggle(i),
            title: Text(
              '${i + 1}. ${v.steps[i]}',
              style: v.completedSteps.contains(i)
                  ? TextStyle(color: theme.colorScheme.outline, decoration: TextDecoration.lineThrough)
                  : null,
            ),
          ),
        if (v.completedSteps.isNotEmpty)
          TextButton(
            onPressed: () {
              final variations = [...recipe.variations]..[index] = v.copyWith(completedSteps: []);
              widget.onChange(widget.item.copyWith(recipe: recipe.copyWith(variations: variations)));
            },
            child: const Text('Start over'),
          ),
      ],
    );
  }
}

class _PlacesBody extends StatelessWidget {
  final Item item;
  const _PlacesBody({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final place in item.places)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(place.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_join([place.kind, place.city, place.country]).isNotEmpty)
                  Text(_join([place.kind, place.city, place.country]), style: theme.textTheme.bodySmall),
                if (place.tip.isNotEmpty) Text('👉 ${place.tip}'),
              ],
            ),
            trailing: IconButton(
              tooltip: 'Open in Maps',
              icon: const Icon(Icons.directions_outlined),
              onPressed: () => _open(place.mapsUrl),
            ),
          ),
        if ((Platform.isAndroid || Platform.isIOS) && item.places.any((p) => p.onMap))
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(appBar: AppBar(title: Text(item.title)), body: PlacesMap(items: [item])),
              ),
            ),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Show on map'),
          ),
      ],
    );
  }
}

class _WorkoutBody extends StatelessWidget {
  final Item item;
  final ValueChanged<Item> onChange;
  const _WorkoutBody({required this.item, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final workout = item.workout!;
    final info = _join([workout.focus, workout.equipment.join(', ')]);
    void set(List<int> completed) => onChange(item.copyWith(workout: workout.copyWith(completed: completed)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info.isNotEmpty) Text(info, style: theme.textTheme.bodySmall),
        for (var i = 0; i < workout.exercises.length; i++)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: workout.completed.contains(i),
            onChanged: (_) => set(workout.completed.contains(i)
                ? ([...workout.completed]..remove(i))
                : ([...workout.completed, i]..sort())),
            title: Text(workout.exercises[i].name),
            subtitle: Text(_join([workout.exercises[i].dose, workout.exercises[i].notes])),
          ),
        if (workout.completed.isNotEmpty) TextButton(onPressed: () => set([]), child: const Text('Start over')),
      ],
    );
  }
}

class _EventsBody extends StatelessWidget {
  final Item item;
  const _EventsBody({required this.item});

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String _day(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
  static String _ymd(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// A Google Calendar link that opens a new all-day event, prefilled.
  static String _calendarUrl(Event e) {
    final end = (e.end ?? e.start!).add(const Duration(days: 1));
    return Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': e.name,
      'dates': '${_ymd(e.start!)}/${_ymd(end)}',
      'location': e.place,
      'details': _join([e.time, e.price, e.link]),
    }).toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (final e in item.events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.name, style: e.isPast ? TextStyle(color: theme.colorScheme.outline) : null),
            subtitle: Text(_join([
              if (e.start != null)
                e.end == null || e.end == e.start ? _day(e.start!) : '${_day(e.start!)} – ${_day(e.end!)}',
              if (e.start == null) 'Date not given',
              e.time,
              e.place,
              e.price,
              if (e.isPast) 'Over',
            ])),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (e.link.isNotEmpty)
                  IconButton(tooltip: 'Open link', icon: const Icon(Icons.open_in_new), onPressed: () => _open(e.link)),
                if (e.start != null && !e.isPast)
                  IconButton(
                    tooltip: 'Add to calendar',
                    icon: const Icon(Icons.event_available_outlined),
                    onPressed: () => _open(_calendarUrl(e)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WorksBody extends StatelessWidget {
  final Item item;
  final ValueChanged<Item> onChange;
  const _WorksBody({required this.item, required this.onChange});

  static const _icons = {'book': '📖', 'film': '🎬', 'show': '📺', 'music': '🎵', 'podcast': '🎙️', 'game': '🎮'};

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < item.works.length; i++)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: item.works[i].done,
            onChanged: (done) =>
                onChange(item.copyWith(works: [...item.works]..[i] = item.works[i].copyWith(done: done ?? false))),
            title: Text('${_icons[item.works[i].kind]} ${item.works[i].name}'),
            subtitle: Text(_join([item.works[i].creator, item.works[i].year, item.works[i].why])),
            secondary: IconButton(
              tooltip: 'Search',
              icon: const Icon(Icons.search),
              onPressed: () => _open(Uri.https('www.google.com', '/search', {
                'q': _join([item.works[i].name, item.works[i].creator, item.works[i].kind]),
              }).toString()),
            ),
          ),
      ],
    );
  }
}
