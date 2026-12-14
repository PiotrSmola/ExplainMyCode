import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/layout/window_class.dart';
import '../features/progress/ui/progress_tab.dart';
import '../features/projects/ui/projects_screen.dart';
import '../features/study/application/providers.dart';
import '../features/study/ui/study_tab.dart';
import '../l10n/strings.dart';

final homeTabProvider = StateProvider<int>((ref) => 0);

/// Main navigation: projects, study and progress. Compact windows use a
/// bottom navigation bar; wider ones a navigation rail with labels, which
/// scrolls when the window is too short for it.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  /// Keeps the tabs and their state when the navigation changes sides.
  final _tabsKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final index = ref.watch(homeTabProvider);
    final active = ref.watch(activeSessionProvider).value;
    final unfinished = active != null && !active.finished;
    void select(int i) => ref.read(homeTabProvider.notifier).state = i;

    final tabs = IndexedStack(
      key: _tabsKey,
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
    );
    final destinations = [
      (
        key: const ValueKey('tab-projects'),
        icon: const Icon(Icons.folder_outlined),
        selectedIcon: const Icon(Icons.folder),
        label: t.tabProjects,
      ),
      (
        key: const ValueKey('tab-study'),
        icon: Badge(
          isLabelVisible: unfinished,
          child: const Icon(Icons.school_outlined),
        ),
        selectedIcon: const Icon(Icons.school),
        label: t.tabStudy,
      ),
      (
        key: const ValueKey('tab-progress'),
        icon: const Icon(Icons.insights_outlined),
        selectedIcon: const Icon(Icons.insights),
        label: t.tabProgress,
      ),
    ];

    if (WindowClass.of(context) == WindowClass.compact) {
      return Scaffold(
        body: tabs,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: select,
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                key: d.key,
                icon: d.icon,
                selectedIcon: d.selectedIcon,
                label: d.label,
              ),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: index,
            onDestinationSelected: select,
            labelType: NavigationRailLabelType.all,
            scrollable: true,
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                  icon: d.icon,
                  selectedIcon: d.selectedIcon,
                  // Destinations of a rail are not widgets; the label
                  // carries the key and taps on it select the destination.
                  label: Text(d.label, key: d.key),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            // The rail already keeps clear of a cutout on the left.
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: true,
              child: tabs,
            ),
          ),
        ],
      ),
    );
  }
}
