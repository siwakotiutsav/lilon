import 'package:material_ui/material_ui.dart';

import '../screens/language_catalog_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Sticky top header displaying Streak Flame, Total XP, Daily Goal ring,
/// and the "Unlimited" indicator (zero hearts/lives restrictions!).
class StickyTopBar extends StatelessWidget {
  final AppState appState;
  final VoidCallback? onTapGoal;

  const StickyTopBar({
    super.key,
    required this.appState,
    this.onTapGoal,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profile = appState.profile;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1.5,
          ),
        ),
      ),
      child: Row(
        children: [
          // Interactive LILON Active Language Switcher Pill
          GestureDetector(
            key: const ValueKey('top_bar_language_switcher'),
            onTap: () {
              appState.hapticLight();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => LanguageCatalogScreen(appState: appState),
                ),
              );
            },
            child: Tooltip(
              message:
                  'Switch learning language (${appState.activeCourse.name} • ${appState.activeDialect.name})',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurface
                      : AppColors.himalayanBlueTint.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: (isDark
                            ? AppColors.himalayanBlueLight
                            : AppColors.himalayanBlue)
                        .withValues(alpha: 0.55),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      appState.activeCourse.isNepalLanguage ? '🇳🇵' : '🌐',
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      appState.activeCourse.isoCode.split('/').first.toUpperCase(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          // Streak Flame Counter + Streak Freeze shield
          _StatPill(
            icon: Icons.local_fire_department_rounded,
            color: profile.currentStreak > 0
                ? AppColors.streakOrange
                : AppColors.lightSubtext,
            label: '${profile.currentStreak}',
            tooltip:
                'Day streak (${profile.streakFreezes} Streak Freeze${profile.streakFreezes == 1 ? '' : 's'} ready)',
          ),
          if (profile.streakFreezes > 0) ...[
            const SizedBox(width: 4),
            Tooltip(
              message:
                  '${profile.streakFreezes} Streak Freeze${profile.streakFreezes == 1 ? '' : 's'} active',
              child: const Icon(
                Icons.ac_unit_rounded,
                color: AppColors.sky,
                size: 16,
              ),
            ),
          ],
          const SizedBox(width: 12),
          // Total XP Counter
          _StatPill(
            icon: Icons.bolt_rounded,
            color: AppColors.gold,
            label: '${profile.totalXp} XP',
            tooltip: 'Total XP',
          ),
          const SizedBox(width: 12),
          // Daily Goal Ring Pill
          GestureDetector(
            onTap: onTapGoal,
            child: Tooltip(
              message: 'Daily goal: ${appState.todayXp}/${profile.dailyGoalXp} XP',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: appState.dailyGoalProgress >= 1.0
                      ? AppColors.emerald.withValues(alpha: 0.16)
                      : AppColors.sky.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        value: appState.dailyGoalProgress,
                        strokeWidth: 3,
                        backgroundColor: Colors.grey.withValues(alpha: 0.25),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          appState.dailyGoalProgress >= 1.0
                              ? AppColors.emerald
                              : AppColors.sky,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${appState.todayXp}/${profile.dailyGoalXp}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: appState.dailyGoalProgress >= 1.0
                            ? AppColors.emerald
                            : AppColors.sky,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Unlimited badge (zero hearts/lives!)
          Tooltip(
            message: 'Unlimited practice — no hearts or lives!',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.emerald.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.all_inclusive_rounded,
                color: AppColors.emerald,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String tooltip;

  const _StatPill({
    required this.icon,
    required this.color,
    required this.label,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
