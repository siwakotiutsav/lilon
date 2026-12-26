import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../models/language_models.dart';
import '../services/community_course_builder_service.dart';
import '../services/community_submission_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/community_attribution_bar.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';

enum _BuilderStage {
  selectLanguage,
  buildCards,
  submitted,
}

/// Community Course & Language Builder Screen (v4.0.0 Section 2).
///
/// Lets contributors bootstrap new playable languages from LILON's verified
/// English/Nepali lesson skeleton in strict canonical order (no randomization),
/// strictly locking out the 6 already-complete courses.
class CommunityCourseBuilderScreen extends StatefulWidget {
  final AppState appState;
  final CommunityCourseBuilderService? builderServiceOverride;
  final String? initialLanguageId;

  const CommunityCourseBuilderScreen({
    super.key,
    required this.appState,
    this.builderServiceOverride,
    this.initialLanguageId,
  });

  @override
  State<CommunityCourseBuilderScreen> createState() =>
      _CommunityCourseBuilderScreenState();
}

class _CommunityCourseBuilderScreenState
    extends State<CommunityCourseBuilderScreen> {
  late final CommunityCourseBuilderService _builder;

  _BuilderStage _stage = _BuilderStage.selectLanguage;
  bool _addNewLanguageMode = false;
  String _selectedComingSoonId = 'bhojpuri';
  String _sourceLang = 'en'; // 'en' or 'ne' (both always displayed side by side!)

  // Custom new language fields
  final TextEditingController _customNameCtrl = TextEditingController();
  final TextEditingController _customNativeCtrl = TextEditingController();
  final TextEditingController _customDialectCtrl = TextEditingController();
  final TextEditingController _customIsoCtrl = TextEditingController();
  final TextEditingController _customRegionCtrl =
      TextEditingController(text: 'Nepal');

  // Card inputs
  final TextEditingController _translationCtrl = TextEditingController();
  final TextEditingController _phoneticCtrl = TextEditingController();

  CustomLanguageSpec? _activeTarget;
  List<CanonicalSkeletonWord> _skeleton = [];
  final Map<String, CommunityWordContribution> _contributionsByVocabId = {};
  int _currentIdx = 0;

  bool _recording = false;
  String? _capturedAudioPath;
  AudioValidationReport? _capturedValidation;
  String? _statusMsg;

  // 5-part explicit zero-AI-training consent
  bool _cPlayback = false;
  bool _cPacks = false;
  bool _cOffline = false;
  bool _cNoAi = false;
  bool _cNonRetractable = false;

  CommunityCourseBuildResult? _lastResult;

  AppState get appState => widget.appState;

  List<LanguageCourseSpec> get _comingSoonCourses =>
      CommunityCourseBuilderService.eligibleComingSoonCourses();

  CanonicalSkeletonWord? get _currentWord =>
      _skeleton.isEmpty ? null : _skeleton[_currentIdx.clamp(0, _skeleton.length - 1)];

  int get _completedCount =>
      _contributionsByVocabId.values.where((e) => e.hasTranslation).length;

  int get _batchTarget => ContributionPriorityEngine.minimumBatchSize(
        remainingUncoveredPrompts: _skeleton.length,
      );

  ContributorConsent get _consent => ContributorConsent(
        publicPlayback: _cPlayback,
        packRedistribution: _cPacks,
        offlineDownload: _cOffline,
        noAiTrainingAcknowledged: _cNoAi,
        offlineCopyDisclosureAcknowledged: _cNonRetractable,
      );

  @override
  void initState() {
    super.initState();
    _builder =
        widget.builderServiceOverride ?? CommunityCourseBuilderService();
    final eligible = _comingSoonCourses;
    if (widget.initialLanguageId != null &&
        eligible.any((c) => c.languageId == widget.initialLanguageId)) {
      _selectedComingSoonId = widget.initialLanguageId!;
    } else if (eligible.isNotEmpty) {
      _selectedComingSoonId = eligible.first.languageId;
    }
  }

  @override
  void dispose() {
    _customNameCtrl.dispose();
    _customNativeCtrl.dispose();
    _customDialectCtrl.dispose();
    _customIsoCtrl.dispose();
    _customRegionCtrl.dispose();
    _translationCtrl.dispose();
    _phoneticCtrl.dispose();
    super.dispose();
  }

  Future<void> _startBuilding() async {
    CustomLanguageSpec target;
    if (_addNewLanguageMode) {
      final name = _customNameCtrl.text.trim();
      final dialect = _customDialectCtrl.text.trim();
      final iso = _customIsoCtrl.text.trim().toLowerCase();
      if (name.length < 2 || dialect.length < 2) {
        setState(() {
          _statusMsg = 'Please enter both the language name and dialect/variety.';
        });
        return;
      }
      final langId = CommunityCourseBuilderService.slugify(name);
      final dialectId = '${langId}_${CommunityCourseBuilderService.slugify(dialect)}';
      try {
        CommunityCourseBuilderService.assertCourseEditable(
          languageId: langId,
          dialectId: dialectId,
          name: name,
          iso6393: iso,
        );
      } catch (e) {
        setState(() => _statusMsg = e.toString());
        return;
      }
      target = CustomLanguageSpec(
        languageId: langId,
        name: name,
        nativeName: _customNativeCtrl.text.trim().isNotEmpty
            ? _customNativeCtrl.text.trim()
            : name,
        dialectId: dialectId,
        dialectName: dialect,
        iso6393: iso,
        region: _customRegionCtrl.text.trim().isNotEmpty
            ? _customRegionCtrl.text.trim()
            : 'Nepal',
      );
    } else {
      final course = LilonLanguageCatalog.byId(_selectedComingSoonId);
      final dialect = course.dialects.first;
      try {
        CommunityCourseBuilderService.assertCourseEditable(
          languageId: course.languageId,
          dialectId: dialect.dialectId,
          name: course.name,
        );
      } catch (e) {
        setState(() => _statusMsg = e.toString());
        return;
      }
      target = CustomLanguageSpec(
        languageId: course.languageId,
        name: course.name,
        nativeName: course.nativeName,
        dialectId: dialect.dialectId,
        dialectName: dialect.name,
        region: 'Nepal',
      );
    }

    final skeleton = await _builder.loadCanonicalDualLanguageSkeleton();
    final draft = await _builder.loadDraft(target.languageId, target.dialectId);
    _contributionsByVocabId.clear();
    if (draft != null) {
      for (final e in draft.entries) {
        _contributionsByVocabId[e.vocabId] = e;
      }
    }

    if (!mounted) return;
    setState(() {
      _activeTarget = target;
      _skeleton = skeleton;
      _currentIdx = 0;
      _statusMsg = null;
      _stage = _BuilderStage.buildCards;
    });
    _hydrateCardFields();
  }

  void _hydrateCardFields() {
    final w = _currentWord;
    if (w == null) return;
    final existing = _contributionsByVocabId[w.vocabId];
    _translationCtrl.text = existing?.translatedText ?? '';
    _phoneticCtrl.text = existing?.phoneticHint ?? '';
    _capturedAudioPath = existing?.localAudioPath;
    _capturedValidation = null;
  }

  Future<void> _persistDraft() async {
    final target = _activeTarget;
    if (target == null) return;
    final session = await appState.communitySubmissions.loadSession();
    await _builder.saveDraft(
      CommunityCourseDraft(
        targetLanguage: target,
        sourceLanguageCode: _sourceLang,
        contributorId: session?.contributorId ?? 'local_builder',
        entries: _contributionsByVocabId.values.toList(),
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      final path = await appState.audio.stopComparisonRecording();
      if (!mounted) return;
      if (path == null || path.isEmpty) {
        setState(() {
          _recording = false;
          _statusMsg = 'No audio captured. Try recording again.';
        });
        return;
      }
      final report = await appState.communitySubmissions.validateWavFile(path);
      if (!mounted) return;
      setState(() {
        _recording = false;
        _capturedAudioPath = report.isValid ? path : null;
        _capturedValidation = report;
        _statusMsg = report.isValid
            ? 'Voice captured (${report.durationSec.toStringAsFixed(1)}s)!'
            : report.errorMessage;
      });
    } else {
      final started = await appState.audio.startComparisonRecording();
      if (!mounted) return;
      setState(() {
        _recording = started;
        _statusMsg = started
            ? 'Recording... tap STOP when finished.'
            : 'Microphone permission required to record voice.';
      });
    }
  }

  Future<void> _listenCaptured() async {
    if (_capturedAudioPath == null) return;
    await appState.audio.playbackEngine.playLocalFile(_capturedAudioPath!);
  }

  Future<void> _acceptCurrentWord() async {
    final w = _currentWord;
    if (w == null) return;
    final translated = _translationCtrl.text.trim();
    if (translated.isEmpty) {
      setState(() {
        _statusMsg = 'Enter the translated word or tap SKIP for unknown words.';
      });
      return;
    }

    _contributionsByVocabId[w.vocabId] = CommunityWordContribution(
      vocabId: w.vocabId,
      orderIndex: w.orderIndex,
      unitId: w.unitId,
      unitTitle: w.unitTitle,
      lessonId: w.lessonId,
      lessonTitle: w.lessonTitle,
      englishSource: w.englishText,
      nepaliSource: w.nepaliText,
      translatedText: translated,
      phoneticHint: _phoneticCtrl.text.trim(),
      localAudioPath: _capturedAudioPath,
      audioSha256: _capturedValidation?.sha256Hex ?? '',
      audioDurationSec: _capturedValidation?.durationSec ?? 0.0,
      audioSizeBytes: _capturedValidation?.sizeBytes ?? 0,
      skipped: false,
    );
    await _persistDraft();

    if (!mounted) return;
    setState(() {
      _statusMsg = 'Saved "${w.englishText}" -> "$translated"';
      if (_currentIdx + 1 < _skeleton.length) {
        _currentIdx++;
      }
    });
    _hydrateCardFields();
  }

  Future<void> _skipCurrentWord() async {
    final w = _currentWord;
    if (w == null) return;
    _contributionsByVocabId[w.vocabId] = CommunityWordContribution(
      vocabId: w.vocabId,
      orderIndex: w.orderIndex,
      unitId: w.unitId,
      unitTitle: w.unitTitle,
      lessonId: w.lessonId,
      lessonTitle: w.lessonTitle,
      englishSource: w.englishText,
      nepaliSource: w.nepaliText,
      translatedText: '',
      skipped: true,
    );
    await _persistDraft();
    if (!mounted) return;
    setState(() {
      _statusMsg = 'Skipped "${w.englishText}".';
      if (_currentIdx + 1 < _skeleton.length) {
        _currentIdx++;
      }
    });
    _hydrateCardFields();
  }

  Future<void> _submitBatch() async {
    final target = _activeTarget;
    if (target == null) return;
    final savedSession = await appState.communitySubmissions.loadSession() ??
        const ContributorSession(
          contributorId: 'local_builder',
          displayId: 'LILON-Builder',
          pseudonym: 'Builder',
        );

    try {
      final result = await _builder.submitCommunityCourseBatch(
        target: target,
        contributor: savedSession,
        entries: _contributionsByVocabId.values.toList(),
        consent: _consent,
        totalSkeletonRemaining: _skeleton.length,
        catalogService: appState.communityCatalog,
        submissionService: appState.communitySubmissions,
      );
      if (!mounted) return;
      setState(() {
        _lastResult = result;
        _statusMsg = null;
        _stage = _BuilderStage.submitted;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMsg = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Community Course Builder'),
      ),
      body: SafeArea(
        child: switch (_stage) {
          _BuilderStage.selectLanguage => _buildSelectLanguageStage(context),
          _BuilderStage.buildCards => _buildCardsStage(context),
          _BuilderStage.submitted => _buildSubmittedStage(context),
        },
      ),
    );
  }

  Widget _buildSelectLanguageStage(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        const CommunityCourseDisclaimerBanner(
          customMessage:
              'Build new community languages using LILON\'s canonical English/Nepali skeleton. The 6 complete courses (Spanish, Nepali, Nepal Bhasa, Tamang, Maithili, Tharu) are strictly locked.',
        ),
        const SizedBox(height: 14),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              label: Text('Coming Soon Language'),
              icon: Icon(Icons.list_alt_rounded),
            ),
            ButtonSegment(
              value: true,
              label: Text('Add New Language'),
              icon: Icon(Icons.add_circle_outline_rounded),
            ),
          ],
          selected: {_addNewLanguageMode},
          onSelectionChanged: (sel) =>
              setState(() => _addNewLanguageMode = sel.first),
        ),
        const SizedBox(height: 14),

        if (!_addNewLanguageMode) ...[
          DropdownButtonFormField<String>(
            key: const ValueKey('builder_coming_soon_dropdown'),
            initialValue: _selectedComingSoonId,
            decoration: const InputDecoration(
              labelText: 'Select an unbuilt Coming Soon language',
              border: OutlineInputBorder(),
            ),
            items: _comingSoonCourses
                .map(
                  (c) => DropdownMenuItem(
                    value: c.languageId,
                    child: Text('${c.name} (${c.nativeName})'),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedComingSoonId = v);
            },
          ),
        ] else ...[
          TextField(
            key: const ValueKey('builder_custom_name'),
            controller: _customNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Language Name (e.g., Kulung, Hayu)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _customNativeCtrl,
            decoration: const InputDecoration(
              labelText: 'Native Script / Name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('builder_custom_dialect'),
            controller: _customDialectCtrl,
            decoration: const InputDecoration(
              labelText: 'Dialect / Variety (Required)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customIsoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ISO 639-3 (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _customRegionCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Region',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 16),
        Text(
          'Primary Source Prompt Language (both English & Nepali always shown)',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'en', label: Text('English + नेपाली')),
            ButtonSegment(value: 'ne', label: Text('नेपाली + English')),
          ],
          selected: {_sourceLang},
          onSelectionChanged: (sel) => setState(() => _sourceLang = sel.first),
        ),

        if (_statusMsg != null) ...[
          const SizedBox(height: 12),
          Text(
            _statusMsg!,
            style: const TextStyle(
              color: AppColors.coral,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],

        const SizedBox(height: 20),
        TactileButton(
          key: const ValueKey('builder_start_btn'),
          color: AppColors.purple,
          onPressed: _startBuilding,
          child: const Text('Start Building Course'),
        ),
      ],
    );
  }

  Widget _buildCardsStage(BuildContext context) {
    final word = _currentWord;
    final target = _activeTarget!;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${target.name} (${target.dialectName})',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ),
            Chip(
              label: Text(
                '$_completedCount / $_batchTarget',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: _batchTarget <= 0
              ? 0
              : (_completedCount / _batchTarget).clamp(0.0, 1.0),
          minHeight: 8,
          borderRadius: BorderRadius.circular(6),
        ),
        if (_completedCount >= _batchTarget && _completedCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            ContributionPriorityEngine.batchReadyHelperText(
              acceptedCount: _completedCount,
              requiredMin: _batchTarget,
            ),
            key: const ValueKey('builder_flexible_submit_hint'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.emeraldDark,
            ),
          ),
        ],
        const SizedBox(height: 12),

        if (word != null)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: AppColors.purple.withValues(alpha: 0.4),
                width: 1.8,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Word ${_currentIdx + 1} of ${_skeleton.length} • ${word.unitTitle} (${word.vocabId})',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.purpleDark,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Side-by-side English and Nepali prompt cards (strictly canonical order!)
                  Row(
                    children: [
                      Expanded(
                        child: _SourceWordBox(
                          label: _sourceLang == 'en' ? 'ENGLISH (PRIMARY)' : 'ENGLISH',
                          word: word.englishText,
                          highlighted: _sourceLang == 'en',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _SourceWordBox(
                          label: _sourceLang == 'ne' ? 'नेपाली (PRIMARY)' : 'नेपाली',
                          word: word.nepaliText,
                          sub: word.nepaliPhonetic,
                          highlighted: _sourceLang == 'ne',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const ValueKey('builder_translation_input'),
                    controller: _translationCtrl,
                    decoration: InputDecoration(
                      labelText: '${target.name} Translation',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('builder_phonetic_input'),
                    controller: _phoneticCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Optional Phonetic / Reading Hint',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              _recording ? AppColors.coral : AppColors.emerald,
                        ),
                        onPressed: _toggleRecord,
                        icon: Icon(
                          _recording ? Icons.stop_rounded : Icons.mic_rounded,
                        ),
                        label: Text(_recording ? 'STOP' : 'RECORD'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            _capturedAudioPath != null ? _listenCaptured : null,
                        icon: const Icon(Icons.volume_up_rounded),
                        label: const Text('LISTEN'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _capturedAudioPath != null
                            ? () => setState(() => _capturedAudioPath = null)
                            : null,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('RERECORD'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey('builder_skip_word_btn'),
                          onPressed: _skipCurrentWord,
                          child: const Text('SKIP'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          key: const ValueKey('builder_accept_word_btn'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.purple,
                          ),
                          onPressed: _acceptCurrentWord,
                          child: const Text('ACCEPT & NEXT'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

        if (_statusMsg != null) ...[
          const SizedBox(height: 10),
          Text(
            _statusMsg!,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
          ),
        ],

        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Explicit Contributor Consent (Required before Submit)',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _cPlayback,
                  onChanged: (v) => setState(() => _cPlayback = v ?? false),
                  title: const Text('Allow public playback & lesson display'),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _cPacks,
                  onChanged: (v) => setState(() => _cPacks = v ?? false),
                  title: const Text('Allow CC-BY-4.0 community pack distribution'),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _cOffline,
                  onChanged: (v) => setState(() => _cOffline = v ?? false),
                  title: const Text('Allow offline learner downloads'),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _cNoAi,
                  onChanged: (v) => setState(() => _cNoAi = v ?? false),
                  title: const Text(
                    'Confirm authentic human contribution (zero AI voice training)',
                  ),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _cNonRetractable,
                  onChanged: (v) =>
                      setState(() => _cNonRetractable = v ?? false),
                  title: const Text(
                    'Understand previously downloaded offline copies remain on devices',
                  ),
                ),
                const SizedBox(height: 8),
                TactileButton(
                  key: const ValueKey('builder_submit_batch_btn'),
                  color: AppColors.emerald,
                  onPressed: (_completedCount >= _batchTarget && _consent.isComplete)
                      ? _submitBatch
                      : null,
                  child: Text(
                    _completedCount >= _batchTarget
                        ? 'Submit All $_completedCount Words'
                        : 'Submit Batch ($_completedCount / $_batchTarget)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmittedStage(BuildContext context) {
    final res = _lastResult;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const MascotAvatar(
            character: CharacterType.adultFemale,
            mood: MascotMood.celebrating,
            size: 110,
          ),
          const SizedBox(height: 16),
          const Text(
            'Community Course Batch Saved!',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22),
          ),
          const SizedBox(height: 8),
          if (res != null)
            Text(
              'Saved ${res.translatedWordCount} words (${res.voicedWordCount} voiced) with origin="${res.origin}" and status="${res.status}".',
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 12),
          const CommunityCourseDisclaimerBanner(),
          const SizedBox(height: 20),
          TactileButton(
            color: AppColors.emerald,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class _SourceWordBox extends StatelessWidget {
  final String label;
  final String word;
  final String sub;
  final bool highlighted;

  const _SourceWordBox({
    required this.label,
    required this.word,
    this.sub = '',
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.sky.withValues(alpha: 0.12)
            : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted
              ? AppColors.sky
              : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: highlighted ? AppColors.skyDark : null,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            word,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          if (sub.isNotEmpty)
            Text(
              sub,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 11),
            ),
        ],
      ),
    );
  }
}
