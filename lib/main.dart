import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_services.dart';
import 'core/config/app_config.dart';
import 'core/ui/app_theme.dart';
import 'features/library/library_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Not awaited: when the media service starts the process headless, there
  // is no activity yet to answer.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(App(services: await AppServices.create()));
}

class App extends StatelessWidget {
  const App({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (light, dark) => MaterialApp(
        title: AppConfig.appName,
        theme: AppTheme.light(light),
        darkTheme: AppTheme.dark(dark),
        home: LibraryScreen(services: services),
      ),
    );
  }
}
