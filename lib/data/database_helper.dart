import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:io' show Platform;
import '../models/recipe.dart';
import '../models/folder.dart';
import '../models/place.dart';
import '../models/tag.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Future<Database>? _database;

  DatabaseHelper._init();

  static String _dbName = 'recipes.db';

  /// Use this method to set a custom database name, primarily for testing.
  /// This must be called before accessing the [database] property.
  static void setDbName(String name) {
    _dbName = name;
    _database = null;
  }

  Future<Database> get database => _database ??= _initDB(_dbName);

  Future<Database> _initDB(String filePath) async {
    // Initialize FFI for desktop platforms
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasesPath();
    final path = filePath == inMemoryDatabasePath ? filePath : join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 10,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Add folders table
      const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
      const textType = 'TEXT NOT NULL';
      await db.execute('''
CREATE TABLE IF NOT EXISTS folders ( 
  id $idType, 
  name $textType,
  emoji $textType,
  dateCreated $textType,
  dateModified $textType
  )
''');

      // Add folderId column to recipes
      await db.execute('''
ALTER TABLE recipes ADD COLUMN folderId INTEGER
''');
    }

    if (oldVersion < 3) {
      // Add reelId column to recipes with unique constraint
      await db.execute('''
ALTER TABLE recipes ADD COLUMN reelId TEXT
''');

      // Note: SQLite ALTER TABLE doesn't support adding UNIQUE constraint
      // Uniqueness will be enforced at the application level and in new databases
    }

    if (oldVersion < 4) {
      // Add videoPath column to store local video file path
      await db.execute('''
ALTER TABLE recipes ADD COLUMN videoPath TEXT
''');
    }

    if (oldVersion < 5) {
      // Add entryType column to folders
      await db.execute('''
ALTER TABLE folders ADD COLUMN entryType TEXT DEFAULT 'recipe'
''');

      // Create tags table
      await db.execute('''
CREATE TABLE IF NOT EXISTS tags (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  icon TEXT NOT NULL,
  color TEXT NOT NULL
)
''');

      // Create places table
      await db.execute('''
CREATE TABLE IF NOT EXISTS places (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  videoUrl TEXT NOT NULL,
  screenshotPath TEXT,
  videoPath TEXT,
  locations TEXT NOT NULL,
  description TEXT NOT NULL,
  dateCreated TEXT NOT NULL,
  folderId INTEGER,
  reelId TEXT UNIQUE,
  tagIds TEXT NOT NULL,
  FOREIGN KEY (folderId) REFERENCES folders (id) ON DELETE SET NULL
)
''');
    }

    if (oldVersion < 6) {
      // Add thumbnailData column to recipes and places
      await db.execute('''
ALTER TABLE recipes ADD COLUMN thumbnailData BLOB
''');
      await db.execute('''
ALTER TABLE places ADD COLUMN thumbnailData BLOB
''');
    }

    if (oldVersion < 7) {
      // Add mediaPaths column (JSON list of strings) to recipes and places
      await db.execute('''
ALTER TABLE recipes ADD COLUMN mediaPaths TEXT DEFAULT '[]'
''');
      await db.execute('''
ALTER TABLE places ADD COLUMN mediaPaths TEXT DEFAULT '[]'
''');
    }

    if (oldVersion < 8) {
      // Add variations column (JSON list of RecipeVariation) to recipes
      await db.execute('''
ALTER TABLE recipes ADD COLUMN variations TEXT DEFAULT '[]'
''');
    }

    if (oldVersion < 9) {
      await db.execute('''
ALTER TABLE recipes ADD COLUMN completedSteps TEXT DEFAULT '[]'
''');
    }

    if (oldVersion < 10) {
      // Steps move from the recipe into each variation, so each variation
      // can be a standalone recipe. Rebuild the table to drop the legacy
      // ingredients and steps columns.
      final rows = await db.query('recipes');
      await db.execute('ALTER TABLE recipes RENAME TO recipes_old');
      await _createRecipesTable(db);
      for (final row in rows) {
        await db.insert('recipes', convertLegacyRecipeRow(row));
      }
      await db.execute('DROP TABLE recipes_old');
    }
  }

  /// Converts a recipe row from schema 9 or earlier (shared steps and
  /// ingredients columns) to the current schema. Rows already in the current
  /// schema are returned unchanged.
  static Map<String, Object?> convertLegacyRecipeRow(Map<String, Object?> row) {
    if (!row.containsKey('steps')) return row;
    final legacyIngredients =
        jsonDecode(row['ingredients'] as String? ?? '[]') as List;
    final legacySteps =
        List<String>.from(jsonDecode(row['steps'] as String? ?? '[]') as List);
    final legacyCompleted =
        List<int>.from(jsonDecode(row['completedSteps'] as String? ?? '[]') as List);
    final variations = jsonDecode(row['variations'] as String? ?? '[]') as List;
    final converted = variations.isEmpty
        ? [
            {
              'name': 'Original',
              'ingredients': legacyIngredients,
              'steps': legacySteps,
              'completedSteps': legacyCompleted,
            }
          ]
        : variations
            .map((v) => {...(v as Map), 'steps': legacySteps, 'completedSteps': legacyCompleted})
            .toList();
    return Map<String, Object?>.from(row)
      ..remove('ingredients')
      ..remove('steps')
      ..remove('completedSteps')
      ..['variations'] = jsonEncode(converted);
  }

  Future _createRecipesTable(Database db) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const textNullableType = 'TEXT';
    const intNullableType = 'INTEGER';

    await db.execute('''
CREATE TABLE recipes ( 
  id $idType, 
  title $textType,
  videoUrl $textType,
  screenshotPath $textNullableType,
  videoPath $textNullableType,
  authorComment $textNullableType,
  dateCreated $textType,
  folderId $intNullableType,
  reelId $textNullableType UNIQUE,
  thumbnailData BLOB,
  mediaPaths $textNullableType DEFAULT '[]',
  variations $textNullableType DEFAULT '[]',
  FOREIGN KEY (folderId) REFERENCES folders (id) ON DELETE SET NULL
  )
''');
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const textNullableType = 'TEXT';
    const intNullableType = 'INTEGER';

    await db.execute('''
CREATE TABLE folders ( 
  id $idType, 
  name $textType,
  emoji $textType,
  dateCreated $textType,
  dateModified $textType,
  entryType $textType DEFAULT 'recipe'
  )
''');

    await _createRecipesTable(db);

    await db.execute('''
CREATE TABLE tags ( 
  id $idType, 
  name $textType,
  icon $textType,
  color $textType
  )
''');

    await db.execute('''
CREATE TABLE places ( 
  id $idType, 
  title $textType,
  videoUrl $textType,
  screenshotPath $textNullableType,
  videoPath $textNullableType,
  locations $textType,
  description $textType,
  dateCreated $textType,
  folderId $intNullableType,
  reelId $textNullableType UNIQUE,
  tagIds $textType,
  thumbnailData BLOB,
  mediaPaths $textNullableType DEFAULT '[]',
  FOREIGN KEY (folderId) REFERENCES folders (id) ON DELETE SET NULL
  )
''');
  }

  Future<Recipe> create(Recipe recipe) async {
    final db = await instance.database;
    final id = await db.insert('recipes', recipe.toMap());
    return Recipe(
      id: id,
      title: recipe.title,
      videoUrl: recipe.videoUrl,
      screenshotPath: recipe.screenshotPath,
      videoPath: recipe.videoPath,
      variations: recipe.variations,
      authorComment: recipe.authorComment,
      dateCreated: recipe.dateCreated,
      folderId: recipe.folderId,
      reelId: recipe.reelId,
    );
  }

  Future<bool> recipeExistsByReelId(String reelId) async {
    final db = await instance.database;
    final result = await db.query(
      'recipes',
      where: 'reelId = ?',
      whereArgs: [reelId],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  Future<Recipe?> getRecipeByReelId(String reelId) async {
    final db = await instance.database;
    final result = await db.query(
      'recipes',
      where: 'reelId = ?',
      whereArgs: [reelId],
      limit: 1,
    );
    if (result.isNotEmpty) {
      return Recipe.fromMap(result.first);
    }
    return null;
  }

  Future<Recipe?> readRecipe(int id) async {
    final db = await instance.database;

    final maps = await db.query(
      'recipes',
      columns: null,
      where: 'id = ?',
      whereArgs: [id],
    );

    if (maps.isNotEmpty) {
      return Recipe.fromMap(maps.first);
    } else {
      return null;
    }
  }

  Future<List<Recipe>> readAllRecipes() async {
    final db = await instance.database;
    const orderBy = 'dateCreated DESC';
    final result = await db.query('recipes', orderBy: orderBy);

    return result.map((json) => Recipe.fromMap(json)).toList();
  }

  Future<int> update(Recipe recipe) async {
    final db = await instance.database;

    return db.update(
      'recipes',
      recipe.toMap(),
      where: 'id = ?',
      whereArgs: [recipe.id],
    );
  }

  Future<int> delete(int id) async {
    final db = await instance.database;

    return await db.delete(
      'recipes',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future close() async {
    final db = await instance.database;
    await db.close();
    _database = null;
  }

  // Folder operations
  Future<RecipeFolder> createFolder(RecipeFolder folder) async {
    final db = await instance.database;
    final id = await db.insert('folders', folder.toMap());
    return folder.copyWith(id: id);
  }

  Future<List<RecipeFolder>> readAllFolders() async {
    final db = await instance.database;
    const orderBy = 'dateModified DESC';
    final result = await db.query('folders', orderBy: orderBy);
    return result.map((json) => RecipeFolder.fromMap(json)).toList();
  }

  Future<RecipeFolder?> readFolder(int id) async {
    final db = await instance.database;
    final maps = await db.query(
      'folders',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isNotEmpty) {
      return RecipeFolder.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updateFolder(RecipeFolder folder) async {
    final db = await instance.database;
    return db.update(
      'folders',
      folder.toMap(),
      where: 'id = ?',
      whereArgs: [folder.id],
    );
  }

  Future<int> deleteFolder(int id) async {
    final db = await instance.database;
    return db.transaction((txn) async {
      await txn.update(
        'recipes',
        {'folderId': null},
        where: 'folderId = ?',
        whereArgs: [id],
      );
      await txn.update(
        'places',
        {'folderId': null},
        where: 'folderId = ?',
        whereArgs: [id],
      );
      return await txn.delete(
        'folders',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<List<Recipe>> readRecipesByFolder(int? folderId) async {
    final db = await instance.database;
    const orderBy = 'dateCreated DESC';
    final result = await db.query(
      'recipes',
      where: folderId == null ? 'folderId IS NULL' : 'folderId = ?',
      whereArgs: folderId == null ? null : [folderId],
      orderBy: orderBy,
    );
    return result.map((json) => Recipe.fromMap(json)).toList();
  }

  Future<int> getRecipeCountInFolder(int? folderId) async {
    final db = await instance.database;
    final result = await db.query(
      'recipes',
      columns: ['COUNT(*) as count'],
      where: folderId == null ? 'folderId IS NULL' : 'folderId = ?',
      whereArgs: folderId == null ? null : [folderId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // Place operations
  Future<Place> createPlace(Place place) async {
    final db = await instance.database;
    final id = await db.insert('places', place.toMap());
    return place.copyWith(id: id);
  }

  Future<bool> placeExistsByReelId(String reelId) async {
    final db = await instance.database;
    final result = await db.query(
      'places',
      where: 'reelId = ?',
      whereArgs: [reelId],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  Future<Place?> getPlaceByReelId(String reelId) async {
    final db = await instance.database;
    final result = await db.query(
      'places',
      where: 'reelId = ?',
      whereArgs: [reelId],
      limit: 1,
    );
    if (result.isNotEmpty) {
      return Place.fromMap(result.first);
    }
    return null;
  }

  Future<Place?> readPlace(int id) async {
    final db = await instance.database;
    final maps = await db.query(
      'places',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isNotEmpty) {
      return Place.fromMap(maps.first);
    }
    return null;
  }

  Future<List<Place>> readAllPlaces() async {
    final db = await instance.database;
    const orderBy = 'dateCreated DESC';
    final result = await db.query('places', orderBy: orderBy);
    return result.map((json) => Place.fromMap(json)).toList();
  }

  Future<List<Place>> readPlacesByFolder(int? folderId) async {
    final db = await instance.database;
    const orderBy = 'dateCreated DESC';
    final result = await db.query(
      'places',
      where: folderId == null ? 'folderId IS NULL' : 'folderId = ?',
      whereArgs: folderId == null ? null : [folderId],
      orderBy: orderBy,
    );
    return result.map((json) => Place.fromMap(json)).toList();
  }

  Future<List<Place>> readPlacesByTag(int tagId) async {
    final db = await instance.database;
    const orderBy = 'dateCreated DESC';
    final result = await db.query('places', orderBy: orderBy);
    final places = result.map((json) => Place.fromMap(json)).toList();
    return places.where((place) => place.tagIds.contains(tagId)).toList();
  }

  Future<int> updatePlace(Place place) async {
    final db = await instance.database;
    return db.update(
      'places',
      place.toMap(),
      where: 'id = ?',
      whereArgs: [place.id],
    );
  }

  Future<int> deletePlace(int id) async {
    final db = await instance.database;
    return await db.delete(
      'places',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> getPlaceCountInFolder(int? folderId) async {
    final db = await instance.database;
    final result = await db.query(
      'places',
      columns: ['COUNT(*) as count'],
      where: folderId == null ? 'folderId IS NULL' : 'folderId = ?',
      whereArgs: folderId == null ? null : [folderId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // Tag operations
  Future<PlaceTag> createTag(PlaceTag tag) async {
    final db = await instance.database;
    final id = await db.insert('tags', tag.toMap());
    return tag.copyWith(id: id);
  }

  Future<List<PlaceTag>> readAllTags() async {
    final db = await instance.database;
    const orderBy = 'name ASC';
    final result = await db.query('tags', orderBy: orderBy);
    return result.map((json) => PlaceTag.fromMap(json)).toList();
  }

  Future<PlaceTag?> readTag(int id) async {
    final db = await instance.database;
    final maps = await db.query(
      'tags',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (maps.isNotEmpty) {
      return PlaceTag.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updateTag(PlaceTag tag) async {
    final db = await instance.database;
    return db.update(
      'tags',
      tag.toMap(),
      where: 'id = ?',
      whereArgs: [tag.id],
    );
  }

  Future<int> deleteTag(int id) async {
    final db = await instance.database;
    return db.transaction((txn) async {
      final rows = await txn.query('places', columns: ['id', 'tagIds']);
      for (final row in rows) {
        final tagIds = List<int>.from(jsonDecode(row['tagIds'] as String) as List);
        if (!tagIds.contains(id)) continue;
        await txn.update(
          'places',
          {'tagIds': jsonEncode(tagIds.where((tid) => tid != id).toList())},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
      return await txn.delete(
        'tags',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }
}
