import 'package:material_ui/material_ui.dart';

import '../models/language_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';

/// Full LILON Language Catalog, Dialect Selector, Modular Language Pack
/// Installer/Remover, Speech Capability Inspector, and Cultural Attire Preview.
class LanguageCatalogScreen extends StatefulWidget {
  final AppState appState;

  const LanguageCatalogScreen({super.key, required this.appState});

  @override
  State<LanguageCatalogScreen> createState() => _LanguageCatalogScreenState();
}

class _LanguageCatalogScreenState extends State<LanguageCatalogScreen> {
  String _filter = 'All'; // 'All', 'Nepal', 'Installed', 'Available'
  String? _installingLangId;
  double _installProgress = 0.0;
  String _installStatus = '';

  AppState get appState => widget.appState;

  List<LanguageCourseSpec> get _filteredCourses {
    return LilonLanguageCatalog.courses.where((c) {
      switch (_filter) {
        case 'Nepal':
          return c.isNepalLanguage;
        case 'Installed':
          return appState.isPackInstalled(c.languageId);
        case 'Available':
          return c.hasInstallablePack;
        default:
          return true;
      }
    }).toList();
  }

  Color _availabilityColor(CourseAvailability a) {
    return switch (a) {
      CourseAvailability.available => AppColors.emerald,
      CourseAvailability.beginnerAvailable => AppColors.sky,
      CourseAvailability.inDevelopment => AppColors.goldDark,
      CourseAvailability.communityNeeded => AppColors.purple,
    };
  }

  String _availabilityLabel(CourseAvailability a) {
    final s = appState.strings;
    return switch (a) {
      CourseAvailability.available => s.t('avail_available'),
      CourseAvailability.beginnerAvailable => s.t('avail_beginner'),
      CourseAvailability.inDevelopment => s.t('avail_dev'),
      CourseAvailability.communityNeeded => s.t('avail_community'),
    };
  }

