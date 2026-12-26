import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/lesson_vocab_helper.dart';
import '../utils/responsive_layout.dart';
import '../widgets/community_attribution_bar.dart';
import '../widgets/community_voice_banner.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';
import 'guidebook_screen.dart';
import 'lesson_screen.dart';
import 'practice_screen.dart';

class LearnScreen extends StatefulWidget {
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

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _unitKeys = {};
  bool _hasAutoScrolled = false;

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLastUnit());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToLastUnit() {
    if (_hasAutoScrolled || !mounted) return;
    final targetUnitId =
        appState.activeSession?.unitId ?? appState.profile.lastUnitId;
    if (targetUnitId == null) return;

    final section = appState.currentSection;
    if (section == null) return;
    // Skip scrolling if already at the first unit in the section
    if (section.units.isNotEmpty && section.units.first.id == targetUnitId) {
      _hasAutoScrolled = true;
      return;
    }

    final key = _unitKeys[targetUnitId];
    if (key?.currentContext != null) {
      _hasAutoScrolled = true;
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: 0.08,
      );
    }
  }

  void _openLesson(BuildContext context, CurriculumUnit unit, Lesson lesson) {
    appState.rememberActiveUnit(unit.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LessonScreen(
          appState: appState,
          unit: unit,
          lesson: lesson,
        ),
      ),
    );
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
                  'Choose Section • ${appState.activeCourse.name}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${appState.activeCourse.supportedLevelLabel} — jump anywhere anytime!',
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
                          if (_scrollController.hasClients) {
                            _scrollController.jumpTo(0);
                          }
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
    final inProgress = appState.isLessonInProgress(lesson.id);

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
                    if (inProgress)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sky.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'IN PROGRESS',
                          style: TextStyle(
                            color: AppColors.skyDark,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      )
                    else if (progress != null && progress.isCompleted)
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
                  inProgress
                      ? 'Resume right where you left off • +${lesson.xpReward} XP'
                      : 'Learn new words → ${lesson.exercises.length} quiz exercises • +${lesson.xpReward} XP',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                TactileButton(
                  color: inProgress ? AppColors.sky : color,
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openLesson(context, unit, lesson);
                  },
                  child: Text(
                    inProgress
                        ? 'RESUME LESSON (+${lesson.xpReward} XP)'
                        : (progress != null && progress.isCompleted
                            ? 'PRACTICE AGAIN (+${lesson.xpReward} XP)'
                            : 'START LESSON (+${lesson.xpReward} XP)'),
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

  Widget _buildContinueCard(BuildContext context) {
    final session = appState.activeSession;
    if (session == null) return const SizedBox.shrink();
    final unit = appState.curriculum.unitById(session.unitId);
    final lesson = appState.curriculum.lessonById(session.lessonId);
    if (unit == null || lesson == null) return const SizedBox.shrink();

    final teachCount = LessonVocabHelper.buildTeachCards(unit, lesson).length;
    final totalQuiz = lesson.exercises.length + session.retryExerciseIds.length;
    final stepText = session.isLearnWordsPhase
        ? 'Learn Words • Word ${session.currentIndex + 1} of $teachCount'
        : 'Quiz • Step ${session.currentIndex + 1} of $totalQuiz';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.emerald, width: 2.2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.emerald.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: AppColors.emerald,
                  size: 32,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CONTINUE WHERE YOU LEFT OFF',
                      style: TextStyle(
                        color: AppColors.emeraldDark,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Unit ${unit.order}: ${lesson.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      stepText,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TactileButton(
                expand: false,
                color: AppColors.emerald,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                onPressed: () => _openLesson(context, unit, lesson),
                child: const Text('RESUME', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeakWordsShortcut(BuildContext context) {
    final weakCount = appState.weakVocabCount;
    final dueCount = appState.dueSrsCount;
    final badgeCount = weakCount > 0 ? weakCount : dueCount;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: () {
          appState.hapticLight();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SrsQuizScreen(appState: appState),
            ),
          );
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: AppColors.coral.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.coral.withValues(alpha: 0.35),
              width: 1.6,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.coral,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.psychology_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Practice Weak Words',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      badgeCount > 0
                          ? '$badgeCount words ready for smart SRS review'
                          : 'Quick spaced-repetition drill for tricky words',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.coral,
                size: 26,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopUnitGrid(
    BuildContext context,
    CefrSection section,
    String? nextLessonId,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final units = section.units;
    final rows = (units.length / 2).ceil();

    return Column(
      key: const ValueKey('desktop_learn_unit_grid'),
      children: List.generate(rows, (rIdx) {
        final left = units[rIdx * 2];
        final rightIdx = rIdx * 2 + 1;
        final right = rightIdx < units.length ? units[rightIdx] : null;
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildDesktopUnitCard(
                  context,
                  section,
                  left,
                  nextLessonId,
                  isDark,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: right != null
                    ? _buildDesktopUnitCard(
                        context,
                        section,
                        right,
                        nextLessonId,
                        isDark,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildDesktopUnitCard(
    BuildContext context,
    CefrSection section,
    CurriculumUnit unit,
    String? nextLessonId,
    bool isDark,
  ) {
    final unitColor = AppColors.fromHex(unit.colorHex);
    final ratio = appState.unitCompletionRatio(unit);
    final unitKey = _unitKeys.putIfAbsent(unit.id, GlobalKey.new);

    return Card(
      key: unitKey,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: unitColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${section.code} • UNIT ${unit.order}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w800,
                          fontSize: 10.5,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        unit.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                  ),
                  onPressed: () {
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
                  icon: const Icon(Icons.menu_book_rounded, size: 14),
                  label: const Text(
                    'Guide',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: unitColor.withValues(alpha: 0.16),
                    valueColor: AlwaysStoppedAnimation(unitColor),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: unit.lessons.map((lesson) {
                    final done = appState.isLessonCompleted(lesson.id);
                    final inProg = appState.isLessonInProgress(lesson.id);
                    final isNext = lesson.id == nextLessonId;
                    return ActionChip(
                      avatar: Icon(
                        done
                            ? Icons.check_circle_rounded
                            : (inProg || isNext
                                ? Icons.play_circle_fill_rounded
                                : Icons.circle_outlined),
                        size: 16,
                        color: done
                            ? AppColors.emerald
                            : (inProg || isNext ? unitColor : null),
                      ),
                      label: Text(
                        'L${lesson.order}: ${lesson.title}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: (inProg || isNext)
                              ? FontWeight.w900
                              : FontWeight.w700,
                        ),
                      ),
                      side: BorderSide(
                        color: (inProg || isNext)
                            ? unitColor
                            : (isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder),
                        width: (inProg || isNext) ? 1.6 : 1,
                      ),
                      onPressed: () => _openLesson(context, unit, lesson),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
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
    String? nextLessonId = appState.activeSession?.lessonId;
    if (nextLessonId == null) {
      for (final u in section.units) {
        for (final l in u.lessons) {
          if (!appState.isLessonCompleted(l.id)) {
            nextLessonId = l.id;
            break;
          }
        }
        if (nextLessonId != null) break;
      }
    }

    return ResponsiveCenterContainer(
      maxWidth: ResponsiveLayout.maxLearnPathWidth,
      child: Column(
        children: [
        if (appState.isActiveCourseCommunityCreated)
          const Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: CommunityCourseDisclaimerBanner(),
          ),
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
                          appState.activeLanguageId == 'es'
                              ? 'Tap to switch A1–C1 • All units freely open'
                              : '${appState.activeDialect.name} • Tap to switch sections',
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

        // Vertical Winding Skill-Tree Path with Floating "Continue" CTA
        Expanded(
          child: Stack(
            children: [
              ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 96),
                children: [
              if (appState.streakFreezeNotice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sky.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.sky.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.ac_unit_rounded, color: AppColors.sky),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            appState.streakFreezeNotice!,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: appState.dismissStreakFreezeNotice,
                        ),
                      ],
                    ),
                  ),
                ),

              CommunityVoiceBanner(
                appState: appState,
                margin: const EdgeInsets.only(bottom: 10),
              ),
              _buildContinueCard(context),
              _buildWeakWordsShortcut(context),

              if (ResponsiveLayout.isDesktopWidth(
                MediaQuery.sizeOf(context).width,
              ))
                _buildDesktopUnitGrid(context, section, nextLessonId)
              else
                ...List.generate(section.units.length, (uIdx) {
                final unit = section.units[uIdx];
                final unitColor = AppColors.fromHex(unit.colorHex);
                final ratio = appState.unitCompletionRatio(unit);
                final unitKey = _unitKeys.putIfAbsent(unit.id, GlobalKey.new);

                return Column(
                  key: unitKey,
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
                      final inProgress = appState.isLessonInProgress(lesson.id);
                      final isCurrent = lesson.id == nextLessonId;
                      final double wave = math.sin((lIdx + 0.3) * 1.15) * 68.0;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (lIdx == 1 && uIdx % 2 == 0)
                              Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: MascotAvatar(
                                  character: CharacterType
                                      .values[uIdx % CharacterType.values.length],
                                  clothingPack: appState.activeClothingPack,
                                  mood: MascotMood.neutral,
                                  size: 68,
                                ),
                              ),
                            Transform.translate(
                              offset: Offset(wave, 0),
                              child: Column(
                                children: [
                                  if (inProgress || isCurrent)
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
                                          color: inProgress
                                              ? AppColors.sky
                                              : unitColor,
                                          width: 2,
                                        ),
                                      ),
                                      child: Text(
                                        inProgress ? 'RESUME' : 'START',
                                        style: TextStyle(
                                          color: inProgress
                                              ? AppColors.sky
                                              : unitColor,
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
                                        : LearnScreen.unitIcon(unit.icon),
                                    completed: completed,
                                    isCurrent: isCurrent || inProgress,
                                    progress: completed
                                        ? 1.0
                                        : (inProgress ? 0.5 : 0.0),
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
                              Padding(
                                padding: const EdgeInsets.only(left: 12),
                                child: MascotAvatar(
                                  character: CharacterType.values[
                                      (uIdx + 2) % CharacterType.values.length],
                                  clothingPack: appState.activeClothingPack,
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
              }),
            ],
          ),
              // Floating "Continue" CTA jumping straight into checkpoint or next lesson
              Builder(
                builder: (ctx) {
                  final rec = appState.nextRecommendedLesson();
                  if (rec == null) return const SizedBox.shrink();
                  final (recUnit, recLesson, isResume) = rec;
                  return Positioned(
                    right: 16,
                    bottom: 16,
                    child: TactileButton(
                      expand: false,
                      color: isResume ? AppColors.sky : AppColors.emerald,
                      borderRadius: 24,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      onPressed: () => _openLesson(ctx, recUnit, recLesson),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isResume
                                ? Icons.history_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isResume
                                ? 'CONTINUE • U${recUnit.order} L${recLesson.order}'
                                : 'CONTINUE',
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
      ),
    );
  }
}
