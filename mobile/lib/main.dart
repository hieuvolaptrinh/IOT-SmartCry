  import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_dependencies.dart';
import 'config/app_config.dart';
import 'theme/app_theme.dart';
import 'ui/pages/main_shell.dart';
import 'viewmodels/children_viewmodel.dart';
import 'viewmodels/configuration_viewmodel.dart';
import 'viewmodels/home_viewmodel.dart';
import 'viewmodels/monitoring_viewmodel.dart';
import 'viewmodels/navigation_viewmodel.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await AppDependencies.create();
  runApp(BabyCryBootstrap(dependencies: dependencies));
}

class BabyCryBootstrap extends StatelessWidget {
  const BabyCryBootstrap({required this.dependencies, super.key});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<NavigationViewModel>.value(
          value: dependencies.navigation,
        ),
        ChangeNotifierProvider(
          create: (_) => HomeViewModel(
            dependencies.children,
            dependencies.devices,
            dependencies.events,
            dependencies.adapter,
          ),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => MonitoringViewModel(
            dependencies.events,
            dependencies.devices,
            dependencies.settings,
            dependencies.adapter,
            dependencies.notifications,
            dependencies.children,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              ChildrenViewModel(dependencies.children, dependencies.events),
        ),
        ChangeNotifierProvider(
          create: (_) => ConfigurationViewModel(
            dependencies.devices,
            dependencies.adapter,
          ),
        ),
      ],
      child: const BabyCryApp(),
    );
  }
}

class BabyCryApp extends StatelessWidget {
  const BabyCryApp({super.key});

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
