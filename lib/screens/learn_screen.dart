import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';
import 'guidebook_screen.dart';
import 'lesson_screen.dart';

class LearnScreen extends StatelessWidget {
  final AppState appState;

  const LearnScreen({super.key, required this.appState});

  static IconData unitIcon(String name) {
    switch (name) {
      case 'waving_hand':
        return Icons.waving_hand_rounded;
      case 'badge':
        return Icons.badge_rounded;
      case 'schedule':
        return Icons.schedule_rounded;
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'family_restroom':
        return Icons.family_restroom_rounded;
      case 'wb_sunny':
        return Icons.wb_sunny_rounded;
      case 'shopping_bag':
        return Icons.shopping_bag_rounded;
      case 'explore':
        return Icons.explore_rounded;
      case 'cloud':
        return Icons.cloud_rounded;
      case 'medical_services':
        return Icons.medical_services_rounded;
      case 'home':
        return Icons.home_rounded;
      case 'sports_soccer':
        return Icons.sports_soccer_rounded;
      case 'auto_stories':
        return Icons.auto_stories_rounded;
      case 'rocket_launch':
        return Icons.rocket_launch_rounded;
      case 'swap_horiz':
        return Icons.swap_horiz_rounded;
      case 'laptop_mac':
        return Icons.laptop_mac_rounded;
      case 'luggage':
        return Icons.luggage_rounded;
      case 'forum':
        return Icons.forum_rounded;
      case 'psychology':
        return Icons.psychology_rounded;
      case 'alt_route':
        return Icons.alt_route_rounded;
      case 'celebration':
        return Icons.celebration_rounded;
      case 'newspaper':
        return Icons.newspaper_rounded;
      case 'edit_note':
        return Icons.edit_note_rounded;
      case 'psychology_alt':
        return Icons.psychology_alt_rounded;
      case 'menu_book':
        return Icons.menu_book_rounded;
      case 'account_tree':
        return Icons.account_tree_rounded;
      case 'record_voice_over':
        return Icons.record_voice_over_rounded;
      default:
        return Icons.star_rounded;
    }
  }

