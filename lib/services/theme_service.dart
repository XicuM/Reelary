import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's accent and light/dark mode. The accent is the one picked in
/// Settings, else the system's (Material You on Android, Omarchy's theme on
/// Linux), else deep orange.
class ThemeService extends ChangeNotifier {
  ThemeService._();
  static final instance = ThemeService._();

  static const fallbackSeed = Color(0xFFE06D53);

  Color? _picked;
  ThemeMode _mode = ThemeMode.system;
  Color? _omarchyAccent;
  Color? _omarchyBackground;
  ThemeMode? _omarchyMode;
  StreamSubscription<FileSystemEvent>? _watch;

  /// The accent picked in Settings; null follows the system's.
  Color? get picked => _picked;
  ThemeMode get mode => _picked == null && _mode == ThemeMode.system ? _omarchyMode ?? _mode : _mode;
  ThemeMode get selectedMode => _mode;

  /// Omarchy's accent on Linux, null elsewhere or without an Omarchy theme.
  Color? get omarchyAccent => _omarchyAccent;

  /// Omarchy's background, used for the dark surfaces.
  Color? get omarchyBackground => _omarchyBackground;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final seed = prefs.getInt('theme_seed');
    if (seed != null) _picked = Color(seed);
    _mode = ThemeMode.values.asNameMap()[prefs.getString('theme_mode')] ?? ThemeMode.system;
    if (Platform.isLinux) {
      _readOmarchy();
      final dir = Directory('${Platform.environment['HOME']}/.local/state/omarchy/current');
      if (dir.existsSync()) _watch = dir.watch().listen((_) => _readOmarchy());
    }
  }

  Future<void> setSeed(Color? seed) async {
    _picked = seed;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    seed == null ? await prefs.remove('theme_seed') : await prefs.setInt('theme_seed', seed.toARGB32());
  }

  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('theme_mode', mode.name);
  }

  void _readOmarchy() {
    final file = File('${Platform.environment['HOME']}/.local/state/omarchy/current/theme/colors.toml');
    if (!file.existsSync()) return;
    final lines = file.readAsLinesSync();
    String? value(String key) => lines
        .map((l) => RegExp('^\\s*$key\\s*=\\s*["\']#?([^"\']+)["\']').firstMatch(l)?.group(1))
        .whereType<String>()
        .firstOrNull;
    Color? color(String key) {
      final hex = int.tryParse(value(key) ?? '', radix: 16);
      return hex == null ? null : Color(0xFF000000 | hex);
    }

    final accent = color('accent');
    final background = color('background');
    final mode = switch (value('mode')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => null,
    };
    if (accent == _omarchyAccent && background == _omarchyBackground && mode == _omarchyMode) return;
    _omarchyAccent = accent;
    _omarchyBackground = background;
    _omarchyMode = mode;
    notifyListeners();
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }
}
