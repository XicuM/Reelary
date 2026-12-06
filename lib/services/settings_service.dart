import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _geminiApiKeyKey = 'gemini_api_key';
  static const String _rapidApiKeyKey = 'rapid_api_key';
  static const _secure = FlutterSecureStorage();

  // Keys saved by older versions in SharedPreferences are moved to secure
  // storage the first time they are read.
  static Future<String?> _read(String key) async {
    final stored = await _secure.read(key: key);
    if (stored != null) return stored;
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    if (legacy != null) {
      await _secure.write(key: key, value: legacy);
      await prefs.remove(key);
    }
    return legacy;
  }

  /// On desktop, a `.env` file (`KEY=value` lines) in the folder the app
  /// runs from is read at runtime. It is never bundled into a build.
  static Map<String, String>? _envFile;
  static String? _env(String name) {
    if (!Platform.isLinux && !Platform.isWindows && !Platform.isMacOS) return null;
    _envFile ??= {
      for (final line in File('.env').existsSync() ? File('.env').readAsLinesSync() : <String>[])
        if (line.contains('=') && !line.trimLeft().startsWith('#'))
          line.substring(0, line.indexOf('=')).trim():
              line.substring(line.indexOf('=') + 1).trim().replaceAll(RegExp(r'''^["']|["']$'''), ''),
    };
    final value = _envFile![name];
    return value == null || value.isEmpty ? null : value;
  }

  /// The key saved in Settings.
  static Future<String?> getGeminiApiKey() => _read(_geminiApiKeyKey);

  /// The key saved in Settings, else GEMINI_API_KEY from `.env` on desktop.
  static Future<String?> getEffectiveGeminiKey() async {
    final key = await getGeminiApiKey();
    return key != null && key.isNotEmpty ? key : _env('GEMINI_API_KEY');
  }

  static Future<bool> hasGeminiKey() async => await getEffectiveGeminiKey() != null;

  static Future<void> setGeminiApiKey(String key) =>
      _secure.write(key: _geminiApiKeyKey, value: key);

  /// The key saved in Settings.
  static Future<String?> getRapidApiKey() => _read(_rapidApiKeyKey);

  /// The key saved in Settings, else RAPIDAPI_KEY from `.env` on desktop.
  static Future<String?> getEffectiveRapidApiKey() async {
    final key = await getRapidApiKey();
    return key != null && key.isNotEmpty ? key : _env('RAPIDAPI_KEY');
  }

  static Future<void> setRapidApiKey(String key) =>
      _secure.write(key: _rapidApiKeyKey, value: key);

  // Clear all settings
  static Future<bool> clearAll() async {
    await _secure.delete(key: _geminiApiKeyKey);
    await _secure.delete(key: _rapidApiKeyKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_geminiApiKeyKey);
    await prefs.remove(_rapidApiKeyKey);
    return true;
  }
}
