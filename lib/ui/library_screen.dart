import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../models/item.dart';
import '../providers/library_provider.dart';
import '../services/settings_service.dart';
import 'actions.dart';
import 'add_sheet.dart';
import 'brand_mark.dart';
import 'item_screen.dart';
import 'map_screen.dart';
import 'processing_overlay.dart';
import 'settings_screen.dart';

const _emojis = [
  '📁',
  '⭐',
  '❤️',
  '✨',
  '🍕',
  '🍰',
  '🥗',
  '🍜',
  '☕',
  '🍷',
  '🏋️',
  '🧘',
  '🗺️',
  '📍',
  '✈️',
  '🏖️',
  '🏔️',
  '🏙️',
  '🎉',
  '🎵',
  '📚',
  '🎬',
  '🎮',
  '🎁',
];

/// The home screen: All, Collections and Settings in a bottom bar.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  StreamSubscription<List<SharedMediaFile>>? _shareSub;
  int _tab = 0;
  // All and Collections share one search, and each keeps its own pages so
  // the bottom bar stays visible.
  final _search = TextEditingController();
  final _query = ValueNotifier('');
  final _navigators = [GlobalKey<NavigatorState>(), GlobalKey<NavigatorState>()];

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
    _query.dispose();
    super.dispose();
  }

  void _onShared(List<SharedMediaFile> value) {
    if (value.isEmpty || !mounted) return;
    showAddSheet(context, shared: [for (final f in value) f.path]);
  }

  Future<void> _checkApiKeys() async {
    final hasKeys = await SettingsService.hasGeminiKey();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..clearMaterialBanners();
    if (hasKeys) return;
    messenger.showMaterialBanner(
      MaterialBanner(
        content: const Text('Add a Gemini API key in Settings to save posts.'),
        leading: const Icon(Icons.key),
        actions: [
          TextButton(
            onPressed: () {
              messenger.hideCurrentMaterialBanner();
              setState(() => _tab = 2);
            },
            child: const Text('Settings'),
          ),
          TextButton(onPressed: messenger.hideCurrentMaterialBanner, child: const Text('Dismiss')),
        ],
      ),
    );
  }

  Widget _tabNavigator(int tab) => Navigator(
        key: _navigators[tab],
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (_) => _TabPage(tab: tab, search: _search, query: _query),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final pages = _tab < 2 ? _navigators[_tab].currentState : null;
        if (pages != null && pages.canPop()) {
          pages.pop();
        } else if (_tab != 0) {
          setState(() => _tab = 0);
        } else {
          SystemNavigator.pop();
        }
      },
      child: Builder(builder: (context) {
        void select(int i) {
          // Tapping the open tab again goes back to its first page.
          if (i == _tab && i < 2) _navigators[i].currentState?.popUntil((r) => r.isFirst);
          setState(() => _tab = i);
          if (i != 2) _checkApiKeys();
        }

        final body = Stack(
          children: [
            IndexedStack(index: _tab, children: [_tabNavigator(0), _tabNavigator(1), const SettingsScreen()]),
            const ProcessingOverlay(),
          ],
        );
        const tabs = [
          (Icons.grid_view_outlined, Icons.grid_view, 'All'),
          (Icons.collections_bookmark_outlined, Icons.collections_bookmark, 'Collections'),
          (Icons.settings_outlined, Icons.settings, 'Settings'),
        ];
        final size = MediaQuery.sizeOf(context);
        // On a wide window the search and the tabs live in a sidebar, and the
        // open tab fills the rest.
        if (_wide(context)) {
          return Scaffold(
            body: Row(
              children: [
                DrawerTheme(
                  data: const DrawerThemeData(shape: RoundedRectangleBorder(), elevation: 0),
                  child: NavigationDrawer(
                    selectedIndex: _tab,
                    onDestinationSelected: select,
                    children: [
                      _SearchHeader(
                        controller: _search,
                        title: const _Wordmark(),
                        hint: 'Search in Reelary',
                        onChanged: (v) {
                          _query.value = v;
                          // Results show on the first page of All or Collections.
                          if (_tab == 2) setState(() => _tab = 0);
                          _navigators[_tab].currentState?.popUntil((r) => r.isFirst);
                        },
                      ),
                      const SizedBox(height: 8),
                      for (final (icon, selected, label) in tabs)
                        NavigationDrawerDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
                    ],
                  ),
                ),
                Expanded(child: MediaQuery.removePadding(context: context, removeLeft: true, child: body)),
              ],
            ),
          );
        }
        // Sideways, a rail on the side leaves the short height to the content.
        if (size.width > size.height) {
          return Scaffold(
            body: Row(
              children: [
                SafeArea(
                  right: false,
                  child: NavigationRail(
                    selectedIndex: _tab,
                    onDestinationSelected: select,
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: 0,
                    destinations: [
                      for (final (icon, selected, label) in tabs)
                        NavigationRailDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: Text(label)),
                    ],
                  ),
                ),
                Expanded(child: MediaQuery.removePadding(context: context, removeLeft: true, child: body)),
              ],
            ),
          );
        }
        return Scaffold(
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: select,
            destinations: [
              for (final (icon, selected, label) in tabs)
                NavigationDestination(icon: Icon(icon), selectedIcon: Icon(selected), label: label),
            ],
          ),
          body: body,
        );
      }),
    );
  }
}

