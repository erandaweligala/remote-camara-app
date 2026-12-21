import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/providers.dart';
import 'core/push/push_messaging.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final push = await initPushMessaging();
  runApp(ProviderScope(overrides: [pushMessagingProvider.overrideWithValue(push)], child: const ParentApp()));
}
