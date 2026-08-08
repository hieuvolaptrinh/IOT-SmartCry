import 'package:flutter/material.dart';

import '../../core/widget/empty_state_view.dart';
import '../shared/app_background.dart';

class TaskPage extends StatelessWidget {
  const TaskPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      body: const AppBackground(
        child: SafeArea(
          top: false,
          child: EmptyStateView(
            icon: Icons.checklist_rounded,
            title: 'No focus tasks yet',
            subtitle:
                'The task vertical slice will be connected here when it is implemented.',
          ),
        ),
      ),
    );
  }
}
