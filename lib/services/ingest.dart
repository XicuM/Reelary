import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/db.dart';
import '../models/item.dart';
import 'background_processing_service.dart';
import 'cooklang_files.dart';
import 'gemini_service.dart';
import 'geocoding_service.dart';
import 'media_service.dart';
import 'video_service.dart';

class AlreadySaved implements Exception {
  @override
  String toString() => 'This is already in your library.';
}

final _changes = StreamController<void>.broadcast();

/// Fires after an item is saved, so the library can reload.
Stream<void> get libraryChanges => _changes.stream;

Future<void> _queue = Future.value();

/// Saves one item with [importItem], showing progress and errors in the
/// notification. Runs one at a time, in the order requested. Returns whether
/// the item was saved.
Future<bool> ingest(List<String> inputs, {ContentType type = ContentType.auto, Item? replacing}) {
  final result = _queue.then((_) async {
    final bg = BackgroundProcessingService();
    await bg.startService();
    try {
      final saved = await importItem(inputs, type: type, replacing: replacing);
      final found = saved.sections.map((s) => s.icon).join(' ');
      bg.updateNotification(title: 'Saved $found', content: saved.title);
      await Future.delayed(const Duration(seconds: 2));
      return true;
    } catch (e) {
      bg.updateNotification(title: 'Could not save', content: e.toString().replaceFirst('Exception: ', ''));
      await Future.delayed(const Duration(seconds: 4));
      return false;
    } finally {
      await bg.stopService();
    }
  });
  _queue = result;
  return result;
}

/// Saves one item from [inputs] and returns it.
///
/// [inputs] is one Instagram/TikTok link, local images and videos, or .cook
/// files (one per variation). [type] other than auto looks only for that
/// section. [replacing] is read again: its content is swapped for the new
/// one, and it keeps its id, date, collections, note and source.
Future<Item> importItem(List<String> inputs, {ContentType type = ContentType.auto, Item? replacing}) async {
  void step(String content, int progress) => BackgroundProcessingService().updateNotification(
        title: 'Saving',
        content: content,
        showProgress: true,
        progress: progress,
      );
  Future<void> checkNew(String? origin) async {
    if (replacing == null && origin != null && await Db.instance.originExists(origin)) throw AlreadySaved();
  }

  if (inputs.isEmpty) throw Exception('Nothing to save.');
  final post = inputs.length == 1 ? MediaService.urlPattern.firstMatch(inputs.single)?.group(0) : null;
  if (post == null && !inputs.every((path) => File(path).existsSync())) {
    throw Exception('Use an Instagram or TikTok link, or photo, video or .cook files.');
  }

  // Files this import made, removed again if it fails.
  final created = <String>[];
  try {
    Item item;
    if (post == null && inputs.every((path) => path.endsWith('.cook'))) {
      item = await readCooklangItem(inputs);
      await checkNew(item.origin);
    } else {
      final origin = post != null ? MediaService.extractPostId(post) : replacing?.origin;
      await checkNew(origin);

      final List<String> media;
      String? caption = replacing?.caption;
      if (post != null) {
        step('Downloading...', 20);
        final download = await MediaService().downloadPost(post);
        media = download.media;
        caption = download.caption ?? caption;
        created.addAll(media);
      } else {
        // Shared files can live in a cache that gets cleared, so keep a copy.
        final dir = (await MediaService.libraryDir()).path;
        media = [
          for (final path in inputs)
            if (p.isWithin(dir, path))
              path
            else
              (await File(path).copy(p.join(dir, '${DateTime.now().microsecondsSinceEpoch}_${p.basename(path)}'))).path,
        ];
        created.addAll(media.where((path) => !inputs.contains(path)));
      }
      if (media.isEmpty) throw Exception('No media found in post.');

      step('Making a thumbnail...', 40);
      final thumbnail = await VideoService().generateThumbnail(media.first);
      if (thumbnail != null && thumbnail != replacing?.thumbnail) created.add(thumbnail);

      step(type == ContentType.auto ? 'Reading the post...' : 'Looking for the ${type.label.toLowerCase()}...', 60);
      final extracted = await GeminiService().extract(mediaPaths: media, caption: caption, type: type);

      step('Finding places on the map...', 85);
      final geocoding = GeocodingService();
      final places = [
        for (final place in extracted.places)
          place.onMap ? place : await geocoding.locate(place) ?? place,
      ];

      item = extracted.copyWith(
        places: places,
        origin: origin,
        sourceUrl: post ?? replacing?.sourceUrl,
        caption: caption,
        media: media,
        thumbnail: thumbnail,
      );
    }

    if (replacing != null) {
      item = item.copyWith(
        id: replacing.id,
        createdAt: replacing.createdAt,
        collectionIds: replacing.collectionIds,
        note: replacing.note,
        origin: replacing.origin,
        sourceUrl: replacing.sourceUrl,
      );
    }
    final saved = await Db.instance.saveItem(item);

    final kept = _files(saved);
    for (final path in _files(replacing)) {
      if (!kept.contains(path) && await File(path).exists()) await File(path).delete();
    }
    _changes.add(null);
    return saved;
  } catch (_) {
    for (final path in created) {
      if (await File(path).exists()) await File(path).delete();
    }
    rethrow;
  }
}

Set<String> _files(Item? item) => {if (item?.thumbnail != null) item!.thumbnail!, ...?item?.media};

/// Saves an edit made in the app and tells the library.
Future<Item> saveEdit(Item item) async {
  final saved = await Db.instance.saveItem(item);
  _changes.add(null);
  return saved;
}

/// Deletes [item] and its files.
Future<void> deleteItem(Item item) async {
  if (item.id != null) await Db.instance.deleteItem(item.id!);
  for (final path in _files(item)) {
    if (await File(path).exists()) await File(path).delete();
  }
  _changes.add(null);
}
