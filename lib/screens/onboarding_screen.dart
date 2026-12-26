import 'package:material_ui/material_ui.dart';

import '../l10n/lilon_strings.dart';
import '../models/language_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';

/// LILON 2-step onboarding flow:
/// Step 1: "What language do you understand?" (interface & explanation language)
/// Step 2: "What language would you like to learn?" (Nepal-first catalog + Spanish)
class OnboardingScreen extends StatefulWidget {
  final AppState appState;

  const OnboardingScreen({super.key, required this.appState});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0; // 0 = known/interface language, 1 = learning language
  String _selectedInterface = 'en';
  String _selectedLearningId = 'ne';
  String _selectedDialectId = 'ne-NP';
  bool _installing = false;
  String _installStatus = '';

  LilonStrings get _strings => LilonStrings(_selectedInterface);

  LanguageCourseSpec get _selectedCourse =>
      LilonLanguageCatalog.byId(_selectedLearningId);

  DialectVariety get _selectedDialect =>
      _selectedCourse.dialectById(_selectedDialectId);

  Future<void> _finishOnboarding() async {
    setState(() {
      _installing = true;
      _installStatus = 'Setting up LILON...';
    });
    try {
      await widget.appState.completeOnboarding(
        interfaceLanguage: _selectedInterface,
        knownLanguage: _selectedInterface,
        learningLanguageId: _selectedLearningId,
        dialectId: _selectedDialectId,
        onPackProgress: (p) {
          if (mounted) {
            setState(() => _installStatus = p.statusText);
          }
        },
      );
    } finally {
      if (mounted) {
        setState(() => _installing = false);
      }
    }
  }

  Color _availabilityColor(CourseAvailability availability) {
    return switch (availability) {
      CourseAvailability.available => AppColors.emerald,
      CourseAvailability.beginnerAvailable => AppColors.sky,
      CourseAvailability.inDevelopment => AppColors.goldDark,
      CourseAvailability.communityNeeded => AppColors.purple,
    };
  }

