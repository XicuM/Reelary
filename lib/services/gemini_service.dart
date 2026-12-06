import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/item.dart';
import 'settings_service.dart';
import 'video_service.dart';

/// Reads posts with Gemini's REST API. Media goes up through the Files API,
/// which has no request size limit, and is deleted once read.
class GeminiService {
  static const _model = 'gemini-3.5-flash-lite';
  static const _base = 'https://generativelanguage.googleapis.com';
  static const _mimeTypes = {
    '.mp4': 'video/mp4',
    '.mov': 'video/quicktime',
    '.avi': 'video/x-msvideo',
    '.wmv': 'video/x-ms-wmv',
    '.mpg': 'video/mpeg',
    '.mpeg': 'video/mpeg',
    '.webm': 'video/webm',
    '.flv': 'video/x-flv',
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.png': 'image/png',
    '.webp': 'image/webp',
    '.heic': 'image/heic',
    '.heif': 'image/heif',
  };

  final http.Client _client;

  /// [apiKey] defaults to the one in Settings.
  final String? _apiKey;

  GeminiService({http.Client? client, String? apiKey})
      : _client = client ?? http.Client(),
        _apiKey = apiKey;

  /// The response's JSON, or an exception with Gemini's error message.
  static Map<String, dynamic> _json(http.Response r) {
    Object? body;
    try {
      body = jsonDecode(r.body);
    } on FormatException {
      body = null;
    }
    if (r.statusCode == 200 && body is Map<String, dynamic>) return body;
    final message = body is Map && body['error'] is Map ? body['error']['message'] : r.body;
    throw Exception('Gemini error ${r.statusCode}: $message');
  }

  /// Uploads [path] and waits until Gemini can use it. Returns its file
  /// resource: name, uri, mimeType and state.
  Future<Map<String, dynamic>> _upload(String path, Map<String, String> auth) async {
    final bytes = await File(path).readAsBytes();
    final start = await _client.post(
      Uri.parse('$_base/upload/v1beta/files'),
      headers: {
        ...auth,
        'X-Goog-Upload-Protocol': 'resumable',
        'X-Goog-Upload-Command': 'start',
        'X-Goog-Upload-Header-Content-Length': '${bytes.length}',
        'X-Goog-Upload-Header-Content-Type': _mimeTypes[p.extension(path).toLowerCase()] ?? 'video/mp4',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'file': {'display_name': p.basename(path)}
      }),
    );
    final url = start.headers['x-goog-upload-url'];
    if (url == null) {
      _json(start); // Throws Gemini's error, if it gave one.
      throw Exception('Gemini did not accept the upload.');
    }
    final done = await _client.post(
      Uri.parse(url),
      headers: {...auth, 'X-Goog-Upload-Offset': '0', 'X-Goog-Upload-Command': 'upload, finalize'},
      body: bytes,
    );
    var file = _json(done)['file'] as Map<String, dynamic>;

    // Videos are processed before they can be read.
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    while (file['state'] == 'PROCESSING') {
      if (DateTime.now().isAfter(deadline)) throw Exception('Gemini took too long to process ${p.basename(path)}.');
      await Future.delayed(const Duration(seconds: 2));
      file = _json(await _client.get(Uri.parse('$_base/v1beta/${file['name']}'), headers: auth));
    }
    if (file['state'] == 'FAILED') throw Exception('Gemini could not read ${p.basename(path)}.');
    return file;
  }

  /// Reads a post's media and caption into an item without media or id.
  /// [type] other than auto fills only that section.
  Future<Item> extract({required List<String> mediaPaths, String? caption, ContentType type = ContentType.auto}) async {
    final key = _apiKey ?? await SettingsService.getEffectiveGeminiKey();
    if (key == null || key.isEmpty) throw Exception('Add a Gemini API key in Settings.');
    final auth = {'x-goog-api-key': key};

    Future<Map<String, dynamic>> read(String path) async {
      final video = _mimeTypes[p.extension(path).toLowerCase()]?.startsWith('video/') ?? true;
      final small = video ? await VideoService().shrinkForReading(path) : null;
      try {
        return await _upload(small ?? path, auth);
      } finally {
        if (small != null) File(small).delete().ignore();
      }
    }

    final files = await Future.wait([
      for (final path in mediaPaths)
        if (File(path).existsSync()) read(path),
    ]);
    try {
      final body = jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': extractionPrompt(caption: caption, type: type, today: DateTime.now())},
              for (final f in files)
                {
                  'file_data': {'mime_type': f['mimeType'], 'file_uri': f['uri']}
                },
            ],
          }
        ],
        'generationConfig': {'responseMimeType': 'application/json'},
      });
      for (var attempt = 1;; attempt++) {
        final response = await _client.post(
          Uri.parse('$_base/v1beta/models/$_model:generateContent'),
          headers: {...auth, 'Content-Type': 'application/json'},
          body: body,
        );
        // Busy or over the per-minute quota: wait 2 s, then 4 s.
        if ((response.statusCode == 429 || response.statusCode == 503) && attempt < 3) {
          await Future.delayed(Duration(seconds: 2 * attempt));
          continue;
        }
        final candidates = _json(response)['candidates'];
        final content = candidates is List && candidates.isNotEmpty ? candidates.first['content'] : null;
        final parts = content is Map ? content['parts'] : null;
        final text = parts is List ? parts.map((part) => part['text'] ?? '').join() : '';
        if (text.isEmpty) throw Exception('Gemini returned nothing.');
        return parseExtraction(jsonDecode(text) as Map<String, dynamic>, type);
      }
    } finally {
      // Uploads expire after two days anyway, so a failed delete is fine.
      for (final f in files) {
        _client.delete(Uri.parse('$_base/v1beta/${f['name']}'), headers: auth).ignore();
      }
    }
  }
}