/// The first page of the All or Collections tab, under the shared search.
/// A search shows the same results on both tabs.
class _TabPage extends StatelessWidget {
  final int tab;
  final TextEditingController search;
  final ValueNotifier<String> query;
  const _TabPage({required this.tab, required this.search, required this.query});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: query,
      builder: (context, value, _) {
        final q = value.trim().toLowerCase();
        return Scaffold(
          floatingActionButton: tab == 0
              ? _AddButton(tooltip: 'Save a post', onPressed: () => showAddSheet(context))
              : _AddButton(tooltip: 'New collection', onPressed: () => editCollection(context)),
          body: SafeArea(
            child: Builder(builder: (context) {
              // On a wide window the search sits in the sidebar instead.
              final header = _wide(context)
                  ? null
                  : _SearchHeader(
                      controller: search,
                      title: const _Wordmark(),
                      hint: 'Search in Reelary',
                      onChanged: (v) => query.value = v,
                    );
              return q.isNotEmpty || tab == 0 ? _Library(query: q, header: header) : _Collections(header: header);
            }),
          ),
        );
      },
    );
  }
}

/// Paints [child] with Reelary's gradient.
Widget _brand(BuildContext context, Widget child) {
  final colors = Theme.of(context).colorScheme;
  return ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (bounds) => LinearGradient(colors: [colors.primary, colors.tertiary]).createShader(bounds),
    child: child,
  );
}

/// Reelary's name and mark, in the app's colours.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => _brand(
        context,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ReelaryMark(size: 22),
            SizedBox(width: 8),
            Text('Reelary', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
          ],
        ),
      );
}

/// The + button.
class _AddButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;
  const _AddButton({required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) => FloatingActionButton(
        tooltip: tooltip,
        onPressed: onPressed,
        child: const Icon(Icons.add),
      );
}

/// The search bar at the top of every screen but Settings. [title] sits in
/// the middle until the search is in use; [leading] defaults to a search icon.
class _SearchHeader extends StatefulWidget {
  final Widget title;
  final String hint;
  final Widget? leading;
  final TextEditingController? controller;
  final ValueChanged<String> onChanged;
  const _SearchHeader({
    required this.title,
    required this.hint,
    required this.onChanged,
    this.leading,
    this.controller,
  });

  @override
  State<_SearchHeader> createState() => _SearchHeaderState();
}

