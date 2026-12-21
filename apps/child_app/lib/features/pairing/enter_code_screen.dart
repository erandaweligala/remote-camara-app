import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fs_core/fs_core.dart';

class EnterCodeScreen extends StatefulWidget {
  const EnterCodeScreen({super.key});

  @override
  State<EnterCodeScreen> createState() => _EnterCodeScreenState();
}

class _EnterCodeScreenState extends State<EnterCodeScreen> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _continue() {
    final cleaned = _code.text.replaceAll(RegExp(r'[\s-]'), '');
    if (cleaned.length != 12) {
      setState(() => _error = 'The code has 12 letters and numbers');
      return;
    }
    context.pushReplacement('/consent', extra: _code.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter pairing code')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Type the code shown in your parent\'s app.'),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('code.input'),
                  controller: _code,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: 'Code', hintText: 'XXXX-XXXX-XXXX', errorText: _error),
                  onSubmitted: (_) => _continue(),
                ),
                const SizedBox(height: 16),
                FilledButton(key: const Key('code.continue'), onPressed: _continue, child: const Text('Continue')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
