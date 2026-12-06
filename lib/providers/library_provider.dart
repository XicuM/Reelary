import 'package:flutter/foundation.dart';

import '../data/db.dart';
import '../models/item.dart';
import '../services/ingest.dart';

/// The saved items and collections. Item writes go through ingest.dart,
/// which tells this provider to reload.
class LibraryProvider with ChangeNotifier {
  List<Item> items = [];
  List<Collection> collections = [];
  bool loaded = false;
  String? error;

  LibraryProvider() {
    load();
    libraryChanges.listen((_) => load());
  }

  Future<void> load() async {
    try {
      items = await Db.instance.readItems();
      collections = await Db.instance.readCollections();
      error = null;
    } catch (e) {
      error = e.toString();
    }
    loaded = true;
    notifyListeners();
  }

  Item? item(int id) => items.where((i) => i.id == id).firstOrNull;

  Future<void> saveCollection(Collection c) async {
    await Db.instance.saveCollection(c);
    await load();
  }

  Future<void> deleteCollection(int id) async {
    await Db.instance.deleteCollection(id);
    await load();
  }
}
