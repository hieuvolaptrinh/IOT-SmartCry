import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
import 'theme/app_theme.dart';
import 'viewmodels/device_viewmodel.dart';
import 'viewmodels/home_viewmodel.dart';
import 'viewmodels/wifi_config_viewmodel.dart';
import 'ui/pages/main_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Esp32SetupBootstrap());
}

class Esp32SetupBootstrap extends StatelessWidget {
  const Esp32SetupBootstrap({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => DeviceViewModel()),
        ChangeNotifierProvider(
          create: (context) =>
              WifiConfigViewModel(context.read<DeviceViewModel>()),
        ),
        ChangeNotifierProvider(
          create: (context) => HomeViewModel(
            context.read<DeviceViewModel>(),
            context.read<WifiConfigViewModel>(),
          ),
        ),
      ],
      child: const Esp32SetupApp(),
    );
  }
}

class Esp32SetupApp extends StatelessWidget {
  const Esp32SetupApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const MainShell(),
    );
  }
}
