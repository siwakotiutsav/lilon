import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_layout.dart';
import '../widgets/community_voice_banner.dart';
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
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
      borderRadius: BorderRadius.circular(size * 0.22),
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
            borderRadius: BorderRadius.circular(size * 0.22),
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

  // 2. TABLET (600–899px, including Android tablets): Compact NavigationRail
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
                      maxWidth: 880,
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

  // 3. PC-FIRST DESKTOP (>= 900px — Windows, macOS, Linux):
  // Fixed left sidebar + desktop top utility bar (breadcrumbs, quick search,
  // interactive Voice Source pill, compact stats) + crisp centered workspace.
  Widget _buildDesktopShell(
    BuildContext context,
    bool isDark,
    List<_NavItemData> items,
  ) {
    final activeLang = widget.appState.activeCourse;
    final activeLangId = widget.appState.activeLanguageId;
    final cachedCount = widget.appState.communityCatalog
        .cachedRecordingsFor(activeLangId)
        .length;
    final currentItem = items[_tabIndex.clamp(0, items.length - 1)];

    return Scaffold(
      key: const ValueKey('home_shell_desktop'),
      body: Row(
        children: [
          // Fixed Left Navigation Sidebar
          Container(
            key: const ValueKey('desktop_sidebar'),
            width: 248,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : Colors.white,
              border: Border(
                right: BorderSide(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                  width: 1.2,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPrayerFlagHairline(),
                // LILON Logo + Wordmark
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: Row(
                    children: [
                      _buildBrandLogo(size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'LILON',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                                letterSpacing: 0.7,
                              ),
                            ),
                            Text(
                              'Speak Your Roots.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Compact Active Language Pill
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                  child: Material(
                    color: isDark
                        ? AppColors.darkBg
                        : AppColors.himalayanBlueTint.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      key: const ValueKey('desktop_language_switcher'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: _openLanguageCatalog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (isDark
                                    ? AppColors.himalayanBlueLight
                                    : AppColors.himalayanBlue)
                                .withValues(alpha: 0.32),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              activeLang.isNepalLanguage ? '🇳🇵' : '🌐',
                              style: const TextStyle(fontSize: 16),
                            ),
                            const SizedBox(width: 9),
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
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    widget.appState.activeDialect.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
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
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    children: items.map((item) {
                      final selected = _tabIndex == item.index;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Material(
                          color: selected
                              ? item.selectedColor.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          child: InkWell(
                            key: item.key,
                            borderRadius: BorderRadius.circular(11),
                            hoverColor: item.selectedColor
                                .withValues(alpha: 0.08),
                            onTap: () => _selectTab(item.index),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: selected
                                      ? item.selectedColor
                                          .withValues(alpha: 0.42)
                                      : Colors.transparent,
                                  width: 1.2,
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
                                    size: 20,
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      style: TextStyle(
                                        fontWeight: selected
                                            ? FontWeight.w900
                                            : FontWeight.w700,
                                        fontSize: 13.5,
                                        color: selected
                                            ? item.selectedColor
                                            : null,
                                      ),
                                    ),
                                  ),
                                  if (item.badgeCount > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.nepalCrimsonSoft,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '${item.badgeCount}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 10.5,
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

                // Voice Packs & Updates Shortcut Card + Subtle Version Footer
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                  child: Material(
                    color: AppColors.prayerTeal.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      key: const ValueKey('desktop_voice_updates_badge'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: _openVoiceUpdatesDialog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.prayerTeal.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.prayerTeal,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.graphic_eq_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Voice Packs',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    cachedCount > 0
                                        ? '$cachedCount clips offline'
                                        : (widget.appState.autoCheckVoicesDaily
                                            ? 'Daily sync ON'
                                            : 'Update voices'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: AppColors.prayerTeal,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Text(
                    'LILON Desktop v4.5.1 • Offline-First',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 10.5,
                          color: (isDark
                                  ? AppColors.darkSubtext
                                  : AppColors.lightSubtext)
                              .withValues(alpha: 0.78),
                        ),
                  ),
                ),
              ],
            ),
          ),

          // Main PC Workspace Area: Top Utility Bar + Centered Workspace
          Expanded(
            child: Column(
              children: [
                _buildDesktopTopUtilityBar(
                  context,
                  isDark: isDark,
                  sectionLabel: currentItem.label,
                  courseName: activeLang.name,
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

  Widget _buildDesktopTopUtilityBar(
    BuildContext context, {
    required bool isDark,
    required String sectionLabel,
    required String courseName,
  }) {
    final profile = widget.appState.profile;
    return Container(
      key: const ValueKey('desktop_top_utility_bar'),
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1.2,
          ),
        ),
      ),
      child: Row(
        children: [
          // Breadcrumb / Active Page Title
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    courseName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 5),
                  child: Icon(Icons.chevron_right_rounded, size: 15),
                ),
                Flexible(
                  child: Text(
                    sectionLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Quick Search jump button -> opens Dictionary tab
          if (_tabIndex != 3)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: OutlinedButton.icon(
                key: const ValueKey('desktop_quick_search_btn'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _selectTab(3),
                icon: const Icon(Icons.search_rounded, size: 15),
                label: const Text(
                  'Search',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),

          // Interactive Voice Source Pill (switches between Best Human / Contributor / TTS)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              key: const ValueKey('desktop_voice_source_pill'),
              visualDensity: VisualDensity.compact,
              avatar: const Icon(
                Icons.record_voice_over_rounded,
                size: 15,
                color: AppColors.prayerTeal,
              ),
              label: Text(
                widget.appState.activeVoiceSourcePillLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: () =>
                  showQuickVoiceSwitcherSheet(context, widget.appState),
            ),
          ),

          // Compact Streak / XP / Daily Goal indicators
          _DesktopStatChip(
            icon: Icons.local_fire_department_rounded,
            color: profile.currentStreak > 0
                ? AppColors.streakOrange
                : AppColors.lightSubtext,
            label: '${profile.currentStreak}d',
          ),
          const SizedBox(width: 6),
          _DesktopStatChip(
            icon: Icons.bolt_rounded,
            color: AppColors.gold,
            label: '${profile.totalXp} XP',
          ),
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _selectTab(4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.emerald.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${widget.appState.todayXp}/${profile.dailyGoalXp}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                  color: AppColors.emeraldDark,
                ),
              ),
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

class _DesktopStatChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _DesktopStatChip({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
          ),
        ],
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
