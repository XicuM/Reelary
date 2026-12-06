import 'dart:io' show Platform;

import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/item.dart';

class Db {
  static final Db instance = Db._();
  Db._();

  static String _name = 'reelary.db';
  static Future<Database>? _database;

  /// Use another database, such as [inMemoryDatabasePath] in tests.
  static void setName(String name) {
    _name = name;
    _database = null;
  }

  Future<Database> get database => _database ??= _open();

  Future<Database> _open() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    return openDatabase(
      _name == inMemoryDatabasePath ? _name : join(await getDatabasesPath(), _name),
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''
CREATE TABLE items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  summary TEXT NOT NULL DEFAULT '',
  creator TEXT,
  sourceUrl TEXT,
  origin TEXT UNIQUE,
  thumbnail TEXT,
  caption TEXT,
  transcript TEXT,
  note TEXT,
  media TEXT NOT NULL DEFAULT '[]',
  createdAt TEXT NOT NULL,
  recipe TEXT,
  places TEXT NOT NULL DEFAULT '[]',
  workout TEXT,
  events TEXT NOT NULL DEFAULT '[]',
  works TEXT NOT NULL DEFAULT '[]'
)''');
        await db.execute('''
CREATE TABLE collections (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  emoji TEXT NOT NULL
)''');
        await db.execute('''
CREATE TABLE item_collections (
  itemId INTEGER NOT NULL REFERENCES items (id) ON DELETE CASCADE,
  collectionId INTEGER NOT NULL REFERENCES collections (id) ON DELETE CASCADE,
  PRIMARY KEY (itemId, collectionId)
)''');
      },
    );
  }

  Future<void> close() async {
    await (await database).close();
    _database = null;
  }

  Future<List<Item>> readItems() async {
    final db = await database;
    final links = <int, Set<int>>{};
    for (final row in await db.query('item_collections')) {
      links.putIfAbsent(row['itemId'] as int, () => {}).add(row['collectionId'] as int);
    }
    final rows = await db.query('items', orderBy: 'createdAt DESC');
    return [for (final r in rows) Item.fromRow(r, collectionIds: links[r['id']] ?? {})];
  }

  Future<Item?> readItem(int id) async {
    final db = await database;
    final rows = await db.query('items', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final links = await db.query('item_collections', where: 'itemId = ?', whereArgs: [id]);
    return Item.fromRow(rows.first, collectionIds: {for (final l in links) l['collectionId'] as int});
  }

  Future<bool> originExists(String origin) async {
    final db = await database;
    return (await db.query('items', where: 'origin = ?', whereArgs: [origin], limit: 1)).isNotEmpty;
  }

  /// Inserts [item], or overwrites the row with its id, and sets its
  /// collections. Returns the item with its id.
  Future<Item> saveItem(Item item) async {
    final db = await database;
    return db.transaction((txn) async {
      final int id;
      if (item.id == null) {
        id = await txn.insert('items', item.toRow());
      } else {
        id = item.id!;
        // A deleted item put back by undo has no row left to update.
        final updated = await txn.update('items', item.toRow(), where: 'id = ?', whereArgs: [id]);
        if (updated == 0) await txn.insert('items', item.toRow());
      }
      await txn.delete('item_collections', where: 'itemId = ?', whereArgs: [id]);
      for (final c in item.collectionIds) {
        await txn.insert('item_collections', {'itemId': id, 'collectionId': c});
      }
      return item.copyWith(id: id);
    });
  }

  Future<void> deleteItem(int id) async {
    final db = await database;
    await db.delete('items', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Collection>> readCollections() async {
    final db = await database;
    return [for (final r in await db.query('collections', orderBy: 'name COLLATE NOCASE')) Collection.fromRow(r)];
  }

  Future<void> saveCollection(Collection c) async {
    final db = await database;
    if (c.id == null) {
      await db.insert('collections', c.toRow());
    } else {
      final updated = await db.update('collections', c.toRow(), where: 'id = ?', whereArgs: [c.id]);
      if (updated == 0) await db.insert('collections', c.toRow());
    }
  }

  Future<void> deleteCollection(int id) async {
    final db = await database;
    await db.delete('collections', where: 'id = ?', whereArgs: [id]);
  }
}
