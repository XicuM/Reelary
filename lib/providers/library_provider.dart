import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/db.dart';
import '../models/item.dart';
import '../services/ingest.dart';

enum ItemSort {
  newest('Newest'),
  oldest('Oldest'),
  title('Title A–Z');

  const ItemSort(this.label);
  final String label;
}

enum CollectionSort {
  name('Name'),
  newest('Newest'),
  size('Most items'),
  recent('Recently added to');

  const CollectionSort(this.label);
  final String label;
}

/// The saved items and collections. Item writes go through ingest.dart,
/// which tells this provider to reload.
class LibraryProvider with ChangeNotifier {
  List<Item> items = [];
  List<Collection> collections = [];
  bool loaded = false;
  String? error;
  ItemSort itemSort = ItemSort.newest;
  CollectionSort collectionSort = CollectionSort.name;

  LibraryProvider() {
    load();
    libraryChanges.listen((_) => load());
  }

  Future<void> load() async {
    try {
      if (!loaded) {
        final prefs = await SharedPreferences.getInstance();
        itemSort = ItemSort.values.asNameMap()[prefs.getString('item_sort')] ?? itemSort;
        collectionSort = CollectionSort.values.asNameMap()[prefs.getString('collection_sort')] ?? collectionSort;
      }
      items = await Db.instance.readItems();
      collections = await Db.instance.readCollections();
      _sort();
      error = null;
    } catch (e) {
      error = e.toString();
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> setItemSort(ItemSort sort) async {
    itemSort = sort;
    _sort();
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('item_sort', sort.name);
  }

  Future<void> setCollectionSort(CollectionSort sort) async {
    collectionSort = sort;
    _sort();
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('collection_sort', sort.name);
  }

  void _sort() {
    int byTitle(Item a, Item b) => a.title.toLowerCase().compareTo(b.title.toLowerCase());
    items.sort(switch (itemSort) {
      ItemSort.newest => (a, b) => b.createdAt.compareTo(a.createdAt),
      ItemSort.oldest => (a, b) => a.createdAt.compareTo(b.createdAt),
      ItemSort.title => byTitle,
    });
    final sizes = <int, int>{};
    final latest = <int, DateTime>{};
    for (final i in items) {
      for (final c in i.collectionIds) {
        sizes[c] = (sizes[c] ?? 0) + 1;
        if (latest[c] == null || i.createdAt.isAfter(latest[c]!)) latest[c] = i.createdAt;
      }
    }
    final never = DateTime(0);
    collections.sort((a, b) {
      final order = switch (collectionSort) {
        CollectionSort.name => 0,
        // Ids grow with each new collection.
        CollectionSort.newest => b.id!.compareTo(a.id!),
        CollectionSort.size => (sizes[b.id] ?? 0).compareTo(sizes[a.id] ?? 0),
        CollectionSort.recent => (latest[b.id] ?? never).compareTo(latest[a.id] ?? never),
      };
      return order != 0 ? order : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  Item? item(int id) => items.where((i) => i.id == id).firstOrNull;

  Future<void> saveCollection(Collection c) async {
    await Db.instance.saveCollection(c);
    await load();
  }

  /// Puts a deleted collection back with its items.
  Future<void> restoreCollection(Collection c, Set<int> itemIds) async {
    await Db.instance.saveCollection(c);
    for (final i in items.where((i) => itemIds.contains(i.id))) {
      await Db.instance.saveItem(i.copyWith(collectionIds: {...i.collectionIds, c.id!}));
    }
    await load();
  }

  Future<void> deleteCollection(int id) async {
    await Db.instance.deleteCollection(id);
    await load();
  }
}
