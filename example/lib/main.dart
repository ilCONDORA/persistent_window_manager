import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:persistent_window_manager/persistent_window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // HydratedBloc.storage must be initialized before the package is used.
  HydratedBloc.storage = await HydratedStorage.build(
    storageDirectory: kIsWeb
        ? HydratedStorageDirectory.web
        : HydratedStorageDirectory(
            switch (defaultTargetPlatform) {
              .windows || .linux => '${Directory.current.path}/DEBUG_STORAGE',
              .macOS => (await getApplicationSupportDirectory()).path,
              _ => (await getTemporaryDirectory()).path,
            },
          ),
  );

  initializePersistentWindowManager(minimumSize: const Size(700, 600), enableWindowStateLogging: true);
  runApp(const _ExampleApp());
}

class const _ExampleApp() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // The web must be excluded first, because there Platform throws an error.
    final bool isDesktop = !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

    return MaterialApp(
      title: 'Persistent Window Manager — Example',
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.indigo)),
      home: Scaffold(
        appBar: AppBar(title: const Text('Persistent Window Manager')),
        body: Center(
          child: Column(
            mainAxisAlignment: .center,
            children: [
              const Icon(Icons.window, size: 64),
              const SizedBox(height: 24),
              Text(
                isDesktop
                    ? 'Resize or move this window, then close and reopen the app.\n'
                          'The window will reopen exactly where you left it.'
                    : 'This platform does not support persistent window management.\n'
                          'But it will still function normally, because the initialization does nothing on this platform.',
                textAlign: .center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
