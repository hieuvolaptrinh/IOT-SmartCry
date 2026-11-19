import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../theme/app_theme.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/navigation_viewmodel.dart';
import 'children_page.dart';
import 'configuration_page.dart';
import 'home_page.dart';
import 'monitoring_page.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context) {
    final navigation = context.watch<NavigationViewModel>();
    final unread = context.select<HomeViewModel, int>((vm) => vm.unreadCount);
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: navigation.index,
        children: const [
          HomePage(),
          MonitoringPage(),
          ChildrenPage(),
          ConfigurationPage(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.97),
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
                  selectedIndex: navigation.index,
                  onDestinationSelected: navigation.goTo,
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(
                        Icons.home_rounded,
                        color: AppColors.primary,
                      ),
                      label: 'Trang chủ',
                    ),
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: unread > 0,
                        backgroundColor: AppColors.accent,
                        textColor: Colors.white,
                        label: Text(unread > 99 ? '99+' : '$unread'),
                        child: const Icon(Icons.graphic_eq_rounded),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: unread > 0,
                        backgroundColor: AppColors.accent,
                        textColor: Colors.white,
                        label: Text(unread > 99 ? '99+' : '$unread'),
                        child: const Icon(
                          Icons.graphic_eq_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      label: 'Theo dõi',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.child_care_outlined),
                      selectedIcon: Icon(
                        Icons.child_care_rounded,
                        color: AppColors.primary,
                      ),
                      label: 'Trẻ',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(
                        Icons.settings_rounded,
                        color: AppColors.primary,
                      ),
                      label: 'Cấu hình',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
