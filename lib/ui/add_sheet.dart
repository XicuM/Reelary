import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/item.dart';
import '../services/ingest.dart';
import '../services/media_service.dart';

/// Lets the user save a link or files, choosing what to look for first.
/// [shared] holds what another app shared: a link, or file paths.
Future<void> showAddSheet(BuildContext context, {List<String> shared = const []}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AddSheet(shared: shared),
  );
}

class _AddSheet extends StatefulWidget {
  final List<String> shared;
  const _AddSheet({required this.shared});

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _link = TextEditingController();
  late final List<String> _files;
  ContentType _type = ContentType.auto;
  bool _fromClipboard = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final sharedLink = widget.shared.length == 1 ? MediaService.urlPattern.firstMatch(widget.shared.single)?.group(0) : null;
    _files = sharedLink == null ? widget.shared : [];
    if (sharedLink != null) {
      _link.text = sharedLink;
    } else if (widget.shared.isEmpty) {
      Clipboard.getData(Clipboard.kTextPlain).then((data) {
        final link = MediaService.urlPattern.firstMatch(data?.text ?? '')?.group(0);
        if (link != null && mounted && _link.text.isEmpty) {
          setState(() {
            _link.text = link;
            _fromClipboard = true;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _save(List<String> inputs) {
    Navigator.pop(context);
    ingest(inputs, type: _type);
  }

  void _saveLink() {
    if (_files.isNotEmpty) return _save(_files);
    final link = MediaService.urlPattern.firstMatch(_link.text)?.group(0);
    if (link == null) {
      setState(() => _error = 'Paste an Instagram or TikTok link.');
      return;
    }
    _save([link]);
  }

  Future<void> _pick(FileType type, {List<String>? extensions}) async {
    final picked = await FilePicker.platform.pickFiles(type: type, allowedExtensions: extensions, allowMultiple: true);
    final paths = picked?.files.map((f) => f.path).whereType<String>().toList() ?? [];
    if (paths.isNotEmpty && mounted) _save(paths);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add to Reelary', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          if (_files.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.attach_file),
              title: Text(_files.length == 1 ? p.basename(_files.single) : '${_files.length} files'),
            )
          else
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Instagram or TikTok link',
                prefixIcon: const Icon(Icons.link),
                helperText: _fromClipboard ? 'From your clipboard' : null,
                errorText: _error,
              ),
              onChanged: (_) => setState(() {
                _error = null;
                _fromClipboard = false;
              }),
              onSubmitted: (_) => _saveLink(),
            ),
          const SizedBox(height: 20),
          Text('What is it?', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in ContentType.values)
                ChoiceChip(
                  label: Text('${type.icon} ${type.label}'),
                  selected: _type == type,
                  onSelected: (_) => setState(() => _type = type),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _type == ContentType.auto
                ? 'Reelary saves everything it finds: recipes, places, workouts, events, books and more.'
                : 'Reelary only looks for the ${_type.label.toLowerCase()}.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          if (_files.isEmpty) ...[
            Text('Or save from your device', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pick(FileType.media),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Photos or videos'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pick(FileType.custom, extensions: ['cook']),
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('Recipe files (.cook)'),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _saveLink, child: const Text('Save')),
          ),
        ],
      ),
    );
  }
}