  void _openSectionPicker(BuildContext context) {
    appState.hapticLight();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose CEFR Section',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'All 5 sections (A1–C1) are 100% unlocked — jump anywhere anytime!',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: appState.curriculum.sections.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final sec = appState.curriculum.sections[idx];
                      final color = AppColors.fromHex(sec.colorHex);
                      final selected = idx == appState.selectedSectionIndex;
                      final totalLessons = sec.units
                          .fold<int>(0, (sum, u) => sum + u.lessons.length);
                      final doneLessons = sec.units.fold<int>(
                        0,
                        (sum, u) =>
                            sum +
                            u.lessons
                                .where((l) => appState.isLessonCompleted(l.id))
                                .length,
                      );

                      return InkWell(
                        onTap: () {
                          appState.selectSection(idx);
                          Navigator.pop(ctx);
                        },
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: selected
                                ? color.withValues(alpha: 0.14)
                                : Theme.of(ctx).cardTheme.color,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected
                                  ? color
                                  : Theme.of(ctx).colorScheme.outline,
                              width: selected ? 2.5 : 1.5,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: color,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  sec.code,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      sec.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${sec.units.length} units • $doneLessons/$totalLessons lessons done',
                                      style: Theme.of(ctx).textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              if (selected)
                                Icon(Icons.check_circle_rounded, color: color),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openLessonSheet(
    BuildContext context,
    CurriculumUnit unit,
    Lesson lesson,
  ) {
    final color = AppColors.fromHex(unit.colorHex);
    final progress = appState.lessonProgress[lesson.id];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'UNIT ${unit.order} • LESSON ${lesson.order}',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (progress != null && progress.isCompleted)
                      Row(
                        children: [
                          const Icon(
                            Icons.workspace_premium,
                            color: AppColors.gold,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Best ${progress.bestAccuracy.round()}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.goldDark,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  lesson.title,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Learn new words → ${lesson.exercises.length} quiz exercises • +${lesson.xpReward} XP',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                TactileButton(
                  color: color,
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => LessonScreen(
                          appState: appState,
                          unit: unit,
                          lesson: lesson,
                        ),
                      ),
                    );
                  },
                  child: Text(
                    progress != null && progress.isCompleted
                        ? 'PRACTICE AGAIN (+${lesson.xpReward} XP)'
                        : 'START LESSON (+${lesson.xpReward} XP)',
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => GuidebookScreen(
                            appState: appState,
                            unit: unit,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.menu_book_rounded, size: 18),
                    label: const Text('Read Unit Guidebook'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final section = appState.currentSection;
    if (section == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final sectionColor = AppColors.fromHex(section.colorHex);

    // Find the first uncompleted lesson in this section to highlight as "Current"
    String? nextLessonId;
    for (final u in section.units) {
      for (final l in u.lessons) {
        if (!appState.isLessonCompleted(l.id)) {
          nextLessonId = l.id;
          break;
        }
      }
      if (nextLessonId != null) break;
    }

    return Column(
      children: [
        // Section Selector Header Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: InkWell(
            onTap: () => _openSectionPicker(context),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: sectionColor.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: sectionColor.withValues(alpha: 0.45),
                  width: 2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: sectionColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      section.code,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          section.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Tap to switch A1–C1 • All units freely open',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: sectionColor,
                    size: 28,
                  ),
                ],
              ),
            ),
          ),
        ),
        // Vertical Winding Skill-Tree Path
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 32),
            itemCount: section.units.length,
            itemBuilder: (context, uIdx) {
              final unit = section.units[uIdx];
              final unitColor = AppColors.fromHex(unit.colorHex);
              final ratio = appState.unitCompletionRatio(unit);

              return Column(
                children: [
                  // Vibrant Unit Header Banner with Guidebook Button
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 20),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: unitColor,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.darken(unitColor, 0.16),
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SECTION ${section.code} • UNIT ${unit.order}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                  letterSpacing: 0.7,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                unit.title,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 19,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                unit.description,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.28),
                                  valueColor: const AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Guidebook button
                        Material(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              appState.hapticLight();
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => GuidebookScreen(
                                    appState: appState,
                                    unit: unit,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  width: 1.5,
                                ),
                              ),
                              child: const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.menu_book_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'GUIDE',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Winding S-Curve Lesson Nodes
                  ...List.generate(unit.lessons.length, (lIdx) {
                    final lesson = unit.lessons[lIdx];
                    final completed = appState.isLessonCompleted(lesson.id);
                    final isCurrent = lesson.id == nextLessonId;
                    // Smooth S-curve offset
                    final double wave = math.sin((lIdx + 0.3) * 1.15) * 68.0;

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (lIdx == 1 && uIdx % 2 == 0)
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: MascotAvatar(
                                mood: MascotMood.idle,
                                size: 68,
                              ),
                            ),
                          Transform.translate(
                            offset: Offset(wave, 0),
                            child: Column(
                              children: [
                                if (isCurrent)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 4),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: unitColor,
                                        width: 2,
                                      ),
                                    ),
                                    child: Text(
                                      'START',
                                      style: TextStyle(
                                        color: unitColor,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 11,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                TactilePathNode(
                                  color: unitColor,
                                  icon: lIdx == unit.lessons.length - 1
                                      ? Icons.emoji_events_rounded
                                      : unitIcon(unit.icon),
                                  completed: completed,
                                  isCurrent: isCurrent,
                                  progress: completed ? 1.0 : 0.0,
                                  badgeText: 'L${lesson.order}',
                                  onTap: () =>
                                      _openLessonSheet(context, unit, lesson),
                                ),
                                const SizedBox(height: 4),
                                SizedBox(
                                  width: 150,
                                  child: Text(
                                    lesson.title,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (lIdx == 2 && uIdx % 2 == 1)
                            const Padding(
                              padding: EdgeInsets.only(left: 12),
                              child: MascotAvatar(
                                mood: MascotMood.happy,
                                size: 68,
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
