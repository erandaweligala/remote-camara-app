import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../account/account_tab.dart';
import '../auth/auth_controller.dart';
import '../devices/devices_tab.dart';
import '../family/create_family_view.dart';
import '../family/family_tab.dart';
import '../location/location_tab.dart';
import 'live_updates.dart';

/// Main screen with bottom navigation: Device, Location, Family, My Account (spec §9.4).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authControllerProvider).value;
    final family = ref.watch(currentFamilyProvider);
    if (me == null) return const Scaffold(body: FsLoadingView());

    return family.when(
      loading: () => const Scaffold(body: FsLoadingView()),
      error: (e, _) => Scaffold(
        body: FsErrorView(
          message: e is ApiException ? e.message : 'Something went wrong',
          onRetry: () => ref.invalidate(currentFamilyProvider),
        ),
      ),
      data: (f) {
        if (f == null) return const CreateFamilyView();
        final tabs = [DevicesTab(family: f), const LocationTab(), FamilyTab(family: f), AccountTab(me: me)];
        return LiveUpdates(
          familyId: f.id,
          child: Scaffold(
            body: IndexedStack(index: _index, children: tabs),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.phone_android_outlined),
                  selectedIcon: Icon(Icons.phone_android),
                  label: 'Device',
                ),
                NavigationDestination(
                  icon: Icon(Icons.location_on_outlined),
                  selectedIcon: Icon(Icons.location_on),
                  label: 'Location',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'Family',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'My Account',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
