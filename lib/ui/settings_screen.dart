import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../data/db.dart';
import '../services/cooklang_files.dart';
import '../services/settings_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _geminiController = TextEditingController();
  final _rapidApiController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading settings: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      await SettingsService.setGeminiApiKey(_geminiController.text.trim());
      await SettingsService.setRapidApiKey(_rapidApiController.text.trim());

      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearMaterialBanners()
          ..showSnackBar(
            const SnackBar(content: Text('Settings saved'), behavior: SnackBarBehavior.floating),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving settings: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportCooklang() async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final count = await exportRecipesToDirectory(dir, await Db.instance.readItems());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported $count recipes as Cooklang files.'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error exporting Cooklang: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _importCooklang() async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir == null) return;
      final (:imported, :failed) = await importRecipesFromDirectory(dir);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Imported $imported new recipes.${failed > 0 ? ' $failed could not be read.' : ''}'),
            backgroundColor: failed > 0 ? null : Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error importing Cooklang: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: SafeArea(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                        child: Text('Settings', style: theme.textTheme.headlineSmall),
                      ),
                      // Header
                      Card(
                        color: colorScheme.primaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Icon(Icons.key, color: colorScheme.onPrimaryContainer),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'API Configuration',
                                      style: theme.textTheme.titleLarge?.copyWith(
                                        color: colorScheme.onPrimaryContainer,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Reelary needs these keys to download and read posts',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Gemini API Key
                      Text(
                        'Gemini API Key',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _geminiController,
                        obscureText: _obscureGemini,
                        decoration: InputDecoration(
                          hintText: 'Enter your Gemini API key',
                          prefixIcon: const Icon(Icons.vpn_key),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureGemini ? Icons.visibility : Icons.visibility_off,
                            ),
                            onPressed: () {
                              setState(() => _obscureGemini = !_obscureGemini);
                            },
                          ),
                          helperText: 'Get your key from ai.google.dev',
                          helperMaxLines: 2,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // RapidAPI Key
                      Text(
                        'RapidAPI Key',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _rapidApiController,
                        obscureText: _obscureRapid,
                        decoration: InputDecoration(
                          hintText: 'Enter your RapidAPI key',
                          prefixIcon: const Icon(Icons.cloud),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureRapid ? Icons.visibility : Icons.visibility_off,
                            ),
                            onPressed: () {
                              setState(() => _obscureRapid = !_obscureRapid);
                            },
                          ),
                          helperText: 'Get your key from rapidapi.com',
                          helperMaxLines: 2,
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Instructions Card
                      Card(
                        color: colorScheme.surfaceContainerHighest,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.info_outline, color: colorScheme.primary),
                                  const SizedBox(width: 8),
                                  Text(
                                    'How to get API keys',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _buildInstruction('1', 'Gemini API: Visit ai.google.dev/gemini-api'),
                              const SizedBox(height: 8),
                              _buildInstruction('2',
                                  'RapidAPI: Visit rapidapi.com and subscribe to Instagram API (TikTok needs no key)'),
                              const SizedBox(height: 8),
                              _buildInstruction('3', 'Copy your keys and paste them above'),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Data Management
                      Card(
                        color: colorScheme.surfaceContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.storage, color: colorScheme.primary),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Data Management',
                                      style: theme.textTheme.titleLarge?.copyWith(
                                        color: colorScheme.onSurface,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Export recipes as Cooklang files, one folder per recipe with one .cook file per variation. Import reads the same layout.',
                                style: theme.textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _exportCooklang,
                                      icon: const Icon(Icons.upload_file),
                                      label: const Text('Export Cooklang'),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _importCooklang,
                                      icon: const Icon(Icons.download_for_offline),
                                      label: const Text('Import Cooklang'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Save Button
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isLoading ? null : _saveSettings,
                          icon: const Icon(Icons.save),
                          label: const Text('Save keys'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildInstruction(String number, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: Text(
            number,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}
