import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/language_models.dart';
import '../services/native_recording_store.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';

/// Native-Speaker Pronunciation Recording & Community Review Studio for LILON.
///
/// Two tabs:
///  1. Contribute: Select language & dialect, view verified prompt, record,
///     replay, confirm explicit consent & open license (CC0-1.0 / CC-BY-4.0),
///     and submit into PENDING_REVIEW (never published automatically!).
///  2. Review Queue: Listen to pending recordings, verify transcript,
///     pronunciation & dialect consistency, and Approve or Reject.
class ContributorStudioScreen extends StatefulWidget {
  final AppState appState;
  final NativeRecordingStore? storeOverride;

  const ContributorStudioScreen({
    super.key,
    required this.appState,
    this.storeOverride,
  });

  @override
  State<ContributorStudioScreen> createState() =>
      _ContributorStudioScreenState();
}

class _ContributorStudioScreenState extends State<ContributorStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final NativeRecordingStore _store;

  late String _selectedLangId;
  late String _selectedDialectId;
  final TextEditingController _wordTextCtrl = TextEditingController();
  final TextEditingController _translationCtrl = TextEditingController();
  final TextEditingController _aliasCtrl = TextEditingController();

  String _selectedLicense = 'CC-BY-4.0';
  bool _consentChecked = false;
  bool _recording = false;
  String? _recordedPath;
  String? _statusMsg;

  List<NativeRecordingSubmission> _submissions = [];

  AppState get appState => widget.appState;

  List<LanguageCourseSpec> get _nepalCourses =>
      LilonLanguageCatalog.courses.where((c) => c.isNepalLanguage).toList();

  LanguageCourseSpec get _course => LilonLanguageCatalog.byId(_selectedLangId);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _store = widget.storeOverride ?? NativeRecordingStore();
    _selectedLangId = appState.activeCourse.isNepalLanguage
        ? appState.activeLanguageId
        : 'ne';
    _selectedDialectId = _course.dialects.first.dialectId;
    _prefillFromActiveVocab();
    _loadSubmissions();
  }

  void _prefillFromActiveVocab() {
    if (appState.activeLanguageId == _selectedLangId &&
        appState.curriculum.allVocab.isNotEmpty) {
      final first = appState.curriculum.allVocab.first;
      _wordTextCtrl.text = first.spanish;
      _translationCtrl.text = first.english;
    } else if (_wordTextCtrl.text.isEmpty) {
      _wordTextCtrl.text = 'नमस्ते';
      _translationCtrl.text = 'Hello / Respectful greeting';
    }
  }

  Future<void> _loadSubmissions() async {
    final all = await _store.loadAll();
    if (mounted) {
      setState(() => _submissions = all);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _wordTextCtrl.dispose();
    _translationCtrl.dispose();
    _aliasCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleRecord() async {
    appState.hapticMedium();
    if (_recording) {
      final path = await appState.audio.stopComparisonRecording();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _recordedPath = path;
        _statusMsg = path != null
            ? 'Recording captured! Tap Replay to verify clarity before submitting.'
            : 'Recording failed. Please try again.';
      });
    } else {
      final ok = await appState.audio.startComparisonRecording();
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _statusMsg = 'Microphone permission is required to record audio.';
        });
        return;
      }
      setState(() {
        _recording = true;
        _statusMsg = 'Recording native pronunciation... Tap Stop when done.';
      });
    }
  }

  Future<void> _replayRecording(String? path) async {
    if (path == null || path.isEmpty) return;
    appState.hapticLight();
    try {
      await appState.audio.playbackEngine.playLocalFile(path, speed: 1.0);
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Playback error: $e');
      }
    }
  }

  Future<void> _submit() async {
    if (_recordedPath == null || _wordTextCtrl.text.trim().isEmpty) {
      setState(() {
        _statusMsg = 'Please enter the prompt text and record audio first.';
      });
      return;
    }
    if (!_consentChecked) {
      setState(() {
        _statusMsg = 'Please confirm explicit speaker consent & license first.';
      });
      return;
    }

    try {
      await _store.submitRecording(
        languageId: _selectedLangId,
        dialectId: _selectedDialectId,
        wordId: 'contrib_${DateTime.now().millisecondsSinceEpoch}',
        text: _wordTextCtrl.text.trim(),
        translation: _translationCtrl.text.trim(),
        tempAudioPath: _recordedPath!,
        contributorAlias: _aliasCtrl.text,
        license: _selectedLicense,
        consentConfirmed: _consentChecked,
      );
      await _loadSubmissions();
      if (!mounted) return;
      setState(() {
        _recordedPath = null;
        _consentChecked = false;
        _statusMsg =
            'Submitted to PENDING_REVIEW queue! A community reviewer must approve before publishing.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Submission error: $e');
      }
    }
  }

  Future<void> _review(
    NativeRecordingSubmission sub,
    RecordingReviewStatus decision,
  ) async {
    appState.hapticLight();
    await _store.reviewSubmission(
      submissionId: sub.submissionId,
      decision: decision,
      reviewerNotes: decision == RecordingReviewStatus.approved
          ? 'Reviewed for transcript, pronunciation & dialect consistency.'
          : 'Needs clearer recording or dialect correction.',
    );
    await _loadSubmissions();
  }

  @override
  Widget build(BuildContext context) {
    final dialects = _course.dialects;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Native Recording Studio'),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(icon: Icon(Icons.mic_rounded), text: 'Contribute'),
            Tab(
              icon: const Icon(Icons.fact_check_rounded),
              text: 'Review (${_submissions.length})',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          // TAB 1: CONTRIBUTE NATIVE RECORDING
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: AppColors.emerald.withValues(alpha: 0.10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const MascotAvatar(
                        character: CharacterType.parrot,
                        mood: MascotMood.listening,
                        size: 52,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Help preserve Nepal\'s languages! Record authentic native pronunciations for any of LILON\'s 20 languages. Submissions always enter PENDING_REVIEW and require explicit consent.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 12.5, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _selectedLangId,
                decoration: const InputDecoration(
                  labelText: 'Language (20 Nepal Languages)',
                ),
                items: _nepalCourses
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.languageId,
                        child: Text('${c.name} (${c.nativeName})'),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _selectedLangId = val;
                    _selectedDialectId =
                        LilonLanguageCatalog.byId(val).dialects.first.dialectId;
                  });
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: dialects.any((d) => d.dialectId == _selectedDialectId)
                    ? _selectedDialectId
                    : dialects.first.dialectId,
                decoration: const InputDecoration(
                  labelText: 'Dialect / Variety (Never Mixed)',
                ),
                items: dialects
                    .map(
                      (d) => DropdownMenuItem(
                        value: d.dialectId,
                        child: Text('${d.name} (${d.nativeName})'),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedDialectId = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _wordTextCtrl,
                decoration: const InputDecoration(
                  labelText: 'Verified Word or Sentence Text',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _translationCtrl,
                decoration: const InputDecoration(
                  labelText: 'English / Nepali Meaning',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _aliasCtrl,
                decoration: const InputDecoration(
                  labelText: 'Contributor Name / Alias (Optional)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TactileButton(
                      key: const ValueKey('studio_record_btn'),
                      color: _recording ? AppColors.coral : AppColors.emerald,
                      onPressed: _toggleRecord,
                      child: Text(
                        _recording ? 'STOP RECORDING' : 'RECORD VOICE',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    key: const ValueKey('studio_replay_btn'),
                    onPressed: _recordedPath != null
                        ? () => _replayRecording(_recordedPath)
                        : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Replay'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedLicense,
                decoration: const InputDecoration(
                  labelText: 'Contribution License',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'CC-BY-4.0',
                    child: Text('CC-BY-4.0 (Attribution Required)'),
                  ),
                  DropdownMenuItem(
                    value: 'CC0-1.0',
                    child: Text('CC0-1.0 (Public Domain)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _selectedLicense = val);
                },
              ),
              CheckboxListTile(
                key: const ValueKey('studio_consent_checkbox'),
                contentPadding: EdgeInsets.zero,
                value: _consentChecked,
                onChanged: (v) => setState(() => _consentChecked = v ?? false),
                title: const Text(
                  'I am the speaker and give explicit consent for noncommercial educational use in LILON under the selected license (no unauthorized voice cloning).',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              if (_statusMsg != null) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _statusMsg!,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.skyDark,
                    ),
                  ),
                ),
              ],
              TactileButton(
                key: const ValueKey('studio_submit_btn'),
                color: AppColors.sky,
                onPressed: _submit,
                child: const Text('SUBMIT FOR REVIEW'),
              ),
            ],
          ),

          // TAB 2: REVIEWER WORKFLOW
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_submissions.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No native recordings submitted yet. Use the Contribute tab to record and submit pronunciations for review.',
                    textAlign: TextAlign.center,
                  ),
                )
              else ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final manifest = await _store
                          .exportApprovedManifestJson(_selectedLangId);
                      await Clipboard.setData(ClipboardData(text: manifest));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Approved recordings manifest JSON copied!',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Export Approved JSON'),
                  ),
                ),
                const SizedBox(height: 8),
                ..._submissions.map((sub) {
                  final statusColor = switch (sub.reviewStatus) {
                    RecordingReviewStatus.approved => AppColors.emerald,
                    RecordingReviewStatus.rejected => AppColors.coral,
                    RecordingReviewStatus.pendingReview => AppColors.goldDark,
                  };
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${sub.text} — ${sub.translation}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Chip(
                                label: Text(
                                  sub.reviewStatus.wireValue,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '${sub.languageId} • ${sub.dialectId} • ${sub.license} • by ${sub.contributorAlias}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontSize: 11.5),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _replayRecording(sub.audioPath),
                                icon: const Icon(Icons.volume_up_rounded,
                                    size: 18),
                                label: const Text('Listen'),
                              ),
                              FilledButton.icon(
                                key: ValueKey('approve_${sub.submissionId}'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.emerald,
                                ),
                                onPressed: () => _review(
                                  sub,
                                  RecordingReviewStatus.approved,
                                ),
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('Approve'),
                              ),
                              OutlinedButton.icon(
                                key: ValueKey('reject_${sub.submissionId}'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.coral,
                                ),
                                onPressed: () => _review(
                                  sub,
                                  RecordingReviewStatus.rejected,
                                ),
                                icon: const Icon(Icons.close_rounded, size: 18),
                                label: const Text('Reject'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