  Future<void> _installAndOptionallySwitch(
    LanguageCourseSpec course,
    String dialectId, {
    bool switchAfter = true,
  }) async {
    setState(() {
      _installingLangId = course.languageId;
      _installProgress = 0.1;
      _installStatus = 'Preparing ${course.name} pack...';
    });

    try {
      await appState.installLanguagePack(
        course.languageId,
        dialectId: dialectId,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _installProgress = p.progress;
            _installStatus = p.statusText;
          });
        },
      );
      if (switchAfter) {
        await appState.switchLearningLanguage(
          course.languageId,
          dialectId: dialectId,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${course.name} pack verified & installed offline!',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not install pack: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _installingLangId = null;
          _installProgress = 0.0;
          _installStatus = '';
        });
      }
    }
  }

  void _openCourseDetailSheet(LanguageCourseSpec course) {
    final enrolled = appState.enrollmentFor(course.languageId);
    String selectedDialectId =
        enrolled?.dialectId ?? course.dialects.first.dialectId;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final dialect = course.dialectById(selectedDialectId);
            final caps = dialect.capabilities;
            final installed = appState.isPackInstalled(course.languageId);
            final isActive = appState.activeLanguageId == course.languageId &&
                appState.profile.activeDialectId == dialect.dialectId;
            final isPrimary =
                appState.profile.primaryLanguageId == course.languageId;
            final installedMeta = appState.installedPacks[course.languageId];

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.82,
              minChildSize: 0.55,
              maxChildSize: 0.94,
              builder: (_, scrollController) {
                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                  children: [
                    // Header
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${course.name} (${course.nativeName})',
                                style: Theme.of(ctx).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${course.writingSystem} • ${course.regionSummary}',
                                style: Theme.of(ctx)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _availabilityColor(course.availability)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _availabilityLabel(course.availability),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                              color: _availabilityColor(course.availability),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Modular Cultural Mascot Attire Preview
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'LILON Companions • ${dialect.clothingPack.displayName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children:
                                  CharacterType.humanCompanions.map((c) {
                                return Column(
                                  children: [
                                    MascotAvatar(
                                      character: c,
                                      clothingPack: dialect.clothingPack,
                                      size: 56,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      c.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              dialect.clothingPack.verifiedReference,
                              style: Theme.of(ctx)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Separate Dialect / Variety Selector
                    const Text(
                      'DIALECT / VARIETY',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                        letterSpacing: 0.7,
                        color: AppColors.sky,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: course.dialects.map((d) {
                        final sel = d.dialectId == selectedDialectId;
                        return ChoiceChip(
                          label: Text('${d.name} (${d.nativeName})'),
                          selected: sel,
                          onSelected: (_) => setSheetState(
                            () => selectedDialectId = d.dialectId,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Region: ${dialect.region}',
                      style: Theme.of(ctx)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontSize: 12),
                    ),
                    const SizedBox(height: 14),

                    // Verified Speech Capability Registry
                    const Text(
                      'VERIFIED SPEECH CAPABILITY REGISTRY',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                        letterSpacing: 0.7,
                        color: AppColors.emerald,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _CapChip('Text Lessons', caps.textLessons),
                                _CapChip('Native Audio', caps.nativeAudio),
                                _CapChip(
                                  'Offline TTS',
                                  caps.offlineTtsAvailable,
                                ),
                                _CapChip(
                                  'Android TTS',
                                  caps.androidTtsAvailable,
                                ),
                                _CapChip('Verified ASR', caps.asrVerified),
                                _CapChip(
                                  'Pronunciation Score',
                                  caps.pronunciationScoringVerified,
                                ),
                              ],
                            ),
                            if (caps.recommendedTtsModelId != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'TTS Model: ${caps.recommendedTtsModelId} (${caps.ttsModelSizeLabel} • ${caps.ttsModelLicense ?? 'Verify license'} • ${caps.ttsModelStatus})',
                                style: Theme.of(ctx)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                            if (caps.notes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                caps.notes,
                                style: Theme.of(ctx)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontSize: 12),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Linguistic Sources & Attribution
                    if (course.sourceIds.isNotEmpty) ...[
                      const Text(
                        'LINGUISTIC SOURCES & VERIFICATION',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 11.5,
                          letterSpacing: 0.7,
                          color: AppColors.purple,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...course.sourceIds.map((id) {
                        final src = LilonLanguageCatalog.sourceById(id);
                        if (src == null) return const SizedBox.shrink();
                        return Card(
                          child: ListTile(
                            dense: true,
                            title: Text(
                              src.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              'License: ${src.license}\nStatus: ${src.status.name} — ${src.suitabilityNotes}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                    ],

                    // Pack Actions
                    if (course.hasInstallablePack) ...[
                      if (!installed)
                        TactileButton(
                          key: ValueKey('install_pack_${course.languageId}'),
                          color: AppColors.emerald,
                          onPressed: () {
                            Navigator.pop(ctx);
                            _installAndOptionallySwitch(
                              course,
                              selectedDialectId,
                              switchAfter: true,
                            );
                          },
                          child: Text(
                            'DOWNLOAD ${course.name.toUpperCase()} (${course.sizeLabel})',
                          ),
                        )
                      else ...[
                        if (!isActive)
                          TactileButton(
                            key: ValueKey('switch_lang_${course.languageId}'),
                            color: AppColors.emerald,
                            onPressed: () async {
                              await appState.switchLearningLanguage(
                                course.languageId,
                                dialectId: selectedDialectId,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: Text(
                              'START LEARNING ${course.name.toUpperCase()}',
                            ),
                          )
                        else
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Text(
                              'Currently Active Learning Language ✓',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: AppColors.emeraldDark,
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (!isPrimary)
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await appState.setPrimaryLanguage(
                                      course.languageId,
                                    );
                                    setSheetState(() {});
                                  },
                                  icon: const Icon(Icons.star_outline_rounded),
                                  label: const Text('Set Primary'),
                                ),
                              ),
                            if (!course.isPrebundled) ...[
                              if (!isPrimary) const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: ValueKey(
                                    'update_pack_${course.languageId}',
                                  ),
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _installAndOptionallySwitch(
                                      course,
                                      selectedDialectId,
                                      switchAfter: isActive,
                                    );
                                  },
                                  icon: const Icon(Icons.sync_rounded),
                                  label: const Text('Update Pack'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: ValueKey(
                                    'remove_pack_${course.languageId}',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.coral,
                                  ),
                                  onPressed: () async {
                                    await appState.removeLanguagePack(
                                      course.languageId,
                                    );
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  },
                                  icon: const Icon(Icons.delete_outline_rounded),
                                  label: const Text('Remove'),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (installedMeta != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Pack v${installedMeta.version} • ${(installedMeta.sizeBytes / 1024).toStringAsFixed(1)} KB • Removing a pack keeps all your learning progress safely stored.',
                              style: Theme.of(ctx)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontSize: 11),
                            ),
                          ),
                      ],
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'Lessons for ${course.name} (${dialect.name}) will unlock as soon as a community-reviewed, properly licensed language pack passes LILON\'s linguistic verification workflow. LILON never publishes unverified or fabricated indigenous lessons.',
                          style: const TextStyle(fontSize: 12.5, height: 1.38),
                        ),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final enrolled = appState.enrolledLanguages.values.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('LILON Languages & Packs'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // Installing Progress Banner
          if (_installingLangId != null)
            Card(
              color: AppColors.emerald.withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _installStatus,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _installProgress,
                      valueColor:
                          const AlwaysStoppedAnimation(AppColors.emerald),
                    ),
                  ],
                ),
              ),
            ),

          // My Enrolled Languages (Independent progress!)
          if (enrolled.isNotEmpty) ...[
            const Text(
              'MY LANGUAGES (SEPARATE PROGRESS)',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 11.5,
                letterSpacing: 0.7,
                color: AppColors.emerald,
              ),
            ),
            const SizedBox(height: 8),
            ...enrolled.map((en) {
              final spec = LilonLanguageCatalog.byId(en.languageId);
              final dialect = spec.dialectById(en.dialectId);
              final isActive = appState.activeLanguageId == en.languageId;
              final installed = appState.isPackInstalled(en.languageId);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => _openCourseDetailSheet(spec),
                  leading: MascotAvatar(
                    character: CharacterType.fromId(appState.profile.avatarId),
                    clothingPack: dialect.clothingPack,
                    size: 46,
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${spec.name} • ${dialect.name}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (en.isPrimary) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.gold,
                          size: 16,
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    '${en.totalXp} XP • ${en.accuracyPercent.round()}% accuracy • ${installed ? 'Pack Installed' : 'Pack Not Installed'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: isActive
                      ? const Chip(
                          label: Text(
                            'ACTIVE',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 10,
                            ),
                          ),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                ),
              );
            }),
            const SizedBox(height: 14),
          ],

          // Filter Chips
          const Text(
            'LANGUAGE CATALOG (NEPAL FIRST)',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 11.5,
              letterSpacing: 0.7,
              color: AppColors.sky,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ['All', 'Nepal', 'Available', 'Installed'].map((f) {
              return ChoiceChip(
                label: Text(f),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),

          // SECTION A: AVAILABLE TO LEARN (Playable validated lessons first!)
          if (_filteredCourses.any((c) => c.hasInstallablePack)) ...[
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 8),
              child: Text(
                'AVAILABLE TO LEARN',
                key: ValueKey('catalog_section_available'),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.8,
                  color: AppColors.emerald,
                ),
              ),
            ),
            ..._filteredCourses
                .where((c) => c.hasInstallablePack)
                .map((course) => _buildCatalogCard(context, course)),
          ],

          // SECTION B: COMING SOON (Placeholders with ZERO Download buttons)
          if (_filteredCourses.any((c) => !c.hasInstallablePack)) ...[
            const Padding(
              padding: EdgeInsets.only(top: 12, bottom: 8),
              child: Text(
                'COMING SOON',
                key: ValueKey('catalog_section_coming_soon'),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.8,
                  color: AppColors.goldDark,
                ),
              ),
            ),
            ..._filteredCourses
                .where((c) => !c.hasInstallablePack)
                .map((course) => _buildCatalogCard(context, course)),
          ],
        ],
      ),
    );
  }

  Widget _buildCatalogCard(BuildContext context, LanguageCourseSpec course) {
            final installed = appState.isPackInstalled(course.languageId);
            final isActive = appState.activeLanguageId == course.languageId;
            final badgeColor = _availabilityColor(course.availability);
            final defaultDialectId = course.dialects.first.dialectId;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                key: ValueKey('catalog_item_${course.languageId}'),
                borderRadius: BorderRadius.circular(18),
                onTap: () => _openCourseDetailSheet(course),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MascotAvatar(
                            character: CharacterType.adultFemale,
                            clothingPack: course.dialects.first.clothingPack,
                            size: 48,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${course.name} (${course.nativeName})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  course.hasInstallablePack
                                      ? '${course.supportedLevelLabel} • ${course.writingSystem}'
                                      : 'Coming Soon • Placeholder (${course.writingSystem})',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontSize: 11.5),
                                ),
                                const SizedBox(height: 5),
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
                                        color:
                                            badgeColor.withValues(alpha: 0.16),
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
                                    if (installed)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.emerald
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(7),
                                        ),
                                        child: Text(
                                          isActive
                                              ? 'ACTIVE ✓'
                                              : 'OFFLINE READY ✓',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: AppColors.emeraldDark,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      if (course.hasInstallablePack) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: !installed
                              ? FilledButton.icon(
                                  key: ValueKey(
                                    'card_download_${course.languageId}',
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.emerald,
                                  ),
                                  onPressed: _installingLangId != null
                                      ? null
                                      : () => _installAndOptionallySwitch(
                                            course,
                                            defaultDialectId,
                                            switchAfter: false,
                                          ),
                                  icon: const Icon(
                                    Icons.download_for_offline_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Download ${course.name} (${course.sizeLabel} • Instant Offline)',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              : FilledButton.icon(
                                  key: ValueKey(
                                    'card_start_${course.languageId}',
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: isActive
                                        ? AppColors.sky
                                        : AppColors.emerald,
                                  ),
                                  onPressed: () async {
                                    await appState.switchLearningLanguage(
                                      course.languageId,
                                      dialectId: appState
                                              .enrollmentFor(course.languageId)
                                              ?.dialectId ??
                                          defaultDialectId,
                                    );
                                    if (context.mounted) {
                                      Navigator.pop(context);
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    size: 20,
                                  ),
                                  label: Text(
                                    isActive
                                        ? 'Continue Learning ${course.name}'
                                        : 'Start Learning',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
  }
}

class _CapChip extends StatelessWidget {
  final String label;
  final bool supported;

  const _CapChip(this.label, this.supported);

  @override
  Widget build(BuildContext context) {
    final color = supported ? AppColors.emerald : AppColors.lightSubtext;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            supported ? Icons.check_circle_rounded : Icons.remove_circle_outline,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
