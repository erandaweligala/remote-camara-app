import 'package:material_ui/material_ui.dart';
import 'package:fs_core/fs_core.dart';

/// Shared layout for login/register: blue header + white card with the form.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.child});

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          FsBlueHeader(title: title, subtitle: subtitle),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FsCard(child: child),
          ),
        ],
      ),
    );
  }
}

/// Shows an API error under a form.
class FormErrorText extends StatelessWidget {
  const FormErrorText(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(message!, style: const TextStyle(color: FsColors.danger)),
      ),
    );
  }
}
