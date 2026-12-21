import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import 'add_child_dialog.dart';

class FamilyTab extends ConsumerWidget {
  const FamilyTab({super.key, required this.family});

  final Family family;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () => ref.refresh(currentFamilyProvider.future),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          FsBlueHeader(title: family.name, subtitle: '${family.members.length} members'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                FsCard(
                  title: 'Parents',
                  child: Column(
                    children: [
                      for (final m in family.guardians)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(m.displayName),
                          subtitle: Text(m.role.label),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FsCard(
                  title: 'Children',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (family.children.isEmpty)
                        const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('No children added yet.')),
                      for (final c in family.children)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(child: Icon(Icons.child_care)),
                          title: Text(c.displayName),
                        ),
                      OutlinedButton.icon(
                        key: const Key('family.addChild'),
                        onPressed: () => showAddChildDialog(context, ref, family.id),
                        icon: const Icon(Icons.add),
                        label: const Text('Add a child'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
