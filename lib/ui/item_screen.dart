import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/item.dart';
import '../providers/library_provider.dart';
import '../services/ingest.dart';
import 'actions.dart';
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
  // A save that outlasts its editor, such as finding places on the map.
  bool _busy = false;

  Future<void> _edit(Future<Item?> Function() editor) async {
    setState(() => _busy = true);
    final changed = await editor();
    if (changed != null) await saveEdit(changed);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _reread(Item item) async {
    final type = await showDialog<ContentType>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Re-extract'),
        children: [
          for (final t in ContentType.values)
            ListTile(
              leading: Text(t.icon, style: const TextStyle(fontSize: 22)),
              title: Text(t.section == null ? 'Everything it finds' : t.label),
              subtitle: t.section == null ? const Text('Replaces every section') : null,
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              onTap: () => Navigator.pop(context, t),
            ),
        ],
      ),
    );
    if (type == null) return;
    setState(() => _busy = true);
    await ingest(item.media, type: type, replacing: item);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(Item item) async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    await deleteWithUndo(messenger, item);
  }

  void _removeSection(ScaffoldMessengerState messenger, Section section, Item item) {
    saveEdit(switch (section) {
      Section.recipe => item.copyWith(recipe: null),
      Section.place => item.copyWith(places: []),
      Section.workout => item.copyWith(workout: null),
      Section.event => item.copyWith(events: []),
      Section.work => item.copyWith(works: []),
    });
    showUndo(messenger, 'Removed ${section.heading.toLowerCase()}', onUndo: () => saveEdit(item));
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
    // Linux has no share sheet: share_plus only opens a mailto: link there.
    if (Platform.isLinux) {
      Clipboard.setData(ClipboardData(text: lines.join('\n')));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied to clipboard')));
      return;
    }
    SharePlus.instance.share(ShareParams(text: lines.join('\n')));
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final item = library.item(widget.itemId);
    if (item == null) return Scaffold(appBar: AppBar());
    final theme = Theme.of(context);
    final missing = [
      for (final s in Section.values)
        if (!item.sections.contains(s)) s
    ];
    final collections = library.collections.where((c) => item.collectionIds.contains(c.id)).toList();
    final messenger = ScaffoldMessenger.of(context);

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: Platform.isLinux ? 'Copy' : 'Share',
            icon: Icon(Platform.isLinux ? Icons.copy_outlined : Icons.share_outlined),
            onPressed: () => _share(item),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => switch (v) {
              'edit' => _edit(() => editDetails(context, item)),
              'reread' => _reread(item),
              'delete' => _delete(item),
              _ => null,
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'edit',
                  child: Row(children: [Icon(Icons.edit_outlined), SizedBox(width: 12), Text('Edit details')])),
              if (item.media.isNotEmpty && !_busy)
                const PopupMenuItem(
                    value: 'reread',
                    child:
                        Row(children: [Icon(Icons.auto_awesome_outlined), SizedBox(width: 12), Text('Re-extract…')])),
              const PopupMenuDivider(),
              PopupMenuItem(
                  value: 'delete',
                  child: Row(children: [
                    Icon(Icons.delete_outline, color: theme.colorScheme.error),
                    const SizedBox(width: 12),
                    Text('Delete item', style: TextStyle(color: theme.colorScheme.error)),
                  ])),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Builder(builder: (context) {
          final size = MediaQuery.sizeOf(context);
          // Sideways, the media fills the left and the details scroll beside it.
          final sideBySide = item.media.isNotEmpty && size.width > size.height;
          final details = ListView(
            padding: const EdgeInsets.only(bottom: 48),
            children: [
              if (_busy) const LinearProgressIndicator(),
              if (item.media.isNotEmpty && !sideBySide) SizedBox(height: 320, child: _MediaStrip(item: item)),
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
                              onPressed: () =>
                                  launchUrl(Uri.parse(item.sourceUrl!), mode: LaunchMode.externalApplication),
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
                          ActionChip(
                              label: Text('${c.emoji} ${c.name}'), onPressed: () => editItemCollections(context, item)),
                        ActionChip(
                          avatar: const Icon(Icons.add, size: 18),
                          label: Text(collections.isEmpty ? 'Add to collection' : 'Collections'),
                          onPressed: () => editItemCollections(context, item),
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
                              Expanded(
                                  child:
                                      Text('${section.icon} ${section.heading}', style: theme.textTheme.titleMedium)),
                              PopupMenuButton<String>(
                                onSelected: (v) => v == 'edit'
                                    ? _edit(() => editSection(context, section, item))
                                    : _removeSection(messenger, section, item),
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                      value: 'edit',
                                      child: Row(
                                          children: [Icon(Icons.edit_outlined), SizedBox(width: 12), Text('Edit')])),
                                  PopupMenuItem(
                                      value: 'remove',
                                      child: Row(children: [
                                        Icon(Icons.delete_outline, color: theme.colorScheme.error),
                                        const SizedBox(width: 12),
                                        Text('Remove section', style: TextStyle(color: theme.colorScheme.error)),
                                      ])),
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
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Add a section',
                          style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in missing)
                            ActionChip(
                              avatar: Text(s.icon),
                              label: Text(s.heading),
                              onPressed: () => _edit(() => editSection(context, s, item)),
                            ),
                        ],
                      ),
                    ],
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
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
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
          );
          if (!sideBySide) return details;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: size.width * 0.4, child: _MediaStrip(item: item)),
              Expanded(child: details),
            ],
          );
        }),
      ),
    );
  }
}

/// The item's photos and videos, side by side. Tapping a video plays it.
/// Keeps its page when the library reloads.
class _MediaStrip extends StatefulWidget {
  final Item item;
  const _MediaStrip({required this.item});

  @override
  State<_MediaStrip> createState() => _MediaStripState();
}

class _MediaStripState extends State<_MediaStrip> {
  late final _pages = PageController(viewportFraction: widget.item.media.length > 1 ? 0.85 : 1);
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _open(BuildContext context, String path) {
    if (_imageExtensions.contains(p.extension(path).toLowerCase())) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
            body: Center(child: InteractiveViewer(child: Image.file(File(path), fit: BoxFit.contain))),
          ),
        ),
      );
    } else if (Platform.isAndroid || Platform.isIOS) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => VideoPlayerScreen(videoPath: path, title: widget.item.title)),
      );
    } else {
      launchUrl(Uri.file(path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        PageView(
          controller: _pages,
          onPageChanged: (i) => setState(() => _page = i),
          children: [
            for (final (i, path) in item.media.indexed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: item.media.length > 1 ? 4 : 0),
                child: ColoredBox(
                  color: Colors.black,
                  child: InkWell(
                    onTap: () => _open(context, path),
                    child: _imageExtensions.contains(p.extension(path).toLowerCase())
                        ? Image.file(File(path), fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox())
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              if (i == 0 && item.thumbnail != null)
                                Image.file(File(item.thumbnail!),
                                    fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox()),
                              const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white)),
                            ],
                          ),
                  ),
                ),
              ),
          ],
        ),
        if (item.media.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < item.media.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page ? theme.colorScheme.primary : Colors.white54,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
