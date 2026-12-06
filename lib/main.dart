import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/library_provider.dart';
import 'ui/library_screen.dart';
import 'services/background_processing_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BackgroundProcessingService().initialize();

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

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => ChangeNotifierProvider(
        create: (_) => LibraryProvider(),
        child: MaterialApp(
          title: 'Reelary',
          theme: _theme(lightDynamic ?? ColorScheme.fromSeed(seedColor: Colors.deepOrange)),
          darkTheme: _theme(darkDynamic ?? ColorScheme.fromSeed(seedColor: Colors.deepOrange, brightness: Brightness.dark)),
          home: const LibraryScreen(),
        ),
      ),
    );
  }
}