class _SearchHeaderState extends State<_SearchHeader> {
  late final _search = widget.controller ?? TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    if (widget.controller == null) _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final idle = _search.text.isEmpty && !_focus.hasFocus;
    final trailing = [
      if (_search.text.isNotEmpty)
        IconButton(
          tooltip: 'Clear',
          icon: const Icon(Icons.close),
          onPressed: () {
            _search.clear();
            setState(() {});
            widget.onChanged('');
          },
        ),
    ];
    // The same space on both sides keeps the text in the middle of the bar.
    const side = 8.0 + 48;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Material(
        color: colors.surfaceContainerHigh,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: 56,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TextField(
                controller: _search,
                focusNode: _focus,
                textAlign: TextAlign.center,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: idle ? null : widget.hint,
                  filled: false,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: side),
                ),
                onChanged: (v) {
                  setState(() {});
                  widget.onChanged(v);
                },
              ),
              if (idle) IgnorePointer(child: widget.title),
              Positioned(
                left: 8,
                child: widget.leading ?? IconButton(icon: const Icon(Icons.search), onPressed: _focus.requestFocus),
              ),
              Positioned(right: 8, child: Row(mainAxisSize: MainAxisSize.min, children: trailing)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Search, filters and the grid of items, for everything or one [collection].
class _Library extends StatefulWidget {
  final Collection? collection;
  final String query;

  /// The search bar above everything, outside a collection.
  final Widget? header;
  const _Library({this.collection, this.query = '', this.header});

  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  Section? _section;
  String? _facet;
  String _query = '';
  bool _map = false;
  // Here rather than in the search bar, which is rebuilt when the screen turns.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final theme = Theme.of(context);
    final collection = widget.collection;

    // Searching always covers the whole library, even inside a collection.
    final searching = (collection == null ? widget.query : _query).trim().isNotEmpty;
    final inCollection = [
      for (final item in library.items)
        if (collection == null || searching || item.collectionIds.contains(collection.id)) item,
    ];
    final query = (collection == null ? widget.query : _query).trim().toLowerCase();
    final sections = [
      for (final s in Section.values)
        if (inCollection.any((i) => i.sections.contains(s))) s
    ];
    // The map needs at least one located place among the matches.
    final hasPlaces =
        inCollection.any((i) => (query.isEmpty || i.searchText.contains(query)) && i.places.any((p) => p.onMap));
    final map = _map && hasPlaces;
    // On the map only places count, and they narrow down by kind, not city.
    final section = map ? Section.place : (sections.contains(_section) ? _section : null);
    final facets = map
        ? ({
            for (final i in inCollection)
              for (final p in i.places)
                if (p.onMap && p.kind.isNotEmpty) p.kind
          }.toList()
          ..sort())
        : section == null
            ? <String>[]
            : ({for (final i in inCollection) ...i.facets(section)}.toList()..sort());
    final facet = facets.contains(_facet) ? _facet : null;
    final collections = [
      if (query.isNotEmpty)
        for (final c in library.collections)
          if (c.name.toLowerCase().contains(query)) c,
    ];
    final visible = [
      for (final item in inCollection)
        if ((section == null || item.sections.contains(section)) &&
            (facet == null ||
                (map ? item.places.any((p) => p.kind == facet) : item.facets(section!).contains(facet))) &&
            (query.isEmpty || item.searchText.contains(query)))
          item,
    ];

    final headers = [
      if (collection != null && _wide(context))
        // The sidebar has the search: here only the way back and the name.
        SizedBox(
          height: 72,
          child: Row(
            children: [
              const SizedBox(width: 8),
              const BackButton(),
              const SizedBox(width: 8),
              Text('${collection.emoji} ${collection.name}', style: theme.textTheme.titleLarge),
            ],
          ),
        )
      else if (collection != null)
        _SearchHeader(
          controller: _search,
          title: Text('${collection.emoji} ${collection.name}', style: theme.textTheme.titleMedium),
          hint: 'Search in Reelary',
          leading: const BackButton(),
          onChanged: (v) => setState(() => _query = v),
        )
      else if (widget.header != null)
        widget.header!,
      if (collections.isNotEmpty)
        SizedBox(
          height: 180,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            children: [
              for (final c in collections)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: SizedBox(
                    width: 128,
                    child: _CollectionCard(
                      collection: c,
                      items: library.items.where((i) => i.collectionIds.contains(c.id)).toList(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (library.loaded && inCollection.isNotEmpty)
        Row(
          children: [
            Expanded(
              child: _chips([
                if (!map && sections.length > 1)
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
            ),
            if (!map) _sortMenu(ItemSort.values, library.itemSort, (s) => s.label, library.setItemSort),
            if (hasPlaces)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IconButton(
                  isSelected: map,
                  tooltip: map ? 'Show list' : 'Show map',
                  icon: const Icon(Icons.map_outlined),
                  selectedIcon: const Icon(Icons.grid_view),
                  onPressed: () => setState(() {
                    _map = !map;
                    _facet = null;
                  }),
                ),
              ),
          ],
        ),
      if (facets.length > 1)
        _chips([
          for (final f in facets)
            FilterChip(
              label: Text(map ? Place.kindLabel(f) : _facetLabel(f)),
              selected: facet == f,
              onSelected: (_) => setState(() => _facet = facet == f ? null : f),
            ),
        ]),
    ];
    const gridPadding = EdgeInsets.fromLTRB(16, 8, 16, 96);
    if (library.loaded && !map && visible.isNotEmpty && _short(context)) {
      return LayoutBuilder(
        builder: (context, constraints) => CustomScrollView(
          slivers: [
            for (final h in headers) SliverToBoxAdapter(child: h),
            SliverPadding(
              padding: gridPadding,
              sliver: SliverGrid.builder(
                gridDelegate: _tileGrid(context, constraints.maxWidth, titleLines: 2, menu: true),
                itemCount: visible.length,
                itemBuilder: (context, i) => _ItemCard(item: visible[i]),
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        ...headers,
        Expanded(
          child: !library.loaded
              ? const Center(child: CircularProgressIndicator())
              : map
                  ? PlacesMap(items: visible, kind: facet, nearMe: true)
                  : visible.isEmpty
                      ? _empty(
                          theme,
                          inCollection.isNotEmpty
                              ? ('🔍', 'Nothing matches', 'Try another search or filter.')
                              : collection != null
                                  ? (
                                      collection.emoji,
                                      'This collection is empty',
                                      'Tap + to save something straight into it.'
                                    )
                                  : (
                                      '',
                                      'Nothing saved yet',
                                      'Share a reel to Reelary from Instagram or TikTok, or tap +.'
                                    ),
                          badge: inCollection.isEmpty && collection == null
                              ? Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  alignment: Alignment.center,
                                  child: ReelaryMark(size: 38, color: theme.colorScheme.onPrimaryContainer),
                                )
                              : null,
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) => GridView.builder(
                            padding: gridPadding,
                            gridDelegate: _tileGrid(context, constraints.maxWidth, titleLines: 2, menu: true),
                            itemCount: visible.length,
                            itemBuilder: (context, i) => _ItemCard(item: visible[i]),
                          ),
                        ),
        ),
      ],
    );
  }

  String _facetLabel(String f) {
    final kind = Work.kindInfo[f];
    return kind == null ? f : '${kind.$1} ${kind.$2}';
  }

  Widget _chips(List<Widget> chips) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8), child: c)],
        ),
      );
}

/// The sort button: a menu of [values] with [current] ticked.
Widget _sortMenu<T>(List<T> values, T current, String Function(T) label, ValueChanged<T> onSelected) =>
    PopupMenuButton<T>(
      tooltip: 'Sort by',
      icon: const Icon(Icons.sort),
      initialValue: current,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final v in values) CheckedPopupMenuItem(value: v, checked: v == current, child: Text(label(v))),
      ],
    );

/// Too short to keep the search and filters in view, as a phone on its side:
/// they scroll away with the grid instead.
bool _short(BuildContext context) => MediaQuery.sizeOf(context).height < 500;

/// Wide enough for a sidebar with the search and the tabs.
bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;

Widget _empty(ThemeData theme, (String, String, String) message, {Widget? badge}) {
  final (emoji, title, body) = message;
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge ?? Text(emoji, style: const TextStyle(fontSize: 48)),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        ],
      ),
    ),
  );
}

