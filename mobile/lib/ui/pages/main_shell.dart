import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'device_page.dart';
import 'home_page.dart';
import 'wifi_config_page.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  void _navigateTo(int index) => setState(() => _currentIndex = index);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomePage(onNavigate: _navigateTo),
          const DevicePage(),
          const WifiConfigPage(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x140F172A),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: NavigationBar(
              height: 68,
              elevation: 0,
              backgroundColor: Colors.transparent,
              indicatorColor: AppColors.primarySoft,
              selectedIndex: _currentIndex,
              onDestinationSelected: _navigateTo,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_rounded),
                  selectedIcon: Icon(Icons.home_rounded, color: AppColors.primary),
                  label: 'Trang chủ',
                ),
                NavigationDestination(
                  icon: Icon(Icons.bluetooth_rounded),
                  selectedIcon: Icon(
                    Icons.bluetooth_rounded,
                    color: AppColors.primary,
                  ),
                  label: 'Thiết bị',
                ),
                NavigationDestination(
                  icon: Icon(Icons.wifi_rounded),
                  selectedIcon: Icon(Icons.wifi_rounded, color: AppColors.primary),
                  label: 'Cấu hình',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
