import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';

import 'app.dart';
import 'core/background/status_check_in.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    // Registers the entry point only; nothing runs in the background until the child turns it on.
    await Workmanager().initialize(backgroundDispatcher);
  }
  runApp(const ProviderScope(child: ChildApp()));
}