const _keys = {
  Section.recipe: 'recipe',
  Section.place: 'places',
  Section.workout: 'workout',
  Section.event: 'events',
  Section.work: 'works',
};

String extractionPrompt({String? caption, required ContentType type, required DateTime today}) {
  final section = type.section;
  final kinds = type.workKinds;
  final focus = section == null
      ? ''
      : '\nThe user saved this as a ${type.label}. Fill only "${_keys[section]}"'
          '${kinds == null ? '' : ' with kind ${kinds.join(' or ')}'}, plus title, summary, creator and transcript. '
          'Leave every other section empty.\n';
  final captionText = caption == null || caption.trim().isEmpty ? '(none)' : caption.trim();
  return '''
You turn a saved social media post (its media and caption) into structured notes.
Reply with JSON in this shape. Leave a section null or [] unless the post clearly contains it.
{
  "title": "short title",
  "summary": "1-2 sentences on what the post is about",
  "creator": "@handle if shown, else null",
  "transcript": "the words spoken and the text shown on screen, in the original language",
  "recipe": {"category": "Breakfast | Mains | Sides | Desserts | Drinks | Snacks", "servings": "4 or empty", "equipment": ["oven"],
             "variations": [{"name": "Original", "ingredients": [{"name": "flour", "quantity": "2", "unit": "cups"}], "steps": ["..."]}]},
  "places": [{"name": "", "address": "", "city": "", "country": "", "kind": "Eat & drink | Sights | Outdoors | Activities",
              "tip": "what to order or do there", "latitude": null, "longitude": null}],
  "workout": {"focus": "Full body | Upper body | Legs | Core | Cardio | Mobility", "equipment": ["dumbbells"],
              "exercises": [{"name": "", "sets": "3", "reps": "12", "duration": "", "rest": "60 s", "notes": ""}]},
  "events": [{"name": "", "start": "YYYY-MM-DD", "end": "YYYY-MM-DD", "time": "", "place": "", "link": "", "price": ""}],
  "works": [{"kind": "book | film | show | music | podcast | game", "name": "", "creator": "", "year": "", "why": "why it is recommended"}]
}
Rules:
- recipe only when the post teaches how to make something: its ingredients and steps are shown or said. A dish eaten or shown at a restaurant is not a recipe; put it in that place's "tip".
- Several versions of a recipe ("3 ways to make oats") are separate variations; otherwise one variation named "Original". Each variation has its own ingredients and its own steps, and the steps name the ingredients they use.
- Ingredient quantity is a number or fraction ("2", "1/2") or "to taste"; the unit goes in "unit" ("g", "tbsp") or is "".
- places only for specific places the post recommends or visits. Do not list a region or city on its own when spots inside it are named. Give coordinates only for well-known places.
- workout only when exercises are shown or listed.
- events only for something happening at a set time: a festival, pop-up, concert, market or limited menu. Fill dates only when the post states them; today is ${today.toIso8601String().substring(0, 10)}, and a date without a year is its next occurrence.
- works only for books, films, shows, music, podcasts or games the post recommends or reviews.
- Never guess. A missing value is better than an invented one.
$focus
Caption:
$captionText
''';
}

/// Turns Gemini's JSON into an item, dropping sections that are incomplete
/// or outside [type]. Throws when [type] asks for a section that is missing.
Item parseExtraction(Map<String, dynamic> json, ContentType type) {
  List<Map<String, dynamic>> maps(Object? v) =>
      v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
  String? text(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty || s == 'null' ? null : s;
  }

  var recipe = Recipe.fromMap(json['recipe']);
  if (recipe != null && !recipe.variations.any((v) => v.ingredients.isNotEmpty && v.steps.isNotEmpty)) {
    recipe = null;
  }
  final kinds = type.workKinds;
  final keep = type.section;
  bool wanted(Section s) => keep == null || keep == s;
  final item = Item(
    title: text(json['title']) ?? 'Saved post',
    summary: text(json['summary']) ?? '',
    creator: text(json['creator']),
    transcript: text(json['transcript']),
    createdAt: DateTime.now(),
    recipe: wanted(Section.recipe) ? recipe : null,
    places: wanted(Section.place)
        ? [for (final m in maps(json['places'])) Place.fromMap(m)].where((p) => p.name.isNotEmpty).toList()
        : [],
    workout: wanted(Section.workout) ? Workout.fromMap(json['workout']) : null,
    events: wanted(Section.event)
        ? [for (final m in maps(json['events'])) Event.fromMap(m)].where((e) => e.name.isNotEmpty).toList()
        : [],
    works: wanted(Section.work)
        ? [for (final m in maps(json['works'])) Work.fromMap(m)]
            .where((w) => w.name.isNotEmpty && (kinds == null || kinds.contains(w.kind)))
            .toList()
        : [],
  );
  if (keep != null && !item.sections.contains(keep)) {
    throw Exception('No ${type.label.toLowerCase()} found in this post.');
  }
  return item;
}
