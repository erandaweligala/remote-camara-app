import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';

/// Asks for a child's name, creates the child profile and returns it (or null if cancelled).
Future<FamilyMember?> showAddChildDialog(BuildContext context, WidgetRef ref, String familyId) {
  return showDialog<FamilyMember>(
    context: context,
    builder: (_) => _AddChildDialog(familyId: familyId),
  );
}

class _AddChildDialog extends ConsumerStatefulWidget {
  const _AddChildDialog({required this.familyId});

  final String familyId;

  @override
  ConsumerState<_AddChildDialog> createState() => _AddChildDialogState();
}

class _AddChildDialogState extends ConsumerState<_AddChildDialog> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a name');
      return;
    }
    setState(() => _busy = true);
    try {
      final child = await ref.read(parentApiProvider).createChild(widget.familyId, _name.text.trim());
      ref.invalidate(currentFamilyProvider);
      if (mounted) Navigator.of(context).pop(child);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a child'),
      content: TextField(
        key: const Key('child.name'),
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: "Child's name", errorText: _error),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(key: const Key('child.save'), onPressed: _busy ? null : _save, child: const Text('Add')),
      ],
    );
  }
}
