import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../models/language_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/community_attribution_bar.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';

/// Community Welcome & Contributors Attribution Screen (v4.0.0 Section 1.2).
///
/// Accessible on first launch (skip-able) and anytime from Profile/About.
/// Thanks the community for preserving Nepal's languages, shows live
/// contributor statistics, acknowledges live local contributor milestones,
/// and displays ONLY public attributions (`display_name`, language/dialect,
/// chosen mascot, batch count — NEVER email addresses).
class CommunityWelcomeScreen extends StatefulWidget {
  final AppState appState;
  final VoidCallback? onContinue;
  final bool isFirstLaunch;

  const CommunityWelcomeScreen({
    super.key,
    required this.appState,
    this.onContinue,
    this.isFirstLaunch = false,
  });

  @override
  State<CommunityWelcomeScreen> createState() => _CommunityWelcomeScreenState();
}

class _CommunityWelcomeScreenState extends State<CommunityWelcomeScreen> {
  List<PublicContributorAttribution> _attributions = [];
  List<ContributionHistoryRecord> _localHistory = [];
  int _activeLanguagesCount = 0;
  int _totalWordsVoiced = 0;
  bool _loading = true;

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    _loadCommunityStats();
  }

  Future<void> _loadCommunityStats() async {
    try {
      final catalog = appState.communityCatalog.cachedCatalog ??
          await appState.communityCatalog.fetchMasterCatalog();
      final history = await appState.communitySubmissions.loadHistory();
      final attributions =
          await appState.communityCatalog.collectPublicContributorAttributions(
        historyRecords: history,
      );

      final activeLangs = LilonLanguageCatalog.courses
          .where((c) => c.hasInstallablePack)
          .length;

      int voiced = 0;
      for (final lang in catalog.languages) {
        voiced += lang.coveredUniqueWordCount;
      }
      for (final a in attributions) {
        if (voiced < a.recordingCount) {
          voiced += a.recordingCount;
        }
      }

      if (!mounted) return;
      setState(() {
        _attributions = attributions;
        _localHistory = history;
        _activeLanguagesCount = activeLangs;
        _totalWordsVoiced = voiced;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveBatches = _localHistory
        .where((h) => h.status == 'COMMUNITY_CONTRIBUTED' || h.publishedCount > 0)
        .toList();

    return Scaffold(
      appBar: widget.isFirstLaunch
          ? AppBar(
              title: const Text('Welcome to LILON'),
              actions: [
                TextButton(
                  key: const ValueKey('welcome_skip_btn'),
                  onPressed: widget.onContinue,
                  child: const Text(
                    'Skip',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            )
          : AppBar(
              title: const Text('Community Contributors'),
            ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          children: [
            // Hero gratitude card with LILON mascots
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.emerald, AppColors.teal],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MascotAvatar(
                        character: CharacterType.adultMale,
                        mood: MascotMood.happy,
                        size: 52,
                      ),
                      SizedBox(width: 6),
                      MascotAvatar(
                        character: CharacterType.adultFemale,
                        mood: MascotMood.celebrating,
                        size: 58,
                      ),
                      SizedBox(width: 6),
                      MascotAvatar(
                        character: CharacterType.dog,
                        mood: MascotMood.happy,
                        size: 52,
                      ),
                      SizedBox(width: 6),
                      MascotAvatar(
                        character: CharacterType.parrot,
                        mood: MascotMood.speaking,
                        size: 54,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Thank You for Preserving Nepal\'s Languages',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'LILON ("Speak Your Roots.") is a noncommercial, offline-first community platform built with authentic human voices — zero AI voice cloning, zero ads, and zero paywalls.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.94),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            const CommunityCourseDisclaimerBanner(
              customMessage:
                  'Privacy Promise: Only public LILON display badges, chosen mascots, and language stats appear here — emails are never published.',
            ),
            const SizedBox(height: 14),

            // Milestone acknowledgement badge for local contributors
            if (liveBatches.isNotEmpty) ...[
              Container(
                key: const ValueKey('contributor_milestone_badge'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.goldDark.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.emoji_events_rounded,
                      color: AppColors.goldDark,
                      size: 30,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Your Community Voice Batch Is Live!',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              color: AppColors.goldDark,
                            ),
                          ),
                          Text(
                            'Thank you! ${liveBatches.length} submitted batch(es) are helping learners hear authentic pronunciation.',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Live stats row
            Row(
              children: [
                Expanded(
                  child: _WelcomeStatCard(
                    value: '$_activeLanguagesCount',
                    label: 'Languages Active',
                    color: AppColors.emerald,
                    icon: Icons.public_rounded,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WelcomeStatCard(
                    value: '$_totalWordsVoiced',
                    label: 'Words Voiced',
                    color: AppColors.sky,
                    icon: Icons.record_voice_over_rounded,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WelcomeStatCard(
                    value: '${_attributions.length}',
                    label: 'Contributors',
                    color: AppColors.purple,
                    icon: Icons.favorite_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            Text(
              'Community Contributors',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_attributions.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const MascotAvatar(
                        character: CharacterType.parrot,
                        mood: MascotMood.encouraging,
                        size: 48,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Be one of the first voices in your community! Open the Train Voice tab anytime to record pronunciations or build a new language course.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._attributions.map((contrib) {
                final mascot = CharacterType.fromId(contrib.preferredMascotId);
                final course =
                    LilonLanguageCatalog.maybeById(contrib.languageId);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: MascotAvatar(
                      character: mascot,
                      mood: MascotMood.happy,
                      size: 44,
                    ),
                    title: Text(
                      contrib.displayName,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    subtitle: Text(
                      '${course?.name ?? contrib.languageId} (${contrib.dialectId}) • ${mascot.name} • ${contrib.voiceCategory.label}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: Chip(
                      label: Text(
                        '${contrib.batchCount} batch${contrib.batchCount == 1 ? '' : 'es'} • ${contrib.recordingCount} clips',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                );
              }),

            if (widget.isFirstLaunch && widget.onContinue != null) ...[
              const SizedBox(height: 18),
              TactileButton(
                key: const ValueKey('welcome_continue_btn'),
                color: AppColors.emerald,
                onPressed: widget.onContinue,
                child: const Text('Start Learning'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WelcomeStatCard extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final IconData icon;

  const _WelcomeStatCard({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 20,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
