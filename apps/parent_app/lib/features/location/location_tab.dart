import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

/// Location sharing arrives in a later milestone; this tab says so instead of showing fake data.
class LocationTab extends StatelessWidget {
  const LocationTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.zero,
      children: const [
        FsBlueHeader(title: 'Location'),
        Padding(
          padding: EdgeInsets.all(16),
          child: FsCard(
            child: FsEmptyView(
              icon: Icons.location_off_outlined,
              title: 'Location sharing is not available yet',
              message:
                  'When it is, your child will choose to share their location and can turn it off at '
                  'any time. You will always see how old the location is.',
            ),
          ),
        ),
      ],
    );
  }
}
