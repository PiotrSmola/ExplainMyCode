import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/progress/ui/progress_tab.dart';
import '../features/projects/ui/projects_screen.dart';
import '../features/study/application/providers.dart';
import '../features/study/ui/study_tab.dart';
import '../l10n/strings.dart';

final homeTabProvider = StateProvider<int>((ref) => 0);

/// Main navigation: projects, study and progress.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final index = ref.watch(homeTabProvider);
    final active = ref.watch(activeSessionProvider).value;
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: [
          for (final (i, tab) in const [
            ProjectsScreen(),
            StudyTab(),
            ProgressTab(),
          ].indexed)
            // Hidden tabs do not animate.
            TickerMode(enabled: i == index, child: tab),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) =>
            ref.read(homeTabProvider.notifier).state = i,
        destinations: [
          NavigationDestination(
            key: const ValueKey('tab-projects'),
            icon: const Icon(Icons.folder_outlined),
            selectedIcon: const Icon(Icons.folder),
            label: t.tabProjects,
          ),
          NavigationDestination(
            key: const ValueKey('tab-study'),
            icon: Badge(
              isLabelVisible: active != null && !active.finished,
              child: const Icon(Icons.school_outlined),
            ),
            selectedIcon: const Icon(Icons.school),
            label: t.tabStudy,
          ),
          NavigationDestination(
            key: const ValueKey('tab-progress'),
            icon: const Icon(Icons.insights_outlined),
            selectedIcon: const Icon(Icons.insights),
            label: t.tabProgress,
          ),
        ],
      ),
    );
  }
}
