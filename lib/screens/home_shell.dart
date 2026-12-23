import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/sticky_top_bar.dart';
import 'dictionary_screen.dart';
import 'learn_screen.dart';
import 'practice_screen.dart';
import 'profile_screen.dart';
import 'pronunciation_screen.dart';

class HomeShell extends StatefulWidget {
  final AppState appState;

  const HomeShell({super.key, required this.appState});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            StickyTopBar(
              appState: widget.appState,
              onTapGoal: () => setState(() => _tabIndex = 4),
            ),
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  LearnScreen(appState: widget.appState),
                  PracticeScreen(appState: widget.appState),
                  PronunciationScreen(appState: widget.appState),
                  DictionaryScreen(appState: widget.appState),
                  ProfileScreen(appState: widget.appState),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 1.5,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          height: 68,
          onDestinationSelected: (idx) {
            widget.appState.hapticLight();
            setState(() => _tabIndex = idx);
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: AppColors.emerald),
              label: 'Learn',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: widget.appState.dueSrsCount > 0,
                label: Text('${widget.appState.dueSrsCount}'),
                child: const Icon(Icons.fitness_center_outlined),
              ),
              selectedIcon: const Icon(
                Icons.fitness_center_rounded,
                color: AppColors.sky,
              ),
              label: 'Practice',
            ),
            const NavigationDestination(
              icon: Icon(Icons.record_voice_over_outlined),
              selectedIcon: Icon(
                Icons.record_voice_over_rounded,
                color: AppColors.teal,
              ),
              label: 'Sounds',
            ),
            const NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(
                Icons.menu_book_rounded,
                color: AppColors.purple,
              ),
              label: 'Vocab',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(
                Icons.person_rounded,
                color: AppColors.streakOrange,
              ),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
