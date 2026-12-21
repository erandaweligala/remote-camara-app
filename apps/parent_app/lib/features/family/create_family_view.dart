import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../auth/auth_form.dart';

/// Shown after sign-up until the parent has created a family.
class CreateFamilyView extends ConsumerStatefulWidget {
  const CreateFamilyView({super.key});

  @override
  ConsumerState<CreateFamilyView> createState() => _CreateFamilyViewState();
}

class _CreateFamilyViewState extends ConsumerState<CreateFamilyView> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a family name');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(parentApiProvider).createFamily(_name.text.trim());
      ref.invalidate(currentFamilyProvider);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Create your family',
      subtitle: 'You can add children and pair their devices next',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('family.name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Family name', hintText: 'e.g. The Perera family'),
            onSubmitted: (_) => _create(),
          ),
          const SizedBox(height: 16),
          FormErrorText(_error),
          FilledButton(
            key: const Key('family.create'),
            onPressed: _busy ? null : _create,
            child: const Text('Create family'),
          ),
        ],
      ),
    );
  }
}
