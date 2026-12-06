import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/item.dart';
import '../services/ingest.dart';
import '../services/media_service.dart';

/// Lets the user save a link or files, choosing what to look for first.
/// [shared] holds what another app shared: a link, or file paths. The new
/// item goes into [collection] when given.
Future<void> showAddSheet(BuildContext context, {List<String> shared = const [], Collection? collection}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AddSheet(shared: shared, collection: collection),
  );
}

class _AddSheet extends StatefulWidget {
  final List<String> shared;
  final Collection? collection;
  const _AddSheet({required this.shared, this.collection});

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _link = TextEditingController();
  late final List<String> _files;
  ContentType _type = ContentType.auto;
  String? _error;

  @override
  void initState() {
    super.initState();
    final sharedLink = widget.shared.length == 1 ? MediaService.urlPattern.firstMatch(widget.shared.single)?.group(0) : null;
    _files = sharedLink == null ? widget.shared : [];
    if (sharedLink != null) _link.text = sharedLink;
  }

  /// Read only on request: reading the clipboard shows a notice on Android
  /// and a prompt on iOS.
  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    setState(() {
      _link.text = MediaService.urlPattern.firstMatch(text)?.group(0) ?? text.trim();
      _error = null;
    });
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _save(List<String> inputs) {
    Navigator.pop(context);
    ingest(inputs, type: _type, collectionIds: {if (widget.collection != null) widget.collection!.id!});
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
          Text(
            widget.collection == null ? 'Add to Reelary' : 'Add to ${widget.collection!.emoji} ${widget.collection!.name}',
            style: theme.textTheme.headlineSmall,
          ),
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
                suffixIcon: IconButton(tooltip: 'Paste', icon: const Icon(Icons.content_paste), onPressed: _paste),
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _saveLink(),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Look for', style: theme.textTheme.bodyMedium),
              MenuAnchor(
                menuChildren: [
                  for (final type in ContentType.values)
                    MenuItemButton(
                      leadingIcon: Text(type.icon),
                      trailingIcon: _type == type ? const Icon(Icons.check, size: 18) : null,
                      onPressed: () => setState(() => _type = type),
                      child: Text(type == ContentType.auto ? 'Anything' : type.label),
                    ),
                ],
                builder: (_, menu, __) => TextButton.icon(
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_drop_down),
                  label: Text('${_type.icon} ${_type == ContentType.auto ? 'Anything' : _type.label}'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (_files.isEmpty)
                MenuAnchor(
                  menuChildren: [
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.photo_library_outlined),
                      onPressed: () => _pick(FileType.media),
                      child: const Text('Photos or videos'),
                    ),
                    MenuItemButton(
                      leadingIcon: const Icon(Icons.description_outlined),
                      onPressed: () => _pick(FileType.custom, extensions: ['cook']),
                      child: const Text('Recipe files (.cook)'),
                    ),
                  ],
                  builder: (_, menu, __) => TextButton.icon(
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                    icon: const Icon(Icons.attach_file),
                    label: const Text('From device'),
                  ),
                ),
              const Spacer(),
              FilledButton(onPressed: _saveLink, child: const Text('Save')),
            ],
          ),
        ],
      ),
    );
  }
}
