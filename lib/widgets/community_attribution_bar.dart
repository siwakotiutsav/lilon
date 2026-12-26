import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'mascot_avatar.dart';

/// Concise, honest disclaimer shown on community-created courses and
/// community-contributed translations/voices (v4.0.0 Section 3.2).
class CommunityCourseDisclaimerBanner extends StatelessWidget {
  final String? customMessage;
  final bool compact;

  const CommunityCourseDisclaimerBanner({
    super.key,
    this.customMessage,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = customMessage ??
        'Community-Contributed • Verified by learners, not yet linguist-reviewed';
    final accent = isDark ? AppColors.marigold : AppColors.nepalCrimsonSoft;
    return Container(
      key: const ValueKey('community_disclaimer_banner'),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.marigold.withValues(alpha: 0.12)
            : AppColors.nepalCrimsonTint.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Icon(
            Icons.groups_rounded,
            size: 16,
            color: accent,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: isDark ? AppColors.marigoldSoft : AppColors.nepalCrimsonDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Displays BOTH the contributor's chosen MascotAvatar AND display name
/// (`Voiced by LILON-<Name>`) during community voice playback, paired with
/// compact binary 👍 Correct / 👎 Needs Improvement feedback controls.
class CommunityVoiceAttributionChip extends StatefulWidget {
  final AppState appState;
  final CommunityRecordingEntry recording;
  final String? vocabText;
  final String? translationText;
  final VoidCallback? onSkipAndAdvance;
  final VoidCallback? onOpenBatchContribution;
  final Future<void> Function(
    String correctedTranslation,
    String phoneticHint,
  )? onSingleWordCorrection;

  const CommunityVoiceAttributionChip({
    super.key,
    required this.appState,
    required this.recording,
    this.vocabText,
    this.translationText,
    this.onSkipAndAdvance,
    this.onOpenBatchContribution,
    this.onSingleWordCorrection,
  });

  @override
  State<CommunityVoiceAttributionChip> createState() =>
      _CommunityVoiceAttributionChipState();
}

class _CommunityVoiceAttributionChipState
    extends State<CommunityVoiceAttributionChip> {
  String? _voted; // 'up' | 'down' | null
  String? _feedbackNotice;

  Future<void> _handleUpvote() async {
    widget.appState.hapticLight();
    await widget.appState.communityCatalog.recordBinaryFeedback(
      entryId: widget.recording.recordingId,
      targetType: 'voice',
      languageId: widget.recording.languageId,
      dialectId: widget.recording.dialectId,
      vocabId: widget.recording.wordId,
      isUpvote: true,
    );
    if (!mounted) return;
    setState(() {
      _voted = 'up';
      _feedbackNotice = 'Marked helpful!';
    });
  }

  Future<void> _handleDownvote() async {
    widget.appState.hapticMedium();
    await widget.appState.communityCatalog.recordBinaryFeedback(
      entryId: widget.recording.recordingId,
      targetType: 'voice',
      languageId: widget.recording.languageId,
      dialectId: widget.recording.dialectId,
      vocabId: widget.recording.wordId,
      isUpvote: false,
    );
    if (!mounted) return;
    setState(() => _voted = 'down');

    await showCommunityThumbsDownSheet(
      context: context,
      appState: widget.appState,
      entryId: widget.recording.recordingId,
      languageId: widget.recording.languageId,
      dialectId: widget.recording.dialectId,
      vocabId: widget.recording.wordId,
      wordText: widget.vocabText ?? widget.recording.text,
      translationText: widget.translationText ?? '',
      onSkipAndAdvance: widget.onSkipAndAdvance,
      onOpenBatchContribution: widget.onOpenBatchContribution,
      onSingleWordCorrection: widget.onSingleWordCorrection,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rec = widget.recording;
    final mascot = CharacterType.fromId(rec.preferredMascotId);
    final displayName = rec.displayAttributionName;

    return Container(
      key: const ValueKey('community_voice_attribution_chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.emerald.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.emerald.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              MascotAvatar(
                character: mascot,
                clothingPack: widget.appState.activeClothingPack,
                mood: MascotMood.speaking,
                size: 36,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Voiced by $displayName',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: AppColors.emeraldDark,
                      ),
                    ),
                    Text(
                      '${mascot.name} • ${rec.voiceCategory.label} • Community-Contributed',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              // Binary 👍 Correct / 👎 Needs Improvement controls
              IconButton(
                key: const ValueKey('feedback_thumbs_up'),
                tooltip: 'Correct',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _voted == 'up'
                      ? Icons.thumb_up_rounded
                      : Icons.thumb_up_outlined,
                  size: 18,
                  color: _voted == 'up' ? AppColors.emerald : null,
                ),
                onPressed: _handleUpvote,
              ),
              IconButton(
                key: const ValueKey('feedback_thumbs_down'),
                tooltip: 'Needs Improvement',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  _voted == 'down'
                      ? Icons.thumb_down_rounded
                      : Icons.thumb_down_outlined,
                  size: 18,
                  color: _voted == 'down' ? AppColors.coral : null,
                ),
                onPressed: _handleDownvote,
              ),
              IconButton(
                key: const ValueKey('suggest_correction_rerecord_btn'),
                tooltip: 'Suggest Correction / Re-record',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.record_voice_over_outlined, size: 18),
                onPressed: () => _showSingleWordFixDialog(
                  context: context,
                  appState: widget.appState,
                  languageId: rec.languageId,
                  dialectId: rec.dialectId,
                  vocabId: rec.wordId,
                  wordText: widget.vocabText ?? rec.text,
                  translationText: widget.translationText ?? '',
                  onSingleWordCorrection: widget.onSingleWordCorrection,
                ),
              ),
            ],
          ),
          if (_feedbackNotice != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _feedbackNotice!,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.emeraldDark,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact inline rating & "Suggest Correction / Re-record" action strip
/// designed to sit right next to play buttons in Dictionary, Lessons & Review.
class InlineVoiceRatingStrip extends StatefulWidget {
  final AppState appState;
  final String vocabId;
  final String wordText;
  final String translationText;
  final VoidCallback? onJumpToRecord;

  const InlineVoiceRatingStrip({
    super.key,
    required this.appState,
    required this.vocabId,
    required this.wordText,
    required this.translationText,
    this.onJumpToRecord,
  });

  @override
  State<InlineVoiceRatingStrip> createState() => _InlineVoiceRatingStripState();
}

class _InlineVoiceRatingStripState extends State<InlineVoiceRatingStrip> {
  String? _vote;

  Future<void> _voteBinary(bool isUp) async {
    widget.appState.hapticLight();
    await widget.appState.communityCatalog.recordBinaryFeedback(
      entryId: '${widget.appState.activeLanguageId}_${widget.vocabId}',
      targetType: 'voice',
      languageId: widget.appState.activeLanguageId,
      dialectId: widget.appState.activeDialect.dialectId,
      vocabId: widget.vocabId,
      isUpvote: isUp,
    );
    if (!mounted) return;
    setState(() => _vote = isUp ? 'up' : 'down');
    if (!isUp) {
      await showCommunityThumbsDownSheet(
        context: context,
        appState: widget.appState,
        entryId: '${widget.appState.activeLanguageId}_${widget.vocabId}',
        languageId: widget.appState.activeLanguageId,
        dialectId: widget.appState.activeDialect.dialectId,
        vocabId: widget.vocabId,
        wordText: widget.wordText,
        translationText: widget.translationText,
        onOpenBatchContribution: widget.onJumpToRecord,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Good pronunciation',
          visualDensity: VisualDensity.compact,
          iconSize: 17,
          icon: Icon(
            _vote == 'up' ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
            color: _vote == 'up' ? AppColors.emerald : null,
          ),
          onPressed: () => _voteBinary(true),
        ),
        IconButton(
          tooltip: 'Needs improvement',
          visualDensity: VisualDensity.compact,
          iconSize: 17,
          icon: Icon(
            _vote == 'down'
                ? Icons.thumb_down_rounded
                : Icons.thumb_down_outlined,
            color: _vote == 'down' ? AppColors.coral : null,
          ),
          onPressed: () => _voteBinary(false),
        ),
        IconButton(
          tooltip: 'Suggest Correction / Re-record',
          visualDensity: VisualDensity.compact,
          iconSize: 17,
          icon: const Icon(Icons.edit_note_rounded),
          onPressed: () => _showSingleWordFixDialog(
            context: context,
            appState: widget.appState,
            languageId: widget.appState.activeLanguageId,
            dialectId: widget.appState.activeDialect.dialectId,
            vocabId: widget.vocabId,
            wordText: widget.wordText,
            translationText: widget.translationText,
          ),
        ),
      ],
    );
  }
}

/// Actionable bottom sheet shown when a learner taps 👎 Needs Improvement (v4.0.0 Section 4.2).
/// Offers 4 clear low-friction choices:
///   1. Fix just this word
///   2. Help with a 20-word batch
///   3. Report an issue with a brief reason
///   4. Skip & move forward
Future<void> showCommunityThumbsDownSheet({
  required BuildContext context,
  required AppState appState,
  required String entryId,
  required String languageId,
  required String dialectId,
  required String vocabId,
  required String wordText,
  String translationText = '',
  VoidCallback? onSkipAndAdvance,
  VoidCallback? onOpenBatchContribution,
  Future<void> Function(
    String correctedTranslation,
    String phoneticHint,
  )? onSingleWordCorrection,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const MascotAvatar(
                    character: CharacterType.parrot,
                    mood: MascotMood.encouraging,
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Needs Improvement',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          'Would you like to contribute the correct pronunciation or word translation?',
                          style: Theme.of(sheetCtx)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Option 1: Fix just this word
              ListTile(
                key: const ValueKey('thumbs_down_fix_word'),
                leading: const CircleAvatar(
                  backgroundColor: Color(0x1F10B981),
                  child: Icon(Icons.edit_note_rounded, color: AppColors.emerald),
                ),
                title: const Text(
                  'Fix just this word',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  'Submit a quick translation or phonetic correction for "$wordText".',
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await _showSingleWordFixDialog(
                    context: context,
                    appState: appState,
                    languageId: languageId,
                    dialectId: dialectId,
                    vocabId: vocabId,
                    wordText: wordText,
                    translationText: translationText,
                    onSingleWordCorrection: onSingleWordCorrection,
                  );
                },
              ),
              // Option 2: Help with a 20-word batch
              ListTile(
                key: const ValueKey('thumbs_down_batch_20'),
                leading: const CircleAvatar(
                  backgroundColor: Color(0x1F0EA5E9),
                  child: Icon(Icons.mic_rounded, color: AppColors.sky),
                ),
                title: const Text(
                  'Help with a 20-word batch',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Open Train Voice / Course Builder for this language.',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  onOpenBatchContribution?.call();
                },
              ),
              // Option 3: Report an issue / leave a brief reason
              ListTile(
                key: const ValueKey('thumbs_down_report_issue'),
                leading: const CircleAvatar(
                  backgroundColor: Color(0x1FF59E0B),
                  child: Icon(Icons.flag_rounded, color: AppColors.goldDark),
                ),
                title: const Text(
                  'Report an issue',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Flag wrong dialect, unclear audio, or wrong meaning.',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await _showIssueReasonDialog(
                    context: context,
                    appState: appState,
                    entryId: entryId,
                  );
                },
              ),
              // Option 4: Skip & move forward
              ListTile(
                key: const ValueKey('thumbs_down_skip_forward'),
                leading: const CircleAvatar(
                  backgroundColor: Color(0x1F64748B),
                  child: Icon(Icons.skip_next_rounded),
                ),
                title: const Text(
                  'Skip & move forward',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Feedback recorded — continue immediately.',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  onSkipAndAdvance?.call();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _showSingleWordFixDialog({
  required BuildContext context,
  required AppState appState,
  required String languageId,
  required String dialectId,
  required String vocabId,
  required String wordText,
  required String translationText,
  Future<void> Function(String correctedTranslation, String phoneticHint)?
      onSingleWordCorrection,
}) async {
  final transCtrl = TextEditingController(text: wordText);
  final phoneticCtrl = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Fix Just This Word'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (translationText.isNotEmpty)
            Text(
              'Meaning: $translationText',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: transCtrl,
            decoration: const InputDecoration(
              labelText: 'Corrected word / translation',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: phoneticCtrl,
            decoration: const InputDecoration(
              labelText: 'Optional phonetic pronunciation hint',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            final fixed = transCtrl.text.trim();
            final hint = phoneticCtrl.text.trim();
            if (fixed.isEmpty) return;
            await appState.communityCatalog.queueSingleWordCorrection(
              languageId: languageId,
              dialectId: dialectId,
              vocabId: vocabId,
              correctedText: fixed,
              phoneticHint: hint,
            );
            if (onSingleWordCorrection != null) {
              await onSingleWordCorrection(fixed, hint);
            }
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
          child: const Text('Submit Fix'),
        ),
      ],
    ),
  );
  transCtrl.dispose();
  phoneticCtrl.dispose();
}

Future<void> _showIssueReasonDialog({
  required BuildContext context,
  required AppState appState,
  required String entryId,
}) async {
  PronunciationErrorReason selected =
      PronunciationErrorReason.incorrectPronunciation;
  final noteCtrl = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setStateDialog) => AlertDialog(
        title: const Text('Report Issue'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<PronunciationErrorReason>(
              initialValue: selected,
              items: PronunciationErrorReason.values
                  .map(
                    (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setStateDialog(() => selected = v);
              },
              decoration: const InputDecoration(
                labelText: 'Reason',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Optional brief note',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await appState.communityCatalog.reportRecording(
                recordingId: entryId,
                reason: selected,
                notes: noteCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Send Report'),
          ),
        ],
      ),
    ),
  );
  noteCtrl.dispose();
}
