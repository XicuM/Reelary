import 'package:flutter_dotenv/flutter_dotenv.dart';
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

  static Future<String?> getGeminiApiKey() => _read(_geminiApiKeyKey);

  // Get Effective Gemini API Key (Settings > .env)
  static Future<String?> getEffectiveGeminiKey() async {
    final key = await _read(_geminiApiKeyKey);
    if (key != null && key.isNotEmpty) return key;
    return dotenv.env['GEMINI_API_KEY'];
  }

  static Future<bool> hasGeminiKey() async {
    final key = await getEffectiveGeminiKey();
    return key != null && key.isNotEmpty;
  }

  static Future<void> setGeminiApiKey(String key) =>
      _secure.write(key: _geminiApiKeyKey, value: key);

  static Future<String?> getRapidApiKey() => _read(_rapidApiKeyKey);

  // Get Effective RapidAPI Key (Settings > .env)
  static Future<String?> getEffectiveRapidApiKey() async {
    final key = await _read(_rapidApiKeyKey);
    if (key != null && key.isNotEmpty) return key;
    return dotenv.env['RAPIDAPI_KEY'];
  }

  static Future<bool> hasRapidApiKey() async {
    final key = await getEffectiveRapidApiKey();
    return key != null && key.isNotEmpty;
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

  // Check if API keys are configured
  static Future<bool> hasApiKeys() async {
    return (await hasGeminiKey()) || (await hasRapidApiKey());
  }
}
