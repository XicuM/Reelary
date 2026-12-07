import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../data/db.dart';
import '../services/cooklang_files.dart';
import '../services/settings_service.dart';
import '../services/theme_service.dart';
import 'actions.dart';
import 'brand_mark.dart';

const _accents = [
  ThemeService.fallbackSeed,
  Colors.red,
  Colors.pink,
  Colors.purple,
  Colors.indigo,
  Colors.blue,
  Colors.teal,
  Colors.green,
  Colors.amber,
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _geminiController = TextEditingController();
  final _rapidApiController = TextEditingController();
  bool _isLoading = false;
  bool _obscureGemini = true;
  bool _obscureRapid = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _geminiController.dispose();
    _rapidApiController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    setState(() => _isLoading = true);
    try {
      final geminiKey = await SettingsService.getGeminiApiKey();
      final rapidKey = await SettingsService.getRapidApiKey();

      if (geminiKey != null) _geminiController.text = geminiKey;
      if (rapidKey != null) _rapidApiController.text = rapidKey;
    } catch (e) {
      debugPrint('Could not load settings: $e');
      if (mounted) notify(context, 'Could not load your keys.', error: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _isLoading = true);
    try {
      await SettingsService.setGeminiApiKey(_geminiController.text.trim());
      await SettingsService.setRapidApiKey(_rapidApiController.text.trim());

      if (mounted) {
        ScaffoldMessenger.of(context).clearMaterialBanners();
        notify(context, 'Keys saved');
      }
    } catch (e) {
      debugPrint('Could not save settings: $e');
      if (mounted) notify(context, 'Could not save your keys. Try again.', error: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportCooklang() async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final count = await exportRecipesToDirectory(dir, await Db.instance.readItems());
      if (mounted) notify(context, 'Exported $count recipes as Cooklang files.');
    } catch (e) {
      debugPrint('Could not export: $e');
      if (mounted) notify(context, 'Could not export the recipes.', error: true);
    }
  }

  Future<void> _importCooklang() async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final (:imported, :failed) = await importRecipesFromDirectory(dir);
      if (mounted) notify(context, 'Imported $imported new recipes.${failed > 0 ? ' $failed could not be read.' : ''}');
    } catch (e) {
      debugPrint('Could not import: $e');
      if (mounted) notify(context, 'Could not import the recipes.', error: true);
    }
  }

  Widget _keyField(String label, TextEditingController controller, bool obscure, VoidCallback toggle, String help) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: controller,
          obscureText: obscure,
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: IconButton(
              tooltip: obscure ? 'Show' : 'Hide',
              icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
              onPressed: toggle,
            ),
            helperText: help,
            helperMaxLines: 2,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appearance = ThemeService.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (_isLoading) const LinearProgressIndicator(),
            Text('Appearance', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: appearance,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)),
                      ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode)),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode)),
                    ],
                    selected: {appearance.selectedMode},
                    onSelectionChanged: (s) => appearance.setMode(s.first),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Follow the system',
                        icon: Icon(appearance.picked == null ? Icons.check : Icons.wallpaper),
                        onPressed: () => appearance.setSeed(null),
                      ),
                      for (final color in _accents)
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: color),
                          icon: Icon(
                            Icons.check,
                            color: appearance.picked == color
                                ? (ThemeData.estimateBrightnessForColor(color) == Brightness.dark
                                    ? Colors.white
                                    : Colors.black)
                                : Colors.transparent,
                          ),
                          onPressed: () => appearance.setSeed(color),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            Text('API keys', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Reelary needs a Gemini key to read posts.', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            _keyField('Gemini API key', _geminiController, _obscureGemini,
                () => setState(() => _obscureGemini = !_obscureGemini), 'Get one at ai.google.dev/gemini-api'),
            _keyField('RapidAPI key (optional)', _rapidApiController, _obscureRapid,
                () => setState(() => _obscureRapid = !_obscureRapid),
                'Only for Instagram links, which need a subscription to an Instagram API on rapidapi.com. TikTok needs no key.'),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: _isLoading ? null : _saveSettings, child: const Text('Save keys')),
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            Text('Your recipes', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Export them as Cooklang files, one folder per recipe with one .cook file per variation. Import reads the same layout.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exportCooklang,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Export'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _importCooklang,
                    icon: const Icon(Icons.download_for_offline),
                    label: const Text('Import'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ReelaryMark(size: 20, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Text('Reelary', style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
