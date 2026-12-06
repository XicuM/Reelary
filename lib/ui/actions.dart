import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/item.dart';
import '../providers/library_provider.dart';
import '../services/ingest.dart';

/// A short message at the bottom of the screen; [error] colours it as a failure.
void notify(BuildContext context, String message, {bool error = false}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? colors.errorContainer : null,
      content: Text(message, style: error ? TextStyle(color: colors.onErrorContainer) : null),
    ));
}

/// Says [message] with an Undo button. [onExpire] runs when the message goes
/// without Undo, to finish what could not be undone until then.
void showUndo(ScaffoldMessengerState messenger, String message,
    {required VoidCallback onUndo, VoidCallback? onExpire}) {
  messenger.clearSnackBars();
  messenger
      .showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(message),
        action: SnackBarAction(label: 'Undo', onPressed: onUndo),
      ))
      .closed
      .then((reason) {
    if (reason != SnackBarClosedReason.action) onExpire?.call();
  });
}

/// Deletes [item], keeping its files until the Undo message goes away.
Future<void> deleteWithUndo(ScaffoldMessengerState messenger, Item item) async {
  await deleteItem(item);
  showUndo(messenger, 'Deleted "${item.title}"', onUndo: () => saveEdit(item), onExpire: () => deleteFiles(item));
}

/// Deletes [c]; the items in it stay in the library.
Future<void> deleteCollectionWithUndo(BuildContext context, Collection c) async {
  final library = context.read<LibraryProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final members = {for (final i in library.items) if (i.collectionIds.contains(c.id)) i.id!};
  await library.deleteCollection(c.id!);
  showUndo(messenger, 'Deleted "${c.name}"', onUndo: () => library.restoreCollection(c, members));
}

/// Asks which collections [item] belongs to.
Future<void> editItemCollections(BuildContext context, Item item) async {
  final all = context.read<LibraryProvider>().collections;
  final selected = {...item.collectionIds};
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Collections'),
        content: all.isEmpty
            ? const Text('Create a collection first, with the + on the Collections tab.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final c in all)
                    CheckboxListTile(
                      value: selected.contains(c.id),
                      title: Text('${c.emoji} ${c.name}'),
                      onChanged: (v) => setDialogState(() => v! ? selected.add(c.id!) : selected.remove(c.id)),
                    ),
                ],
              ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          if (all.isNotEmpty) FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok == true) await saveEdit(item.copyWith(collectionIds: selected));
}
