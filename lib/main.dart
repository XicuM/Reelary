import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/library_provider.dart';
import 'ui/library_screen.dart';
import 'services/background_processing_service.dart';
import 'services/theme_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundProcessingService().initialize();
  await ThemeService.instance.load();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static ThemeData _theme(ColorScheme colors) => ThemeData(
        colorScheme: colors,
        useMaterial3: true,
        cardTheme: const CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  /// The scheme for [brightness]: the picked accent, else Android's Material You [system] scheme, else
  /// Omarchy's accent (Linux), else deep orange. With Omarchy's background, dark surfaces blend from it
  /// toward the accent.
  static ColorScheme _scheme(ThemeService t, ColorScheme? system, Brightness brightness) {
    if (t.picked == null && system != null) return system;
    final seed = t.picked ?? t.omarchyAccent ?? ThemeService.fallbackSeed;
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final bg = t.omarchyBackground;
    if (brightness != Brightness.dark || t.picked != null || bg == null) return scheme;
    return scheme.copyWith(
      surface: bg,
      surfaceContainerLowest: Color.lerp(bg, seed, 0.04)!,
      surfaceContainerLow: Color.lerp(bg, seed, 0.07)!,
      surfaceContainer: Color.lerp(bg, seed, 0.10)!,
      surfaceContainerHigh: Color.lerp(bg, seed, 0.14)!,
      surfaceContainerHighest: Color.lerp(bg, seed, 0.18)!,
      secondaryContainer: Color.lerp(bg, seed, 0.22)!,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => LibraryProvider(),
      child: ListenableBuilder(
        listenable: ThemeService.instance,
        builder: (context, home) => DynamicColorBuilder(
          builder: (lightDynamic, darkDynamic) => MaterialApp(
            title: 'Reelary',
            theme: _theme(_scheme(ThemeService.instance, lightDynamic, Brightness.light)),
            darkTheme: _theme(_scheme(ThemeService.instance, darkDynamic, Brightness.dark)),
            themeMode: ThemeService.instance.mode,
            home: home,
          ),
        ),
        child: const LibraryScreen(),
      ),
    );
  }
}