/// Collections as a gallery of covers.
class _Collections extends StatelessWidget {
  final Widget? header;
  const _Collections({this.header});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final theme = Theme.of(context);
    final visible = library.collections;
    List<Item> itemsIn(Collection c) => library.items.where((item) => item.collectionIds.contains(c.id)).toList();
    if (visible.isEmpty) {
      return Column(children: [
        if (header != null) header!,
        Expanded(
            child: _empty(theme, ('📁', 'No collections yet', 'Tap + to group items, like a trip or a weekly menu.'))),
      ]);
    }
    final short = _short(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final sort = Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _sortMenu(CollectionSort.values, library.collectionSort, (s) => s.label, library.setCollectionSort),
          ),
        );
        final grid = SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          sliver: SliverGrid.builder(
            gridDelegate: _tileGrid(context, constraints.maxWidth, titleLines: 1, menu: true),
            itemCount: visible.length,
            itemBuilder: (context, i) => _CollectionCard(collection: visible[i], items: itemsIn(visible[i])),
          ),
        );
        return short
            ? CustomScrollView(slivers: [
                if (header != null) SliverToBoxAdapter(child: header),
                SliverToBoxAdapter(child: sort),
                grid,
              ])
            : Column(children: [
                if (header != null) header!,
                sort,
                Expanded(child: CustomScrollView(slivers: [grid]))
              ]);
      },
    );
  }
}

/// A grid of [_Tile]s across [width]: a square cover plus room for the
/// caption at the user's text size.
SliverGridDelegate _tileGrid(BuildContext context, double width, {required int titleLines, bool menu = false}) {
  final columns = (width / 180).floor().clamp(2, 6);
  final cover = (width - 32 - 12 * (columns - 1)) / columns;
  final scale = MediaQuery.textScalerOf(context);
  final text = 8 + scale.scale(14) * 1.43 * titleLines + scale.scale(12) * 1.34;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: 12,
    mainAxisSpacing: 16,
    mainAxisExtent: cover + (menu && text < 48 ? 48 : text) + 4,
  );
}

