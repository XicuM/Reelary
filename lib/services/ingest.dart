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
int _waiting = 0;

/// Saves one item with [importItem], showing progress and errors in the
/// notification. Runs one at a time, in the order requested. Returns whether
/// the item was saved.
Future<bool> ingest(List<String> inputs,
    {ContentType type = ContentType.auto, Item? replacing, Set<int> collectionIds = const {}}) {
  _waiting++;
  final result = _queue.then((_) async {
    _waiting--;
    final bg = BackgroundProcessingService();
    var failed = false;
    try {
      await bg.startService();
      final saved = await importItem(inputs, type: type, replacing: replacing, collectionIds: collectionIds);
      final found = saved.sections.map((s) => s.icon).join(' ');
      bg.updateNotification(title: 'Saved $found', content: saved.title);
      // Leave the result up for a moment, unless the next save replaces it.
      if (_waiting == 0) await Future.delayed(const Duration(seconds: 2));
      return true;
    } catch (e) {
      failed = true;
      final reason = e.toString().replaceFirst('Exception: ', '');
      bg.updateNotification(title: 'Could not save', content: reason);
      // The notification goes with the service; the app keeps the error until dismissed.
      bg.showError('Could not save', reason,
          retry: e is AlreadySaved
              ? null
              : () => ingest(inputs, type: type, replacing: replacing, collectionIds: collectionIds));
      await Future.delayed(const Duration(seconds: 4));
      return false;
    } finally {
      await bg.stopService(keepOverlay: failed);
    }
  });
  // A failed save must not stop the ones queued after it.
  _queue = result.then((_) {}, onError: (_) {});
  return result;
}

/// Saves one item from [inputs] and returns it.
///
/// [inputs] is one Instagram/TikTok link, local images and videos, or .cook
/// files (one per variation). [type] other than auto looks only for that
/// section. [replacing] is read again: with [ContentType.auto] its content
/// is swapped for the new one, keeping its id, date, collections, note and
/// source; with another type only that section is replaced and the rest of
/// the item stays. Either way the item is as it is when the new content is
/// saved, so edits made meanwhile stay. A new item goes into [collectionIds].
Future<Item> importItem(List<String> inputs,
    {ContentType type = ContentType.auto, Item? replacing, Set<int> collectionIds = const {}}) async {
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
      final current = await Db.instance.readItem(replacing.id!);
      if (current == null) throw Exception('This item was deleted.');
      item = switch (type.section) {
        null => item,
        Section.recipe => current.copyWith(recipe: item.recipe),
        Section.place => current.copyWith(places: item.places),
        Section.workout => current.copyWith(workout: item.workout),
        Section.event => current.copyWith(events: item.events),
        Section.work => current.copyWith(works: item.works),
      }
          .copyWith(media: item.media, thumbnail: item.thumbnail, caption: item.caption);
      item = item.copyWith(
        id: current.id,
        createdAt: current.createdAt,
        collectionIds: current.collectionIds,
        note: current.note,
        origin: current.origin,
        sourceUrl: current.sourceUrl,
      );
    } else {
      item = item.copyWith(collectionIds: collectionIds);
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

/// Deletes [item] from the library. Its files stay until [deleteFiles], so
/// the delete can be undone with [saveEdit].
Future<void> deleteItem(Item item) async {
  if (item.id != null) await Db.instance.deleteItem(item.id!);
  _changes.add(null);
}

/// Deletes the files of a deleted [item].
Future<void> deleteFiles(Item item) async {
  for (final path in _files(item)) {
    if (await File(path).exists()) await File(path).delete();
  }
}
