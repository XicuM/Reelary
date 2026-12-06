import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/item.dart';
import 'settings_service.dart';

class GeminiService {
  Future<String> _getApiKey() async {
    // Try to get API key from settings first, then fallback to .env
    String? apiKey = await SettingsService.getEffectiveGeminiKey();
    
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception(
          'GEMINI_API_KEY not found. Please configure it in Settings or add to .env file.');
    }
    return apiKey;
  }

  Future<GenerativeModel> _getModel() async {
    final apiKey = await _getApiKey();
    return GenerativeModel(
      model: 'gemini-3.5-flash-lite',
      apiKey: apiKey,
      generationConfig: GenerationConfig(responseMimeType: 'application/json'),
    );
  }

  String _getMimeType(String filePath) {
    final ext = filePath.split('.').last.toLowerCase();
    switch (ext) {
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'avi':
        return 'video/x-msvideo';
      case 'wmv':
        return 'video/x-ms-wmv';
      case 'mpg':
      case 'mpeg':
        return 'video/mpeg';
      case 'webm':
        return 'video/webm';
      case 'flv':
        return 'video/x-flv';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      case 'heif':
        return 'image/heif';
      default:
        return 'video/mp4'; // Default fallback
    }
  }

  static const Duration _rateLimitWindow = Duration(minutes: 1);
  static const int _maxRequestsPerWindow = 15;
  static const String _prefsKey = 'gemini_request_timestamps';

  Future<void> _enforceRateLimit() async {
    final prefs = await SharedPreferences.getInstance();
    
    while (true) {
      final now = DateTime.now();
      
      // 1. Load and parse timestamps
      List<String> storedTimestamps = prefs.getStringList(_prefsKey) ?? [];
      List<DateTime> timestamps = storedTimestamps
          .map((ts) => DateTime.tryParse(ts))
          .where((dt) => dt != null)
          .cast<DateTime>()
          .toList();

      // 2. Prune timestamps older than the window
      timestamps.removeWhere((t) => now.difference(t) > _rateLimitWindow);

      // 3. Check if we have space in the window
      if (timestamps.length < _maxRequestsPerWindow) {
        timestamps.add(now); // Reserve the slot
        // Save back to prefs
        await prefs.setStringList(_prefsKey, timestamps.map((t) => t.toIso8601String()).toList());
        return; // Proceed
      }

      // 4. If full, calculate wait time based on the oldest request
      // We sort just in case, though they should be chronological
      timestamps.sort();
      final oldest = timestamps.first;
      final timeSinceOldest = now.difference(oldest);
      final waitTime = _rateLimitWindow - timeSinceOldest + const Duration(milliseconds: 200); // + buffer

      if (waitTime > Duration.zero) {
        debugPrint('Client-side rate limit ($_maxRequestsPerWindow/min) reached. Waiting ${waitTime.inSeconds}s...');
        await Future.delayed(waitTime);
        // After waiting, loop repeats to re-check storage (in case another process updated it, theoretically)
      } else {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }
  }

  Future<T> _retryWithBackoff<T>(Future<T> Function() operation, {int maxRetries = 3}) async {
    int attempts = 0;
    while (true) {
      await _enforceRateLimit();
      try {
        return await operation();
      } catch (e) {
        attempts++;
        if (attempts >= maxRetries) rethrow;

        if (e.toString().contains('429') || e.toString().contains('quota')) {
          // Exponential backoff: 2s, 4s, 8s
          final delay = Duration(seconds: 2 * attempts);
          debugPrint('Quota exceeded. Retrying in ${delay.inSeconds} seconds... (Attempt $attempts/$maxRetries)');
          await Future.delayed(delay);
        } else {
          rethrow;
        }
      }
    }
  }

  /// Reads a post's media and caption into an item without media or id.
  /// [type] other than auto fills only that section.
  Future<Item> extract({required List<String> mediaPaths, String? caption, ContentType type = ContentType.auto}) {
    return _retryWithBackoff(() async {
      final parts = <Part>[TextPart(extractionPrompt(caption: caption, type: type, today: DateTime.now()))];
      for (final path in mediaPaths) {
        final file = File(path);
        if (await file.exists()) parts.add(DataPart(_getMimeType(path), await file.readAsBytes()));
      }
      final response = await (await _getModel()).generateContent([Content.multi(parts)]);
      final text = response.text;
      if (text == null) throw Exception('Gemini returned nothing.');
      return parseExtraction(jsonDecode(text) as Map<String, dynamic>, type);
    });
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