  String _availabilityLabel(CourseAvailability availability) {
    return switch (availability) {
      CourseAvailability.available => _strings.t('avail_available'),
      CourseAvailability.beginnerAvailable => _strings.t('avail_beginner'),
      CourseAvailability.inDevelopment => _strings.t('avail_dev'),
      CourseAvailability.communityNeeded => _strings.t('avail_community'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final clothing = _step == 1
        ? _selectedDialect.clothingPack
        : CulturalClothingPack.neutral;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Brand Header with the 4 LILON companions
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MascotAvatar(
                        character: CharacterType.adultMale,
                        clothingPack: clothing,
                        size: 54,
                      ),
                      const SizedBox(width: 8),
                      MascotAvatar(
                        character: CharacterType.adultFemale,
                        clothingPack: clothing,
                        mood: MascotMood.happy,
                        size: 62,
                      ),
                      const SizedBox(width: 8),
                      MascotAvatar(
                        character: CharacterType.boy,
                        clothingPack: clothing,
                        size: 54,
                      ),
                      const SizedBox(width: 8),
                      MascotAvatar(
                        character: CharacterType.girl,
                        clothingPack: clothing,
                        size: 54,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'LILON',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 28,
                      letterSpacing: 1.4,
                      color: AppColors.emerald,
                    ),
                  ),
                  Text(
                    _strings.t('app_full_name'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    '"${_strings.t('tagline')}"',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: AppColors.sky,
                    ),
                  ),
                ],
              ),
            ),

            // Progress indicator
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _step == 0 ? 0.5 : 1.0,
                  minHeight: 8,
                  valueColor: const AlwaysStoppedAnimation(AppColors.emerald),
                ),
              ),
            ),
            const SizedBox(height: 14),

            Expanded(
              child: _step == 0
                  ? _buildStepKnownLanguage(context)
                  : _buildStepLearningLanguage(context),
            ),

            // Bottom CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_installing) ...[
                    Text(
                      _installStatus,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: AppColors.emeraldDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      if (_step == 1) ...[
                        OutlinedButton(
                          onPressed: _installing
                              ? null
                              : () => setState(() => _step = 0),
                          child: const Text('Back'),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: TactileButton(
                          color: AppColors.emerald,
                          onPressed: _installing
                              ? null
                              : () {
                                  if (_step == 0) {
                                    setState(() => _step = 1);
                                  } else {
                                    _finishOnboarding();
                                  }
                                },
                          child: Text(
                            _step == 0
                                ? _strings.t('continue_btn')
                                : _strings.t('start_learning'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepKnownLanguage(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      children: [
        Text(
          _strings.t('onboarding_q1'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          _strings.t('onboarding_q1_sub'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        ...LilonLanguageCatalog.interfaceLanguages.map((lang) {
          final selected = _selectedInterface == lang.code;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TactileTile(
              key: ValueKey('onboard_ui_${lang.code}'),
              selected: selected,
              onTap: () => setState(() => _selectedInterface = lang.code),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lang.nativeName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16.5,
                          ),
                        ),
                        Text(
                          '${lang.name}${lang.builtIn ? ' • Built-in' : ' • Configurable'}',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.emerald,
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStepLearningLanguage(BuildContext context) {
    final availableCourses = LilonLanguageCatalog.courses
        .where((c) => c.hasInstallablePack)
        .toList();
    final comingSoonCourses = LilonLanguageCatalog.courses
        .where((c) => !c.hasInstallablePack)
        .toList();

    Widget buildTile(LanguageCourseSpec course) {
      final selected = _selectedLearningId == course.languageId;
      final badgeColor = _availabilityColor(course.availability);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: TactileTile(
          key: ValueKey('onboard_learn_${course.languageId}'),
          selected: selected,
          onTap: () {
            setState(() {
              _selectedLearningId = course.languageId;
              _selectedDialectId = course.dialects.first.dialectId;
            });
          },
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${course.name} • ${course.nativeName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            course.hasInstallablePack
                                ? _availabilityLabel(course.availability)
                                : 'Coming Soon',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: badgeColor,
                            ),
                          ),
                        ),
                        if (course.hasInstallablePack)
                          Text(
                            course.supportedLevelLabel,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontSize: 11),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.emerald,
                ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      children: [
        Text(
          _strings.t('onboarding_q2'),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w900,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          _strings.t('onboarding_q2_sub'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),

        // Dialect picker if selected course has multiple varieties
        if (_selectedCourse.dialects.length > 1) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Variety / Dialect for ${_selectedCourse.name}:',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selectedCourse.dialects.map((d) {
                      final isSel = d.dialectId == _selectedDialectId;
                      return ChoiceChip(
                        label: Text(d.name),
                        selected: isSel,
                        onSelected: (_) =>
                            setState(() => _selectedDialectId = d.dialectId),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        if (!_selectedCourse.hasInstallablePack)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${_selectedCourse.name} is Coming Soon (no playable lessons yet). '
              'LILON will save it as your heritage goal and start you with a playable course right away.',
              style: const TextStyle(fontSize: 12.5, height: 1.35),
            ),
          ),

        // SECTION A: AVAILABLE TO LEARN (Playable courses first!)
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            'AVAILABLE TO LEARN',
            key: ValueKey('onboard_section_available'),
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 12,
              letterSpacing: 0.8,
              color: AppColors.emerald,
            ),
          ),
        ),
        ...availableCourses.map(buildTile),

        // SECTION B: COMING SOON (Placeholders without playable lessons)
        const Padding(
          padding: EdgeInsets.only(top: 12, bottom: 8),
          child: Text(
            'COMING SOON',
            key: ValueKey('onboard_section_coming_soon'),
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 12,
              letterSpacing: 0.8,
              color: AppColors.goldDark,
            ),
          ),
        ),
        ...comingSoonCourses.map(buildTile),
      ],
    );
  }
}
