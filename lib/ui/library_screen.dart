import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../models/item.dart';
import '../providers/library_provider.dart';
import '../services/settings_service.dart';
import 'add_sheet.dart';
import 'item_screen.dart';
import 'map_screen.dart';
import 'settings_screen.dart';

const _emojis = [
  '📁', '⭐', '❤️', '✨', '🍕', '🍰', '🥗', '🍜', '☕', '🍷', '🏋️', '🧘',
  '🗺️', '📍', '✈️', '🏖️', '🏔️', '🏙️', '🎉', '🎵', '📚', '🎬', '🎮', '🎁',
];

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _search = TextEditingController();
  StreamSubscription<List<SharedMediaFile>>? _shareSub;

  int? _collectionId;
  Section? _section;
  String? _facet;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkApiKeys());
    if (Platform.isAndroid || Platform.isIOS) {
      _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen(_onShared);
      ReceiveSharingIntent.instance.getInitialMedia().then((value) {
        _onShared(value);
        ReceiveSharingIntent.instance.reset();
      }).catchError((Object e) {
        if (e is! MissingPluginException) debugPrint('Error reading shared data: $e');
      });
    }
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onShared(List<SharedMediaFile> value) {
    if (value.isEmpty || !mounted) return;
    showAddSheet(context, shared: [for (final f in value) f.path]);
  }

  Future<void> _checkApiKeys() async {
    final hasKeys = await SettingsService.hasApiKeys();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..clearMaterialBanners();
    if (hasKeys) return;
    messenger.showMaterialBanner(
      MaterialBanner(
        content: const Text('Add your API keys in Settings to save posts.'),
        leading: const Icon(Icons.key),
        actions: [
          TextButton(onPressed: _openSettings, child: const Text('Settings')),
          TextButton(onPressed: messenger.hideCurrentMaterialBanner, child: const Text('Dismiss')),
        ],
      ),
    );
  }

  Future<void> _openSettings() async {
    ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
    _checkApiKeys();
  }

  Future<void> _editCollection([Collection? existing]) async {
    final name = TextEditingController(text: existing?.name);
    var emoji = existing?.emoji ?? _emojis.first;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'New collection' : 'Edit collection'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Name', hintText: 'Japan trip'),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final e in _emojis)
                      ChoiceChip(
                        label: Text(e, style: const TextStyle(fontSize: 18)),
                        showCheckmark: false,
                        selected: e == emoji,
                        onSelected: (_) => setDialogState(() => emoji = e),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final text = name.text.trim();
    name.dispose();
    if (saved != true || text.isEmpty || !mounted) return;
    await context.read<LibraryProvider>().saveCollection(Collection(id: existing?.id, name: text, emoji: emoji));
  }

  Future<void> _deleteCollection(Collection c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${c.name}"?'),
        content: const Text('The items in it stay in your library.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (_collectionId == c.id) setState(() => _collectionId = null);
    await context.read<LibraryProvider>().deleteCollection(c.id!);
  }

  Widget _drawer(LibraryProvider library) {
    return NavigationDrawer(
      selectedIndex: _collectionId == null ? 0 : library.collections.indexWhere((c) => c.id == _collectionId) + 1,
      onDestinationSelected: (i) {
        Navigator.pop(context);
        setState(() {
          _collectionId = i == 0 ? null : library.collections[i - 1].id;
          _section = null;
          _facet = null;
        });
      },
      children: [
        const Padding(padding: EdgeInsets.fromLTRB(28, 16, 16, 10), child: Text('Reelary')),
        NavigationDrawerDestination(
          icon: const Icon(Icons.grid_view),
          label: Text('Everything (${library.items.length})'),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(28, 16, 16, 10), child: Text('Collections')),
        for (final c in library.collections)
          NavigationDrawerDestination(
            icon: Text(c.emoji, style: const TextStyle(fontSize: 20)),
            label: Text('${c.name} (${library.items.where((i) => i.collectionIds.contains(c.id)).length})'),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _editCollection();
              },
              icon: const Icon(Icons.add),
              label: const Text('New collection'),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final theme = Theme.of(context);
    final collection = library.collections.where((c) => c.id == _collectionId).firstOrNull;

    final inCollection = [
      for (final item in library.items)
        if (collection == null || item.collectionIds.contains(collection.id)) item,
    ];
    final sections = [for (final s in Section.values) if (inCollection.any((i) => i.sections.contains(s))) s];
    final section = sections.contains(_section) ? _section : null;
    final facets = section == null ? <String>[] : ({for (final i in inCollection) ...i.facets(section)}.toList()..sort());
    final facet = facets.contains(_facet) ? _facet : null;
    final query = _query.trim().toLowerCase();
    final visible = [
      for (final item in inCollection)
        if ((section == null || item.sections.contains(section)) &&
            (facet == null || item.facets(section!).contains(facet)) &&
            (query.isEmpty || item.searchText.contains(query)))
          item,
    ];

    return Scaffold(
      drawer: _drawer(library),
      appBar: AppBar(
        title: Text(collection == null ? 'Reelary' : '${collection.emoji} ${collection.name}'),
        actions: [
          if (visible.any((i) => i.places.any((p) => p.onMap)))
            IconButton(
              tooltip: 'Map',
              icon: const Icon(Icons.map_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => MapScreen(items: visible, title: collection?.name ?? 'Map')),
              ),
            ),
          if (collection != null)
            PopupMenuButton<String>(
              onSelected: (v) => v == 'edit' ? _editCollection(collection) : _deleteCollection(collection),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit collection')),
                PopupMenuItem(value: 'delete', child: Text('Delete collection')),
              ],
            )
          else
            IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: _openSettings),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              controller: _search,
              hintText: 'Search everything',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              trailing: [
                if (_query.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                  ),
              ],
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (sections.length > 1)
            _chips([
              ChoiceChip(
                label: const Text('All'),
                selected: section == null,
                onSelected: (_) => setState(() => _section = null),
              ),
              for (final s in sections)
                ChoiceChip(
                  label: Text('${s.icon} ${s.label}'),
                  selected: section == s,
                  onSelected: (_) => setState(() {
                    _section = section == s ? null : s;
                    _facet = null;
                  }),
                ),
            ]),
          if (facets.length > 1)
            _chips([
              for (final f in facets)
                FilterChip(
                  label: Text(_facetLabel(f)),
                  selected: facet == f,
                  onSelected: (_) => setState(() => _facet = facet == f ? null : f),
                ),
            ]),
          Expanded(
            child: !library.loaded
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? _empty(theme, libraryEmpty: inCollection.isEmpty, inCollection: collection != null)
                    : LayoutBuilder(
                        builder: (context, constraints) => GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: (constraints.maxWidth / 180).floor().clamp(2, 6),
                            childAspectRatio: 0.75,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: visible.length,
                          itemBuilder: (context, i) => _ItemCard(item: visible[i]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  String _facetLabel(String f) => switch (f) {
        'book' => '📖 Books',
        'film' => '🎬 Films',
        'show' => '📺 Shows',
        'music' => '🎵 Music',
        'podcast' => '🎙️ Podcasts',
        'game' => '🎮 Games',
        _ => f,
      };

  Widget _chips(List<Widget> chips) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8), child: c)],
        ),
      );

  Widget _empty(ThemeData theme, {required bool libraryEmpty, required bool inCollection}) {
    final (title, body) = !libraryEmpty
        ? ('Nothing matches', 'Try another search or filter.')
        : inCollection
            ? ('This collection is empty', 'Open an item and add it to this collection.')
            : ('Nothing saved yet', 'Share a reel to Reelary from Instagram or TikTok, or tap Add.');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(body, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  final Item item;
  const _ItemCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thumbnail = item.thumbnail;
    final icons = item.sections.map((s) => s.icon).join(' ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(itemId: item.id!))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: thumbnail != null
                    ? Image.file(File(thumbnail), fit: BoxFit.cover, errorBuilder: (_, __, ___) => _fallback(theme, icons))
                    : _fallback(theme, icons),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                  if (icons.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(icons),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fallback(ThemeData theme, String icons) => ColoredBox(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Center(child: Text(icons.isEmpty ? '🔖' : icons.split(' ').first, style: const TextStyle(fontSize: 40))),
      );
}