/// A rounded cover with its caption below, for items and collections.
/// Only the cover lights up when touched.
class _Tile extends StatelessWidget {
  final Widget cover;
  final String title;
  final String? subtitle;
  final int titleLines;
  final VoidCallback onTap;
  final Widget? menu;
  const _Tile({
    required this.cover,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.titleLines = 1,
    this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Square covers keep every row of the grid lined up.
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: theme.colorScheme.surfaceContainerHigh, child: cover),
                Material(type: MaterialType.transparency, child: InkWell(onTap: onTap)),
              ],
            ),
          ),
        ),
        Flexible(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: titleLines, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (menu != null) menu!,
            ],
          ),
        ),
      ],
    );
  }
}

/// Decoded at about tile size: thumbnails of photo posts are full-size copies.
Widget _image(String path, {Widget fallback = const SizedBox()}) =>
    Image.file(File(path), fit: BoxFit.cover, cacheWidth: 600, errorBuilder: (_, __, ___) => fallback);

class _CollectionCard extends StatelessWidget {
  final Collection collection;
  final List<Item> items;
  const _CollectionCard({required this.collection, required this.items});

  @override
  Widget build(BuildContext context) {
    final covers = items.map((i) => i.thumbnail).whereType<String>().take(4).toList();
    return _Tile(
      // The emoji shows on the cover until items with pictures fill it.
      cover: covers.isEmpty
          ? Center(child: Text(collection.emoji, style: const TextStyle(fontSize: 48)))
          : covers.length < 4
              ? _image(covers.first)
              : GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [for (final c in covers) _image(c)],
                ),
      title: covers.isEmpty ? collection.name : '${collection.emoji} ${collection.name}',
      subtitle: items.length == 1 ? '1 item' : '${items.length} items',
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => CollectionScreen(collectionId: collection.id!))),
      menu: PopupMenuButton<String>(
        tooltip: 'More',
        icon: const Icon(Icons.more_vert, size: 20),
        onSelected: (v) =>
            v == 'edit' ? editCollection(context, collection) : deleteCollectionWithUndo(context, collection),
        itemBuilder: (_) => [
          const PopupMenuItem(
              value: 'edit',
              child: Row(children: [Icon(Icons.edit_outlined), SizedBox(width: 12), Text('Edit')])),
          PopupMenuItem(
              value: 'delete',
              child: Row(children: [
                Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                const SizedBox(width: 12),
                Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ])),
        ],
      ),
    );
  }
}

/// One collection's items, with its own search and filters.
class CollectionScreen extends StatelessWidget {
  final int collectionId;
  const CollectionScreen({super.key, required this.collectionId});

  @override
  Widget build(BuildContext context) {
    final collection = context.watch<LibraryProvider>().collections.where((c) => c.id == collectionId).firstOrNull;
    if (collection == null) return Scaffold(appBar: AppBar());
    return Scaffold(
      floatingActionButton: _AddButton(
        tooltip: 'Add to ${collection.name}',
        onPressed: () => showAddSheet(context, collection: collection),
      ),
      body: SafeArea(child: _Library(collection: collection)),
    );
  }
}

/// Creates a collection, or renames [existing].
Future<void> editCollection(BuildContext context, [Collection? existing]) async {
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
  // Not disposed: the dialog still shows the field while it closes, and the
  // controller holds nothing that needs releasing.
  final text = name.text.trim();
  if (saved != true || text.isEmpty || !context.mounted) return;
  await context.read<LibraryProvider>().saveCollection(Collection(id: existing?.id, name: text, emoji: emoji));
}

class _ItemCard extends StatelessWidget {
  final Item item;
  const _ItemCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final icons = item.sections.map((s) => s.icon);
    final emoji = Center(child: Text(icons.firstOrNull ?? '🔖', style: const TextStyle(fontSize: 40)));
    final thumbnail = item.thumbnail;
    return _Tile(
      cover: thumbnail == null ? emoji : _image(thumbnail, fallback: emoji),
      title: item.title,
      titleLines: 2,
      subtitle: item.sections.isEmpty ? null : item.sections.map((s) => s.label).join(' · '),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ItemScreen(itemId: item.id!))),
      menu: PopupMenuButton<String>(
        tooltip: 'More',
        icon: const Icon(Icons.more_vert, size: 20),
        onSelected: (v) => v == 'collections'
            ? editItemCollections(context, item)
            : deleteWithUndo(ScaffoldMessenger.of(context), item),
        itemBuilder: (_) => [
          const PopupMenuItem(
              value: 'collections',
              child: Row(children: [
                Icon(Icons.collections_bookmark_outlined),
                SizedBox(width: 12),
                Text('Collections…'),
              ])),
          PopupMenuItem(
              value: 'delete',
              child: Row(children: [
                Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                const SizedBox(width: 12),
                Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ])),
        ],
      ),
    );
  }
}
