import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:reelary/data/db.dart';
import 'package:reelary/models/item.dart';
import 'package:reelary/services/ingest.dart';

void main() {
  late Directory dir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    Db.setName(inMemoryDatabasePath);
    dir = Directory.systemTemp.createTempSync('ingest_test');
  });

  tearDown(() async {
    await Db.instance.close();
    dir.deleteSync(recursive: true);
  });

  String cook(String name, String text) => (File(join(dir.path, name))..writeAsStringSync(text)).path;

  test('a single .cook file becomes a recipe item, and importing it twice is refused', () async {
    final path = cook('Toast.cook', 'Toast @bread{2} until golden.\n');
    final saved = await importItem([path]);
    expect(saved.title, 'Toast');
    expect(saved.origin, 'cook:Toast');
    expect(saved.sections, {Section.recipe});
    expect(saved.recipe!.variations.single.ingredients.single.name, 'bread');

    expect(() => importItem([path]), throwsA(isA<AlreadySaved>()));
  });

  test('reading again keeps the id, date, collections, note and source, and deletes unused files', () async {
    await Db.instance.saveCollection(Collection(name: 'Trip'));
    final tripId = (await Db.instance.readCollections()).single.id!;
    final oldVideo = File(join(dir.path, 'old.mp4'))..writeAsStringSync('v');
    final old = await Db.instance.saveItem(Item(
      title: 'Old',
      sourceUrl: 'https://example.com/old',
      origin: 'abc',
      note: 'mine',
      createdAt: DateTime(2020),
      collectionIds: {tripId},
      media: [oldVideo.path],
      places: [Place(name: 'Somewhere')],
    ));

    final saved = await importItem([cook('New.cook', 'Mix @oats{100%g}.\n')], replacing: old);

    expect(saved.id, old.id);
    expect(saved.createdAt, DateTime(2020));
    expect(saved.collectionIds, {tripId});
    expect(saved.note, 'mine');
    expect(saved.origin, 'abc');
    expect(saved.sourceUrl, 'https://example.com/old');
    expect(saved.sections, {Section.recipe});
    final stored = await Db.instance.readItems();
    expect(stored, hasLength(1));
    expect(stored.single.collectionIds, {tripId});
    expect(oldVideo.existsSync(), isFalse);
  });

  test('text that is neither a link nor a file is refused', () async {
    expect(() => importItem(['hello']), throwsException);
  });

  test('deleting a collection keeps its items', () async {
    await Db.instance.saveCollection(Collection(name: 'Trip'));
    final tripId = (await Db.instance.readCollections()).single.id!;
    await Db.instance.saveItem(Item(title: 'A', createdAt: DateTime.now(), collectionIds: {tripId}));
    await Db.instance.deleteCollection(tripId);
    final items = await Db.instance.readItems();
    expect(items.single.collectionIds, isEmpty);
  });
}
