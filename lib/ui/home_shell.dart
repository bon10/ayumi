import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/workout_session.dart';
import 'history_page.dart';
import 'home_page.dart';
import 'settings_page.dart';
import 'workout_page.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(workoutSessionProvider);
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _tab,
          children: const [HomePage(), HistoryPage(), SettingsPage()],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 記録中に別の画面へ移ったとき、記録画面へ戻る入口。
          if (session.isActive)
            Material(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: ListTile(
                leading: const Icon(Icons.directions_run),
                title: Text(session.status == SessionStatus.paused ? '一時停止中' : '記録中'),
                subtitle: Text(session.menu?.name ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(WorkoutPage.route()),
              ),
            ),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'ホーム'),
              NavigationDestination(icon: Icon(Icons.history), label: '履歴'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: '設定'),
            ],
          ),
        ],
      ),
    );
  }
}
