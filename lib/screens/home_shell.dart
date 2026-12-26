import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_layout.dart';
import '../widgets/sticky_top_bar.dart';
import '../widgets/voice_updates_panel.dart';
import 'dictionary_screen.dart';
import 'language_catalog_screen.dart';
import 'learn_screen.dart';
import 'practice_screen.dart';
import 'profile_screen.dart';
import 'train_voice_screen.dart';

class HomeShell extends StatefulWidget {
  final AppState appState;

  const HomeShell({super.key, required this.appState});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  void _selectTab(int idx) {
    widget.appState.hapticLight();
    setState(() => _tabIndex = idx);
  }

  void _openLanguageCatalog() {
    widget.appState.hapticLight();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LanguageCatalogScreen(appState: widget.appState),
      ),
    );
  }

  void _openVoiceUpdatesDialog() {
    widget.appState.hapticLight();
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Voice Packs & Updates',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                VoiceUpdatesPanel(appState: widget.appState),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody() {
    return IndexedStack(
      index: _tabIndex,
      children: [
        LearnScreen(appState: widget.appState),
        PracticeScreen(appState: widget.appState),
        TrainVoiceScreen(appState: widget.appState),
        DictionaryScreen(appState: widget.appState),
        ProfileScreen(appState: widget.appState),
      ],
    );
  }

  List<_NavItemData> _navItems(bool isDark) {
    return [
      _NavItemData(
        index: 0,
        label: widget.appState.strings.t('tab_learn'),
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        selectedColor: AppColors.nepalCrimsonSoft,
      ),
      _NavItemData(
        index: 1,
        label: widget.appState.strings.t('tab_practice'),
        icon: Icons.fitness_center_outlined,
        selectedIcon: Icons.fitness_center_rounded,
        selectedColor: isDark
            ? AppColors.himalayanBlueLight
            : AppColors.himalayanBlue,
        badgeCount: widget.appState.dueSrsCount,
      ),
      const _NavItemData(
        index: 2,
        key: ValueKey('nav_tab_train_voice'),
        label: 'Train Voice',
        icon: Icons.mic_none_rounded,
        selectedIcon: Icons.mic_rounded,
        selectedColor: AppColors.prayerTeal,
      ),
      _NavItemData(
        index: 3,
        label: widget.appState.strings.t('tab_vocab'),
        icon: Icons.menu_book_outlined,
        selectedIcon: Icons.menu_book_rounded,
        selectedColor: AppColors.rhododendron,
      ),
      _NavItemData(
        index: 4,
        label: widget.appState.strings.t('tab_profile'),
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        selectedColor: AppColors.marigold,
      ),
    ];
  }

  Widget _buildBrandLogo({double size = 36}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/branding/lilon_icon_192.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.nepalCrimsonSoft,
            borderRadius: BorderRadius.circular(size * 0.24),
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.menu_book_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = _navItems(isDark);

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenSize = ResponsiveLayout.ofWidth(constraints.maxWidth);

        if (screenSize == LilonScreenSize.desktop) {
          return _buildDesktopShell(context, isDark, items);
        }
        if (screenSize == LilonScreenSize.tablet) {
          return _buildTabletShell(context, isDark, items);
        }
        return _buildMobileShell(context, isDark, items);
      },
    );
  }

  // 1. MOBILE (< 600px): Clean bottom NavigationBar
  Widget _buildMobileShell(
    BuildContext context,
    bool isDark,
    List<_NavItemData> items,
  ) {
    return Scaffold(
      key: const ValueKey('home_shell_mobile'),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            StickyTopBar(
              appState: widget.appState,
              onTapGoal: () => _selectTab(4),
            ),
            Expanded(child: _buildTabBody()),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPrayerFlagHairline(),
          NavigationBar(
            selectedIndex: _tabIndex,
            height: 68,
            onDestinationSelected: _selectTab,
            destinations: items.map((item) {
              Widget iconWidget = Icon(item.icon);
              if (item.badgeCount > 0) {
                iconWidget = Badge(
                  isLabelVisible: true,
                  label: Text('${item.badgeCount}'),
                  child: iconWidget,
                );
              }
              return NavigationDestination(
                key: item.key,
                icon: iconWidget,
                selectedIcon: Icon(
                  item.selectedIcon,
                  color: item.selectedColor,
                ),
                label: item.label,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // 2. TABLET (600–1024px, including Android tablets): Compact NavigationRail
  Widget _buildTabletShell(
    BuildContext context,
    bool isDark,
    List<_NavItemData> items,
  ) {
    return Scaffold(
      key: const ValueKey('home_shell_tablet'),
      body: SafeArea(
        child: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : Colors.white,
                border: Border(
                  right: BorderSide(
                    color:
                        isDark ? AppColors.darkBorder : AppColors.lightBorder,
                    width: 1.5,
                  ),
                ),
              ),
              child: NavigationRail(
                selectedIndex: _tabIndex,
                onDestinationSelected: _selectTab,
                labelType: NavigationRailLabelType.all,
                backgroundColor: Colors.transparent,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 14),
                  child: Column(
                    children: [
                      _buildBrandLogo(size: 38),
                      const SizedBox(height: 6),
                      const Text(
                        'LILON',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: IconButton(
                        key: const ValueKey('rail_voice_updates_btn'),
                        tooltip: 'Voice Packs & Updates',
                        onPressed: _openVoiceUpdatesDialog,
                        icon: const Icon(
                          Icons.graphic_eq_rounded,
                          color: AppColors.prayerTeal,
                        ),
                      ),
                    ),
                  ),
                ),
                destinations: items.map((item) {
                  Widget iconWidget = Icon(item.icon);
                  if (item.badgeCount > 0) {
                    iconWidget = Badge(
                      isLabelVisible: true,
                      label: Text('${item.badgeCount}'),
                      child: iconWidget,
                    );
                  }
                  if (item.key != null) {
                    iconWidget = KeyedSubtree(
                      key: item.key,
                      child: iconWidget,
                    );
                  }
                  return NavigationRailDestination(
                    icon: iconWidget,
                    selectedIcon: KeyedSubtree(
                      key: item.key,
                      child: Icon(
                        item.selectedIcon,
                        color: item.selectedColor,
                      ),
                    ),
                    label: Text(
                      item.label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  StickyTopBar(
                    appState: widget.appState,
                    onTapGoal: () => _selectTab(4),
                  ),
                  Expanded(
                    child: ResponsiveCenterContainer(
                      maxWidth: 980,
                      child: _buildTabBody(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 3. DESKTOP (> 1024px — Windows, macOS, Linux): Persistent left sidebar +
  // constrained centered workspace (maxWidth: 1180)
  Widget _buildDesktopShell(
    BuildContext context,
    bool isDark,
    List<_NavItemData> items,
  ) {
    final activeLang = widget.appState.activeCourse;
    final activeLangId = widget.appState.activeLanguageId;
    final cachedCount =
        widget.appState.communityCatalog.cachedRecordingsFor(activeLangId).length;

    return Scaffold(
      key: const ValueKey('home_shell_desktop'),
      body: Row(
        children: [
          // Persistent Left Sidebar
          Container(
            key: const ValueKey('desktop_sidebar'),
            width: 262,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              border: Border(
                right: BorderSide(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  width: 1.5,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPrayerFlagHairline(),
                // LILON Brand Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                  child: Row(
                    children: [
                      _buildBrandLogo(size: 42),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'LILON',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 19,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              'Speak Your Roots.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Active Language Switcher Card
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                  child: Material(
                    color: isDark
                        ? AppColors.darkBg
                        : AppColors.himalayanBlueTint.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      key: const ValueKey('desktop_language_switcher'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: _openLanguageCatalog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (isDark
                                    ? AppColors.himalayanBlueLight
                                    : AppColors.himalayanBlue)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              activeLang.isNepalLanguage ? '🇳🇵' : '🌐',
                              style: const TextStyle(fontSize: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activeLang.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    widget.appState.activeDialect.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.swap_horiz_rounded,
                              size: 18,
                              color: AppColors.himalayanBlue,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Sidebar Navigation Items
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: items.map((item) {
                      final selected = _tabIndex == item.index;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Material(
                          color: selected
                              ? item.selectedColor.withValues(alpha: 0.13)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            key: item.key,
                            borderRadius: BorderRadius.circular(14),
                            hoverColor: item.selectedColor
                                .withValues(alpha: 0.08),
                            onTap: () => _selectTab(item.index),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selected
                                      ? item.selectedColor
                                          .withValues(alpha: 0.45)
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    selected ? item.selectedIcon : item.icon,
                                    color: selected
                                        ? item.selectedColor
                                        : (isDark
                                            ? AppColors.darkSubtext
                                            : AppColors.lightSubtext),
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      style: TextStyle(
                                        fontWeight: selected
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        fontSize: 14,
                                        color: selected
                                            ? item.selectedColor
                                            : null,
                                      ),
                                    ),
                                  ),
                                  if (item.badgeCount > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.nepalCrimsonSoft,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${item.badgeCount}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // Voice Updates Status Badge in Sidebar Footer
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  child: Material(
                    color: AppColors.prayerTeal.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      key: const ValueKey('desktop_voice_updates_badge'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: _openVoiceUpdatesDialog,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.prayerTeal.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.prayerTeal,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.graphic_eq_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Voice Updates',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  Text(
                                    cachedCount > 0
                                        ? '$cachedCount clips ready'
                                        : (widget.appState.autoCheckVoicesDaily
                                            ? 'Daily check ON'
                                            : 'Check for voices'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.prayerTeal,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main Constrained Centered Workspace
          Expanded(
            child: Column(
              children: [
                StickyTopBar(
                  appState: widget.appState,
                  onTapGoal: () => _selectTab(4),
                ),
                Expanded(
                  child: ResponsiveCenterContainer(
                    maxWidth: ResponsiveLayout.maxWorkspaceWidth,
                    child: _buildTabBody(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerFlagHairline() {
    return Container(
      height: 2,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.himalayanBlue,
            AppColors.nepalCrimsonSoft,
            AppColors.marigold,
            AppColors.prayerTeal,
          ],
        ),
      ),
    );
  }
}

class _NavItemData {
  final int index;
  final Key? key;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Color selectedColor;
  final int badgeCount;

  const _NavItemData({
    required this.index,
    this.key,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selectedColor,
    this.badgeCount = 0,
  });
}
