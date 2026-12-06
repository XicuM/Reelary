import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/item.dart';
import '../providers/library_provider.dart';
import '../services/ingest.dart';
import 'editors.dart';
import 'sections.dart';
import 'video_player_screen.dart';

const _imageExtensions = ['.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif'];

class ItemScreen extends StatefulWidget {
  final int itemId;
  const ItemScreen({super.key, required this.itemId});

  @override
  State<ItemScreen> createState() => _ItemScreenState();
}

class _ItemScreenState extends State<ItemScreen> {
  bool _rereading = false;

  Future<void> _edit(Future<Item?> Function() editor) async {
    final changed = await editor();
    if (changed != null) await saveEdit(changed);
  }

  Future<void> _reread(Item item) async {
    final type = await showDialog<ContentType>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Read again as…'),
        children: [
          for (final t in ContentType.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, t),
              child: Text(t.section == null ? '${t.icon} Everything it finds' : '${t.icon} ${t.label} only'),
            ),
        ],
      ),
    );
    if (type == null) return;
    setState(() => _rereading = true);
    await ingest(item.media, type: type, replacing: item);
    if (mounted) setState(() => _rereading = false);
  }

  Future<void> _collections(Item item, List<Collection> all) async {
    final selected = {...item.collectionIds};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Collections'),
          content: all.isEmpty
              ? const Text('Create a collection from the menu on the library screen first.')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in all)
                      CheckboxListTile(
                        value: selected.contains(c.id),
                        title: Text('${c.emoji} ${c.name}'),
                        onChanged: (v) => setDialogState(() => v! ? selected.add(c.id!) : selected.remove(c.id)),
                      ),
                  ],
                ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            if (all.isNotEmpty) FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true) await saveEdit(item.copyWith(collectionIds: selected));
  }

  Future<void> _delete(Item item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this item?'),
        content: const Text('Its media files are deleted too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Navigator.pop(context);
    await deleteItem(item);
  }

  void _share(Item item) {
    final lines = [
      item.title,
      if (item.summary.isNotEmpty) item.summary,
      for (final v in item.recipe?.variations ?? <Variation>[]) ...[
        '',
        if ((item.recipe?.variations.length ?? 0) > 1) v.name,
        ...v.ingredients.map((i) => '• $i'),
        for (var i = 0; i < v.steps.length; i++) '${i + 1}. ${v.steps[i]}',
      ],
      for (final place in item.places) '📍 ${place.name}: ${place.mapsUrl}',
      for (final e in item.workout?.exercises ?? <Exercise>[]) '💪 ${e.name} ${e.dose}',
      for (final e in item.events) '📅 ${e.name}',
      for (final w in item.works) '🎬 ${w.name}${w.creator.isEmpty ? '' : ' (${w.creator})'}',
      if (item.sourceUrl != null) ...['', item.sourceUrl!],
    ];
    SharePlus.instance.share(ShareParams(text: lines.join('\n')));
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final item = library.item(widget.itemId);
    if (item == null) return Scaffold(appBar: AppBar());
    final theme = Theme.of(context);
    final missing = [for (final s in Section.values) if (!item.sections.contains(s)) s];
    final collections = library.collections.where((c) => item.collectionIds.contains(c.id)).toList();

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (item.media.isNotEmpty)
            IconButton(
              tooltip: 'Read again',
              icon: const Icon(Icons.auto_awesome),
              onPressed: _rereading ? null : () => _reread(item),
            ),
          IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined), onPressed: () => _share(item)),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'edit' => _edit(() => editDetails(context, item)),
              'collections' => _collections(item, library.collections),
              _ => _delete(item),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit details')),
              PopupMenuItem(value: 'collections', child: Text('Collections')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          if (_rereading) const LinearProgressIndicator(),
          if (item.media.isNotEmpty) _MediaStrip(item: item),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: theme.textTheme.headlineSmall),
                if (item.creator != null || item.sourceUrl != null)
                  Row(
                    children: [
                      if (item.creator != null) Text(item.creator!, style: theme.textTheme.bodyMedium),
                      const Spacer(),
                      if (item.sourceUrl != null)
                        TextButton.icon(
                          onPressed: () => launchUrl(Uri.parse(item.sourceUrl!), mode: LaunchMode.externalApplication),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text('Original post'),
                        ),
                    ],
                  ),
                if (item.summary.isNotEmpty) ...[const SizedBox(height: 8), Text(item.summary)],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final c in collections)
                      ActionChip(label: Text('${c.emoji} ${c.name}'), onPressed: () => _collections(item, library.collections)),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: Text(collections.isEmpty ? 'Add to collection' : 'Collections'),
                      onPressed: () => _collections(item, library.collections),
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final section in Section.values)
            if (item.sections.contains(section))
              Card(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('${section.icon} ${section.heading}', style: theme.textTheme.titleMedium)),
                          PopupMenuButton<String>(
                            onSelected: (v) => v == 'edit'
                                ? _edit(() => editSection(context, section, item))
                                : saveEdit(switch (section) {
                                    Section.recipe => item.copyWith(recipe: null),
                                    Section.place => item.copyWith(places: []),
                                    Section.workout => item.copyWith(workout: null),
                                    Section.event => item.copyWith(events: []),
                                    Section.work => item.copyWith(works: []),
                                  }),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(value: 'remove', child: Text('Remove section')),
                            ],
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: sectionBody(section, item, saveEdit),
                      ),
                    ],
                  ),
                ),
              ),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<Section>(
                  onSelected: (s) => _edit(() => editSection(context, s, item)),
                  itemBuilder: (_) => [
                    for (final s in missing) PopupMenuItem(value: s, child: Text('${s.icon} ${s.heading}')),
                  ],
                  child: const Chip(avatar: Icon(Icons.add, size: 18), label: Text('Add section')),
                ),
              ),
            ),
          if (item.note != null)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: ListTile(
                title: const Text('My note'),
                subtitle: Text(item.note!),
                onTap: () => _edit(() => editDetails(context, item)),
              ),
            ),
          if (item.transcript != null || item.caption != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: ExpansionTile(
                title: const Text('Transcript and caption'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.transcript != null) SelectableText(item.transcript!),
                  if (item.caption != null) ...[const Divider(), SelectableText(item.caption!)],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The item's photos and videos, side by side. Tapping a video plays it.
class _MediaStrip extends StatelessWidget {
  final Item item;
  const _MediaStrip({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 280,
      child: PageView(
        controller: PageController(viewportFraction: item.media.length > 1 ? 0.85 : 1),
        children: [
          for (final (i, path) in item.media.indexed)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: item.media.length > 1 ? 4 : 0),
              child: _imageExtensions.contains(p.extension(path).toLowerCase())
                  ? Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                  : InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => VideoPlayerScreen(videoPath: path, title: item.title)),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (i == 0 && item.thumbnail != null)
                            Image.file(File(item.thumbnail!), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())
                          else
                            ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
                          const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white)),
                        ],
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}
