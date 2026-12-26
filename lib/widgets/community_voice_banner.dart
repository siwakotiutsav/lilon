import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/responsive_layout.dart';
import 'voice_updates_panel.dart';

/// Compact, dismissible info banner shown on languages that have community
/// human voices available (e.g., Nepali), explaining automatic Best Community
/// Voice selection and offering a one-tap `Switch Voice` action.
class CommunityVoiceBanner extends StatelessWidget {
  final AppState appState;
  final EdgeInsetsGeometry margin;

  const CommunityVoiceBanner({
    super.key,
    required this.appState,
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    if (!appState.shouldShowCommunityVoiceBanner) {
      return const SizedBox.shrink();
    }
    final langName = appState.activeCourse.name;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      key: const ValueKey('community_voice_info_banner'),
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.prayerTeal.withValues(alpha: 0.16)
            : AppColors.prayerTeal.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.prayerTeal.withValues(alpha: 0.42),
          width: 1.4,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.prayerTeal,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.record_voice_over_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Community voices are now available for $langName!',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'LILON automatically plays the highest-rated human voice. Tap the voice pill anytime to switch contributors, compare voices, or rate pronunciations.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 12, height: 1.35),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('banner_switch_voice_btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () =>
                          showQuickVoiceSwitcherSheet(context, appState),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text(
                        'Switch Voice',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('banner_got_it_btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () {
                        appState.hapticLight();
                        appState.dismissCommunityVoiceBannerForActiveLanguage();
                      },
                      child: const Text(
                        'Got it',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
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
    );
  }
}

/// Quick Voice Source Switcher (dialog on desktop, bottom sheet on mobile/tablet)
/// letting learners switch between Automatic Best Community Voice, Random Human
/// Voice, a specific contributor, or Device/Offline TTS, plus sync voice clips.
Future<void> showQuickVoiceSwitcherSheet(
  BuildContext context,
  AppState appState,
) async {
  appState.hapticLight();
  final contributors = await appState.communityCatalog
      .listContributorsForDialect(
    appState.activeLanguageId,
    appState.activeDialect.dialectId,
  );
  if (!context.mounted) return;

  final isDesktop =
      ResponsiveLayout.isDesktopWidth(MediaQuery.sizeOf(context).width);

  Widget buildContent(BuildContext ctx) {
    return StatefulBuilder(
      builder: (ctx, setSheetState) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.graphic_eq_rounded,
                    color: AppColors.prayerTeal,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Voice Source • ${appState.activeCourse.name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16.5,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                key: const ValueKey('quick_prefer_community_switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Use Community Human Voices First (Default)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Plays highest-rated verified/community human clips automatically before falling back to device TTS.',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: appState.preferCommunityVoice,
                onChanged: (v) {
                  appState.setPreferCommunityVoice(v);
                  setSheetState(() {});
                },
              ),
              if (appState.preferCommunityVoice) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<CommunityVoiceMode>(
                  key: const ValueKey('quick_voice_mode_dropdown'),
                  initialValue: appState.communityVoiceMode,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Community Voice Selection',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: CommunityVoiceMode.values
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text(m.label, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      appState.setCommunityVoiceMode(v);
                      setSheetState(() {});
                    }
                  },
                ),
                if (contributors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('quick_contributor_dropdown'),
                    initialValue: appState.preferredCommunityContributorId !=
                                null &&
                            contributors.any(
                              (c) =>
                                  c.contributorId ==
                                  appState.preferredCommunityContributorId,
                            )
                        ? appState.preferredCommunityContributorId!
                        : '',
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Preferred Contributor',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Automatic (Best / Highest-Rated)'),
                      ),
                      ...contributors.map(
                        (c) => DropdownMenuItem(
                          value: c.contributorId,
                          child: Text(
                            '${c.pseudonym} (${c.count} clips)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == null || v.isEmpty) {
                        appState.setPreferredCommunityContributor(null);
                        appState.setCommunityVoiceMode(
                          CommunityVoiceMode.consistent,
                        );
                      } else {
                        appState.setPreferredCommunityContributor(v);
                        appState.setCommunityVoiceMode(
                          CommunityVoiceMode.preferredContributor,
                        );
                      }
                      setSheetState(() {});
                    },
                  ),
                ],
              ],
              const SizedBox(height: 14),
              VoiceUpdatesPanel(appState: appState, compact: true),
            ],
          ),
        );
      },
    );
  }

  if (isDesktop) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: buildContent(ctx),
        ),
      ),
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(child: buildContent(ctx)),
    );
  }
}
