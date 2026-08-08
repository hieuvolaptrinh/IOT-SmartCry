import 'package:flutter/material.dart';

import '../../core/widget/empty_state_view.dart';
import '../shared/app_background.dart';

class InsightPage extends StatelessWidget {
  const InsightPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: const AppBackground(
        child: SafeArea(
          top: false,
          child: EmptyStateView(
            icon: Icons.insights_rounded,
            title: 'Your progress will appear here',
            subtitle:
                'Complete focus sessions to unlock daily and weekly insights.',
          ),
        ),
      ),
    );
  }
}
