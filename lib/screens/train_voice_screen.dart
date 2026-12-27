import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../models/language_models.dart';
import '../services/community_catalog_service.dart';
import '../services/community_submission_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/train_voice_vad.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';
import 'community_course_builder_screen.dart';
import 'community_welcome_screen.dart';
import 'contributor_studio_screen.dart';

enum _TrainVoiceStage {
  welcome,
  identify,
  record,
  batchComplete,
}

/// Dedicated main-tab "Train Voice" experience (Sections 6–15, 20–22).
///
/// Flow:
///  1. Welcome ("Help LILON Speak Your Language" -> Start Contributing / Learn More)
///  2. Contributor Identification (Name -> `LILON-Name` display ID, private Email,
///     Language with real verified lessons, Dialect)
///  3. Recording Screen (1 verified lesson word at a time: RECORD / STOP / LISTEN /
///     RERECORD / ACCEPT / SKIP, 1 / 20 .. 20 / 20 batch progress, Submit 20 Recordings)
///  4. Completion Screen ("Thank you for helping LILON!" -> "Would you like to record 20 more?"
///     -> Yes, 20 More / Finish for Now)
class TrainVoiceScreen extends StatefulWidget {
  final AppState appState;
  final CommunityCatalogService? catalogOverride;
  final CommunitySubmissionService? submissionOverride;
  final List<CommunityPromptItem>? promptsOverride;
  final String? initialBackendUrlOverride;

  const TrainVoiceScreen({
    super.key,
    required this.appState,
    this.catalogOverride,
    this.submissionOverride,
    this.promptsOverride,
    this.initialBackendUrlOverride,
  });

  @override
  State<TrainVoiceScreen> createState() => _TrainVoiceScreenState();
}

class _TrainVoiceScreenState extends State<TrainVoiceScreen> {
  late final CommunityCatalogService _catalog;
  late final CommunitySubmissionService _submission;

  _TrainVoiceStage _stage = _TrainVoiceStage.welcome;
  ContributorSession? _session;

  // Contributor form controllers (Section 8)
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _pseudonymCtrl = TextEditingController();
  final TextEditingController _serverUrlCtrl = TextEditingController();
  String _selectedLangId = 'ne';
  String _selectedDialectId = 'ne-NP';
  String _selectedCategory = 'All';
  String _preferredMascotId = CharacterType.parrot.id;
  VoiceCategory _voiceCategory = VoiceCategory.other;
  int _liveBatchCount = 0;

  // Lesson vocabulary recording queue (Sections 9–14)
  List<CommunityPromptItem> _allVerifiedPrompts = [];
  List<CommunityPromptItem> _queue = [];
  List<CommunityRecordingEntry> _publishedRecordings = [];
  SavedRecordingBatch? _draftBatch;
  final Set<String> _sessionCompletedWordIds = {};
  int _currentIdx = 0;

  // Single-word recorder state (Section 11) + Koshira-style VAD auto-stop
  bool _recording = false;
  bool _autoStopOnSilence = true;
  bool _stoppingInProgress = false;
  Timer? _vadPollTimer;
  final TrainVoiceAutoStopController _vadController =
      TrainVoiceAutoStopController();
  bool _listening = false;
  bool _serverBusy = false;
  String? _serverHealthMessage;
  String? _capturedTempPath;
  AudioValidationReport? _capturedValidation;
  String? _statusMsg;

  // Explicit consent checkboxes (Section 22)
  bool _consentPlayback = false;
  bool _consentPacks = false;
  bool _consentOffline = false;
  bool _consentNoAi = false;
  bool _consentNonRetractable = false;

  // Last submitted batch metrics for Completion screen (Sections 13 & 21)
  int _lastSubmittedCount = 0;

  AppState get appState => widget.appState;

  /// ONLY languages with real, verified, loadable lesson vocabulary (Section 9).
  List<LanguageCourseSpec> get _recordableCourses =>
      LilonLanguageCatalog.courses.where((c) => c.hasInstallablePack).toList();

  LanguageCourseSpec get _selectedCourse =>
      LilonLanguageCatalog.byId(_selectedLangId);

  List<String> get _categories {
    final set = <String>{'All'};
    for (final p in _allVerifiedPrompts) {
      if (p.category.isNotEmpty) set.add(p.category);
    }
    return set.toList();
  }

  CommunityPromptItem? get _currentPrompt {
    if (_queue.isEmpty) return null;
    return _queue[_currentIdx.clamp(0, _queue.length - 1)];
  }

  DialectCoverageStats get _coverage {
    final ids = _allVerifiedPrompts.map((e) => e.wordId).toSet();
    return ContributionPriorityEngine.computeUniqueCoverage(
      verifiedWordIds: ids,
      recordings: _publishedRecordings,
      dialectId: _selectedDialectId,
    );
  }

  int get _acceptedInBatch => _draftBatch?.recordings.length ?? 0;

  int get _batchTarget {
    final remaining = _coverage.missingWordCount;
    return ContributionPriorityEngine.minimumBatchSize(
      remainingUncoveredPrompts: remaining,
    );
  }

  bool get _canSubmitBatch => ContributionPriorityEngine.isBatchReady(
        acceptedCount: _acceptedInBatch,
        remainingUncoveredPrompts: _coverage.missingWordCount,
      );

  ContributorConsent get _consent => ContributorConsent(
        publicPlayback: _consentPlayback,
        packRedistribution: _consentPacks,
        offlineDownload: _consentOffline,
        noAiTrainingAcknowledged: _consentNoAi,
        offlineCopyDisclosureAcknowledged: _consentNonRetractable,
      );

  @override
  void initState() {
    super.initState();
    _catalog = widget.catalogOverride ?? appState.communityCatalog;
    _submission = widget.submissionOverride ?? appState.communitySubmissions;
    _serverUrlCtrl.text = widget.initialBackendUrlOverride ??
        CommunitySubmissionService.defaultProductionBackendUrl;
    final defaultCourse =
        (appState.activeCourse.isNepalLanguage && appState.activeCourse.hasInstallablePack)
            ? appState.activeCourse
            : _recordableCourses.first;
    _selectedLangId = defaultCourse.languageId;
    _selectedDialectId = defaultCourse.dialects.first.dialectId;
    _restoreSavedContributor();
  }

  Future<void> _restoreSavedContributor() async {
    try {
      final saved = await _submission.loadSession();
      final history = await _submission.loadHistory();
      final liveBatches = history
          .where((h) => h.status == 'COMMUNITY_CONTRIBUTED' || h.publishedCount > 0)
          .length;
      if (!mounted) return;
      setState(() {
        _liveBatchCount = liveBatches;
        if (saved != null) {
          _session = saved;
          _nameCtrl.text = saved.pseudonym;
          _emailCtrl.text = saved.privateEmail;
          if (widget.initialBackendUrlOverride == null) {
            _serverUrlCtrl.text = saved.backendUrl.trim().isNotEmpty
                ? saved.backendUrl.trim()
                : CommunitySubmissionService.defaultProductionBackendUrl;
          }
          _preferredMascotId = saved.preferredMascotId;
          _voiceCategory = saved.voiceCategory;
          if (_recordableCourses.any((c) => c.languageId == saved.spokenLanguageId)) {
            _selectedLangId = saved.spokenLanguageId;
            _selectedDialectId = saved.spokenDialectId;
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _checkCommunityServerHealth() async {
    appState.hapticLight();
    setState(() {
      _serverBusy = true;
      _serverHealthMessage = CommunitySubmissionService.wakeUpNotice;
    });
    final res = await _submission.checkBackendHealth(
      backendUrl: _serverUrlCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _serverBusy = false;
      _serverHealthMessage = res.healthy
          ? 'Community server online (${res.repository}${res.githubPushConfigured ? " • GitHub push ready" : ""})'
          : (res.errorMessage ?? 'Community server unavailable right now.');
    });
  }

  @override
  void dispose() {
    _vadPollTimer?.cancel();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _pseudonymCtrl.dispose();
    _serverUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadVerifiedLessonPrompts() async {
    final published = await _catalog.loadLocalRecordings(_selectedLangId);
    final draft = await _submission.loadDraftBatch(
      _selectedLangId,
      _selectedDialectId,
    );
    final prompts = await _readExistingLessonVocab(
      _selectedLangId,
      _selectedDialectId,
    );

    final prioritized = ContributionPriorityEngine.prioritizePrompts(
      prompts: prompts,
      publishedRecordings: published,
      dialectId: _selectedDialectId,
      categoryFilter: _selectedCategory,
    );

    final alreadyDone = <String>{
      ..._sessionCompletedWordIds,
      ...(draft?.recordings ?? const []).map((r) => r.wordId),
    };
    final ordered = [
      ...prioritized.where((p) => !alreadyDone.contains(p.wordId)),
      ...prioritized.where((p) => alreadyDone.contains(p.wordId)),
    ];

    if (!mounted) return;
    setState(() {
      _publishedRecordings = published;
      _draftBatch = draft;
      _allVerifiedPrompts = prompts;
      _queue = ordered;
      _currentIdx = 0;
      _capturedTempPath = null;
      _capturedValidation = null;
    });
  }

  /// Reads ONLY existing lesson vocabulary & sentences (Section 10).
  /// Never invents or generates words!
  Future<List<CommunityPromptItem>> _readExistingLessonVocab(
    String langId,
    String dialectId,
  ) async {
    if (widget.promptsOverride != null) {
      return widget.promptsOverride!;
    }
    final spec = LilonLanguageCatalog.byId(langId);
    final items = <CommunityPromptItem>[];

    if (spec.isPrebundled && langId == 'es') {
      for (final v in appState.curriculum.allVocab) {
        items.add(
          CommunityPromptItem(
            wordId: v.id,
            languageId: 'es',
            dialectId: dialectId,
            category: v.cefr,
            itemType: 'vocabulary',
            text: v.spanish,
            transliteration: v.pronunciation,
            translation: v.english,
          ),
        );
      }
      return items;
    }

    final assetPath = spec.bundledPackAssetPath;
    if (assetPath == null || assetPath.isEmpty) return const [];
    try {
      final raw = await rootBundle.loadString(assetPath);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      for (final sec in (decoded['sections'] as List<dynamic>? ?? const [])) {
        for (final unit in ((sec as Map)['units'] as List<dynamic>? ?? const [])) {
          final u = unit as Map<String, dynamic>;
          final cat = (u['title'] as String?) ?? 'Core Vocabulary';
          for (final rawV in (u['vocabulary'] as List<dynamic>? ?? const [])) {
            final v = rawV as Map<String, dynamic>;
            final wid = (v['id'] as String?) ?? '';
            final txt = (v['es'] as String?) ?? (v['spanish'] as String?) ?? '';
            if (wid.isEmpty || txt.isEmpty) continue;
            items.add(
              CommunityPromptItem(
                wordId: wid,
                languageId: langId,
                dialectId: dialectId,
                category: cat,
                itemType: 'vocabulary',
                text: txt,
                transliteration: (v['phonetic'] as String?) ??
                    (v['pronunciation'] as String?) ??
                    '',
                translation:
                    (v['en'] as String?) ?? (v['english'] as String?) ?? '',
              ),
            );
            final ex = (v['example_es'] as String? ?? '').trim();
            if (ex.isNotEmpty) {
              items.add(
                CommunityPromptItem(
                  wordId: '${wid}_sentence',
                  languageId: langId,
                  dialectId: dialectId,
                  category: cat,
                  itemType: 'sentence',
                  text: ex,
                  translation: (v['example_en'] as String?) ?? '',
                ),
              );
            }
          }
        }
      }
    } catch (_) {}
    return items;
  }

  Future<void> _submitIdentificationForm() async {
    appState.hapticLight();
    final hasRemote = _serverUrlCtrl.text.trim().isNotEmpty;
    if (hasRemote) {
      setState(() {
        _serverBusy = true;
        _statusMsg = CommunitySubmissionService.wakeUpNotice;
      });
    }
    try {
      final session = await _submission.registerContributor(
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        languageId: _selectedLangId,
        dialectId: _selectedDialectId,
        displayPseudonym: _pseudonymCtrl.text,
        preferredMascotId: _preferredMascotId,
        voiceCategory: _voiceCategory,
        backendUrl: _serverUrlCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _serverBusy = false;
        _session = session;
        _statusMsg = null;
        _stage = _TrainVoiceStage.record;
      });
      await _loadVerifiedLessonPrompts();
    } catch (e) {
      if (mounted) {
        setState(() {
          _serverBusy = false;
          _statusMsg = e.toString();
        });
      }
    }
  }

  Future<void> _startRecording() async {
    appState.hapticMedium();
    _vadPollTimer?.cancel();
    _vadController.reset();
    final ok = await appState.audio.startComparisonRecording();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _statusMsg = 'Microphone permission is required to record your voice.';
      });
      return;
    }
    setState(() {
      _recording = true;
      _stoppingInProgress = false;
      _capturedTempPath = null;
      _capturedValidation = null;
      _statusMsg = _autoStopOnSilence
          ? 'Listening — speak when ready (auto-stops after ~1.7s of silence, max 11s).'
          : 'Recording... Speak clearly, then tap STOP.';
    });

    if (_autoStopOnSilence) {
      _vadController.start();
      _vadPollTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) async {
          if (!mounted || !_recording || _stoppingInProgress) return;
          final db = await appState.audio.getComparisonRecordingAmplitudeDb();
          if (!mounted || !_recording || _stoppingInProgress) return;
          final prevPhase = _vadController.phase;
          final shouldStop = _vadController.feedAmplitudeDb(db);
          if (shouldStop) {
            final reason =
                _vadController.phase == TrainVoiceVadPhase.autoStoppedMaxDuration
                    ? 'Auto-stopped at 11s safety limit.'
                    : 'Auto-stopped after silence.';
            await _stopRecording(autoStopReason: reason);
          } else if (prevPhase != _vadController.phase && mounted) {
            setState(() {
              if (_vadController.phase == TrainVoiceVadPhase.speechDetected) {
                _statusMsg =
                    'Voice detected — keep speaking (auto-stops after ~1.7s of silence).';
              } else if (_vadController.phase ==
                  TrainVoiceVadPhase.silenceAfterSpeech) {
                _statusMsg = 'Finishing clip on silence...';
              }
            });
          }
        },
      );
    }
  }

  Future<void> _stopRecording({String? autoStopReason}) async {
    if (_stoppingInProgress) return;
    _stoppingInProgress = true;
    _vadPollTimer?.cancel();
    _vadPollTimer = null;
    _vadController.reset();
    appState.hapticMedium();
    final path = await appState.audio.stopComparisonRecording();
    if (!mounted) return;
    AudioValidationReport? check;
    if (path != null && path.isNotEmpty) {
      final existingHashes = <String>{
        ..._publishedRecordings.map((r) => r.sha256),
        ...(_draftBatch?.recordings ?? const []).map((r) => r.sha256),
      }..remove('');
      check = await _submission.validateWavFile(
        path,
        existingHashes: existingHashes,
      );
    }
    if (!mounted) return;
    final prefix = autoStopReason != null ? '$autoStopReason ' : '';
    setState(() {
      _recording = false;
      _stoppingInProgress = false;
      _capturedTempPath = path;
      _capturedValidation = check;
      _statusMsg = check == null
          ? '${prefix}Recording stopped.'
          : (check.isValid
              ? '${prefix}Recorded (${check.durationSec.toStringAsFixed(2)}s). Tap LISTEN, then ACCEPT or RERECORD.'
              : '${prefix}Please record again: ${check.errorMessage}');
    });
  }

  Future<void> _listenCaptured() async {
    if (_capturedTempPath == null || _capturedTempPath!.isEmpty) return;
    appState.hapticLight();
    setState(() => _listening = true);
    try {
      await appState.audio.playbackEngine
          .playLocalFile(_capturedTempPath!, speed: 1.0);
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  void _rerecord() {
    appState.hapticLight();
    setState(() {
      _capturedTempPath = null;
      _capturedValidation = null;
      _statusMsg = 'Ready to record again. Tap RECORD when ready.';
    });
  }

  Future<void> _acceptRecording() async {
    final prompt = _currentPrompt;
    final session = _session;
    if (prompt == null || session == null || _capturedTempPath == null) return;
    final check = _capturedValidation ??
        await _submission.validateWavFile(_capturedTempPath!);
    if (!check.isValid) {
      setState(() {
        _capturedValidation = check;
        _statusMsg = 'Cannot accept: ${check.errorMessage}';
      });
      return;
    }

    final batch = await _submission.saveRecordingToDraftBatch(
      session: session,
      languageId: _selectedLangId,
      dialectId: _selectedDialectId,
      prompt: prompt,
      tempAudioPath: _capturedTempPath!,
      validation: check,
    );
    _sessionCompletedWordIds.add(prompt.wordId);
    if (!mounted) return;
    setState(() {
      _draftBatch = batch;
      _capturedTempPath = null;
      _capturedValidation = null;
      if (_currentIdx + 1 < _queue.length) _currentIdx++;
      _statusMsg = ContributionPriorityEngine.batchReadyHelperText(
        acceptedCount: batch.recordings.length,
        requiredMin: _batchTarget,
      );
    });
  }

  void _skipWord() {
    if (_queue.isEmpty) return;
    appState.hapticLight();
    setState(() {
      _currentIdx = (_currentIdx + 1) % _queue.length;
      _capturedTempPath = null;
      _capturedValidation = null;
      _statusMsg = 'Skipped to next verified word.';
    });
  }

  Future<void> _submit20Batch() async {
    final session = _session;
    final batch = _draftBatch;
    if (session == null || batch == null || !_canSubmitBatch) return;
    if (!_consent.isComplete) {
      setState(() {
        _statusMsg = 'Please check all consent & no-AI-training boxes before submitting.';
      });
      return;
    }
    if (session.backendUrl.trim().isNotEmpty) {
      setState(() {
        _serverBusy = true;
        _statusMsg = CommunitySubmissionService.wakeUpNotice;
      });
    }
    try {
      final result = await _submission.submitBatch(
        session: session,
        batch: batch,
        remainingUncoveredPrompts: _coverage.missingWordCount,
        consent: _consent,
      );
      await _catalog.mergeLocalRecordings(
        _selectedLangId,
        result.publishedEntries,
      );
      if (!mounted) return;
      setState(() {
        _serverBusy = false;
        _lastSubmittedCount = result.acceptedCount;
        _draftBatch = null;
        _statusMsg = null;
        _stage = _TrainVoiceStage.batchComplete;
      });
      await _loadVerifiedLessonPrompts();
    } catch (e) {
      if (mounted) {
        setState(() {
          _serverBusy = false;
          _statusMsg = 'Submission error: $e';
        });
      }
    }
  }

  Future<void> _record20More() async {
    appState.hapticMedium();
    setState(() {
      _stage = _TrainVoiceStage.record;
      _statusMsg = 'Loaded the next batch of words that need pronunciation!';
    });
    await _loadVerifiedLessonPrompts();
  }

  void _showLearnMoreDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('About Train Voice'),
        content: const SingleChildScrollView(
          child: Text(
            'LILON is a noncommercial hobby project preserving and teaching the languages of Nepal.\n\n'
            '• Real Human Recordings Only: Your voice is played directly as a pronunciation example for learners. We do NOT train AI voices or clone speakers.\n'
            '• Existing Lesson Words: Every recording links directly to an existing verified LILON lesson word ID.\n'
            '• Privacy First: Your display ID (e.g. LILON-Utsav) is shown for attribution or you may use a pseudonym. Your email is kept strictly private and is NEVER published to GitHub.\n'
            '• 20-Word Batches: Complete 20 words, submit, and optionally record 20 more!',
            style: TextStyle(fontSize: 13.5, height: 1.4),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return switch (_stage) {
      _TrainVoiceStage.welcome => _buildWelcome(context),
      _TrainVoiceStage.identify => _buildIdentifyForm(context),
      _TrainVoiceStage.record => _buildRecordingFlow(context),
      _TrainVoiceStage.batchComplete => _buildBatchComplete(context),
    };
  }

  // ---------------------------------------------------------------------------
  // STAGE 1: WELCOME SCREEN (Section 7)
  // ---------------------------------------------------------------------------
  Widget _buildWelcome(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.teal, AppColors.emerald],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              const MascotAvatar(
                character: CharacterType.parrot,
                mood: MascotMood.happy,
                size: 88,
              ),
              const SizedBox(height: 12),
              const Text(
                'Help LILON Speak Your Language',
                key: ValueKey('train_voice_welcome_title'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Contribute your pronunciation to help others learn the languages of Nepal.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.94),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How It Works (Human Voices — No AI Voice Training)',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                SizedBox(height: 8),
                Text(
                  '• Recordings are used directly as authentic human pronunciation examples inside LILON lessons.\n'
                  '• Voluntary, noncommercial community project.\n'
                  '• Record 20 verified lesson words per batch, review each clip, and submit!',
                  style: TextStyle(fontSize: 13, height: 1.45),
                ),
              ],
            ),
          ),
        ),
        if (_liveBatchCount > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.goldDark.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.emoji_events_rounded,
                  color: AppColors.goldDark,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Milestone: $_liveBatchCount submitted voice batch(es) are live! Thank you for helping preserve Nepal\'s languages.',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        TactileButton(
          key: const ValueKey('train_voice_start_btn'),
          color: AppColors.emerald,
          onPressed: () {
            appState.hapticLight();
            setState(() => _stage = _TrainVoiceStage.identify);
          },
          child: const Text('Start Contributing'),
        ),
        const SizedBox(height: 10),
        TactileButton(
          key: const ValueKey('open_course_builder_btn'),
          color: AppColors.purple,
          onPressed: () {
            appState.hapticLight();
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    CommunityCourseBuilderScreen(appState: appState),
              ),
            );
          },
          child: const Text('Build a New Language Course'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const ValueKey('train_voice_learn_more_btn'),
          onPressed: _showLearnMoreDialog,
          icon: const Icon(Icons.info_outline_rounded),
          label: const Text('Learn More'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('train_voice_contributors_btn'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CommunityWelcomeScreen(appState: appState),
            ),
          ),
          icon: const Icon(Icons.groups_rounded),
          label: const Text('Community Contributors & Attribution'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('train_voice_update_voices_btn'),
          onPressed: _serverBusy
              ? null
              : () async {
                  setState(() {
                    _serverBusy = true;
                    _serverHealthMessage = 'Checking community voice catalog...';
                  });
                  final res = await appState.updateVoicesNow(
                    onStatus: (s) {
                      if (mounted) setState(() => _serverHealthMessage = s);
                    },
                  );
                  if (!mounted) return;
                  setState(() {
                    _serverBusy = false;
                    _serverHealthMessage = res.message;
                  });
                },
          icon: const Icon(Icons.sync_rounded),
          label: const Text('Update Voices'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('train_voice_check_server_btn'),
          onPressed: _serverBusy ? null : _checkCommunityServerHealth,
          icon: _serverBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_done_outlined),
          label: Text(
            _serverBusy
                ? CommunitySubmissionService.wakeUpNotice
                : 'Check Community Server Status',
          ),
        ),
        if (_serverHealthMessage != null) ...[
          const SizedBox(height: 6),
          Text(
            _serverHealthMessage!,
            key: const ValueKey('train_voice_server_health_msg'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 14),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ContributorStudioScreen(appState: appState),
            ),
          ),
          icon: const Icon(Icons.tune_rounded, size: 18),
          label: const Text('Manage Community Voices & Sync Catalog'),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 2: CONTRIBUTOR IDENTIFICATION FORM (Section 8 & 9)
  // ---------------------------------------------------------------------------
  Widget _buildIdentifyForm(BuildContext context) {
    final previewId = ContributorSession.formatDisplayId(
      _pseudonymCtrl.text.trim().isNotEmpty
          ? _pseudonymCtrl.text
          : _nameCtrl.text,
    );
    final dialects = _selectedCourse.dialects;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => setState(() => _stage = _TrainVoiceStage.welcome),
            ),
            const Expanded(
              child: Text(
                'Contributor Details',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          color: AppColors.sky.withValues(alpha: 0.10),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.badge_rounded, color: AppColors.sky),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Contributor ID: $previewId',
                        key: const ValueKey('tv_preview_lilon_id'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                        ),
                      ),
                      const Text(
                        'Display identifier only (not a password). Your email is stored privately and never published.',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('tv_name_field'),
          controller: _nameCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '1. Your name',
            hintText: 'e.g. Utsav',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('tv_email_field'),
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: '2. Your email address (kept private)',
            hintText: 'you@example.com',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('tv_pseudonym_field'),
          controller: _pseudonymCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Optional public pseudonym (if you prefer anonymity)',
            hintText: 'Leave blank to use your name above',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Which language would you like to contribute pronunciation for?',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: const ValueKey('tv_lang_dropdown'),
          initialValue: _recordableCourses.any((c) => c.languageId == _selectedLangId)
              ? _selectedLangId
              : _recordableCourses.first.languageId,
          decoration: const InputDecoration(
            labelText: '3. Language with verified lessons',
            border: OutlineInputBorder(),
          ),
          items: _recordableCourses
              .map(
                (c) => DropdownMenuItem(
                  value: c.languageId,
                  child: Text('${c.name} (${c.nativeName})'),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val == null) return;
            final next = LilonLanguageCatalog.byId(val);
            setState(() {
              _selectedLangId = val;
              _selectedDialectId = next.dialects.first.dialectId;
              _selectedCategory = 'All';
            });
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const ValueKey('tv_dialect_dropdown'),
          initialValue: dialects.any((d) => d.dialectId == _selectedDialectId)
              ? _selectedDialectId
              : dialects.first.dialectId,
          decoration: const InputDecoration(
            labelText: '4. Dialect or regional variety',
            border: OutlineInputBorder(),
          ),
          items: dialects
              .map(
                (d) => DropdownMenuItem(
                  value: d.dialectId,
                  child: Text(d.name),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedDialectId = val);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<VoiceCategory>(
          key: const ValueKey('tv_voice_category_dropdown'),
          initialValue: _voiceCategory,
          decoration: const InputDecoration(
            labelText: '5. Voice category (helps voice diversity)',
            border: OutlineInputBorder(),
          ),
          items: VoiceCategory.values
              .map(
                (v) => DropdownMenuItem(
                  value: v,
                  child: Text(v.label),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _voiceCategory = val);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _preferredMascotId,
          decoration: const InputDecoration(
            labelText: 'Companion Mascot (Optional)',
            border: OutlineInputBorder(),
          ),
          items: CharacterType.values
              .map(
                (c) => DropdownMenuItem(
                  value: c.id,
                  child: Text('${c.name} (${c.tagline})'),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _preferredMascotId = v);
          },
        ),
        if (_statusMsg != null) ...[
          const SizedBox(height: 10),
          Text(
            _statusMsg!,
            key: const ValueKey('tv_form_error'),
            style: const TextStyle(
              color: AppColors.coral,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
        const SizedBox(height: 16),
        TactileButton(
          key: const ValueKey('tv_continue_to_record_btn'),
          color: AppColors.emerald,
          onPressed: _submitIdentificationForm,
          child: const Text('Continue to Recording'),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 3: 1-WORD-AT-A-TIME RECORDING WORKFLOW (Sections 10–12)
  // ---------------------------------------------------------------------------
  Widget _buildRecordingFlow(BuildContext context) {
    final prompt = _currentPrompt;
    final target = _batchTarget;
    final accepted = _acceptedInBatch;
    final cov = _coverage;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Batch Progress Banner
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    MascotAvatar.fromId(
                      avatarId: _preferredMascotId,
                      mood: _recording
                          ? MascotMood.listening
                          : (_listening ? MascotMood.speaking : MascotMood.happy),
                      size: 46,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$accepted / $target',
                            key: const ValueKey('tv_batch_progress_text'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                              color: AppColors.emerald,
                            ),
                          ),
                          Text(
                            '${_session?.effectiveDisplayId ?? "LILON"} • ${_selectedCourse.name} (${_selectedCourse.dialectById(_selectedDialectId).name})',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _stage = _TrainVoiceStage.identify),
                      child: const Text('Change'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: target > 0 ? (accepted / target).clamp(0.0, 1.0) : 0.0,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(6),
                ),
                const SizedBox(height: 6),
                if (_canSubmitBatch)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      ContributionPriorityEngine.batchReadyHelperText(
                        acceptedCount: accepted,
                        requiredMin: target,
                      ),
                      key: const ValueKey('tv_flexible_submit_hint'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.emeraldDark,
                      ),
                    ),
                  ),
                Text(
                  'Coverage: ${cov.coveredUniqueWords}/${cov.totalVerifiedWords} unique words (${cov.coveragePercent.toStringAsFixed(1)}%) • ${cov.missingWordCount} words still need pronunciation',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Category selector
        DropdownButtonFormField<String>(
          key: const ValueKey('tv_category_dropdown'),
          initialValue: _categories.contains(_selectedCategory)
              ? _selectedCategory
              : 'All',
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Lesson Vocabulary Category',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: _categories
              .map(
                (c) => DropdownMenuItem(
                  value: c,
                  child: Text(c, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v == null) return;
            setState(() => _selectedCategory = v);
            _loadVerifiedLessonPrompts();
          },
        ),
        const SizedBox(height: 12),

        // Single-Word Task Card (strictly existing lesson vocabulary!)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (prompt != null) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (prompt.priorityTier <= 2
                                  ? AppColors.coral
                                  : AppColors.emerald)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          prompt.priorityBadge,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: prompt.priorityTier <= 2
                                ? AppColors.coral
                                : AppColors.emerald,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Word ID: ${prompt.wordId}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    prompt.text,
                    key: const ValueKey('tv_word_text'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 30,
                    ),
                  ),
                  if (prompt.transliteration.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      '/${prompt.transliteration}/',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontSize: 14),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Meaning: ${prompt.translation}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ] else ...[
                  const Text('No verified lesson words available in this category.'),
                ],
                const SizedBox(height: 12),
                SwitchListTile(
                  key: const ValueKey('tv_auto_stop_silence_switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Auto-stop on silence',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Waits for your voice, then stops automatically after ~1.7s of silence (11s max). Turn OFF in noisy rooms.',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: _autoStopOnSilence,
                  onChanged: _recording
                      ? null
                      : (v) => setState(() => _autoStopOnSilence = v),
                ),
                const SizedBox(height: 8),
                // Exact 6 controls: RECORD, STOP, LISTEN, RERECORD, ACCEPT, SKIP
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('tv_record_btn'),
                      onPressed: _recording ? null : _startRecording,
                      icon: const Icon(Icons.mic_rounded, size: 18),
                      label: const Text('RECORD'),
                    ),
                    FilledButton.tonalIcon(
                      key: const ValueKey('tv_stop_btn'),
                      onPressed: _recording ? _stopRecording : null,
                      icon: const Icon(Icons.stop_rounded, size: 18),
                      label: const Text('STOP'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('tv_listen_btn'),
                      onPressed:
                          _capturedTempPath != null ? _listenCaptured : null,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('LISTEN'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('tv_rerecord_btn'),
                      onPressed: _capturedTempPath != null ? _rerecord : null,
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('RERECORD'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('tv_accept_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.emerald,
                      ),
                      onPressed: (_capturedTempPath != null &&
                              (_capturedValidation?.isValid ?? true))
                          ? _acceptRecording
                          : null,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('ACCEPT'),
                    ),
                    TextButton.icon(
                      key: const ValueKey('tv_skip_btn'),
                      onPressed: _queue.isNotEmpty ? _skipWord : null,
                      icon: const Icon(Icons.skip_next_rounded, size: 18),
                      label: const Text('SKIP'),
                    ),
                  ],
                ),
                if (_statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusMsg!,
                    key: const ValueKey('tv_status_msg'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: AppColors.emerald,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Explicit Consent & Submit 20 Recordings Card (Sections 12 & 22)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Submission Consent (No AI Voice Training)',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                ),
                CheckboxListTile(
                  key: const ValueKey('tv_consent_playback'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _consentPlayback,
                  onChanged: (v) => setState(() => _consentPlayback = v ?? false),
                  title: const Text('Allow pronunciation playback in LILON lessons.', style: TextStyle(fontSize: 12.5)),
                ),
                CheckboxListTile(
                  key: const ValueKey('tv_consent_packs'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _consentPacks,
                  onChanged: (v) => setState(() => _consentPacks = v ?? false),
                  title: const Text('Allow publication in open LILON language packs (CC-BY-4.0).', style: TextStyle(fontSize: 12.5)),
                ),
                CheckboxListTile(
                  key: const ValueKey('tv_consent_offline'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _consentOffline,
                  onChanged: (v) => setState(() => _consentOffline = v ?? false),
                  title: const Text('Allow learners to download recordings for offline study.', style: TextStyle(fontSize: 12.5)),
                ),
                CheckboxListTile(
                  key: const ValueKey('tv_consent_no_ai'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _consentNoAi,
                  onChanged: (v) => setState(() => _consentNoAi = v ?? false),
                  title: const Text('I understand recordings are NEVER used for AI voice training.', style: TextStyle(fontSize: 12.5)),
                ),
                CheckboxListTile(
                  key: const ValueKey('tv_consent_non_retractable'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: _consentNonRetractable,
                  onChanged: (v) => setState(() => _consentNonRetractable = v ?? false),
                  title: const Text('My email stays private; removal can be requested, though previously downloaded offline copies may remain on devices.', style: TextStyle(fontSize: 12.5)),
                ),
                const SizedBox(height: 10),
                TactileButton(
                  key: const ValueKey('tv_submit_batch_btn'),
                  color: (_canSubmitBatch && _consent.isComplete)
                      ? AppColors.emerald
                      : AppColors.lightSubtext,
                  onPressed: (_canSubmitBatch && _consent.isComplete)
                      ? _submit20Batch
                      : null,
                  child: Text(
                    _canSubmitBatch
                        ? 'Submit $accepted Recordings'
                        : 'Submit $target Recordings ($accepted / $target)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STAGE 4: COMPLETION & "RECORD 20 MORE?" SCREEN (Section 13 & 21)
  // ---------------------------------------------------------------------------
  Widget _buildBatchComplete(BuildContext context) {
    final cov = _coverage;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
      children: [
        Center(
          child: MascotAvatar.fromId(
            avatarId: _preferredMascotId,
            mood: MascotMood.celebrating,
            size: 112,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Thank you for helping LILON!',
          key: ValueKey('tv_complete_title'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 24,
            color: AppColors.emerald,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'You contributed pronunciation for $_lastSubmittedCount words.',
          key: const ValueKey('tv_complete_subtitle'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  '${cov.missingWordCount} words still need pronunciation.',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_selectedCourse.name} coverage: ${cov.coveredUniqueWords}/${cov.totalVerifiedWords} unique words (${cov.coveragePercent.toStringAsFixed(1)}%)',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Would you like to record 20 more?',
                  key: ValueKey('tv_record_20_more_prompt'),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        TactileButton(
          key: const ValueKey('tv_yes_20_more_btn'),
          color: AppColors.emerald,
          onPressed: _record20More,
          child: const Text('Yes, 20 More'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          key: const ValueKey('tv_finish_for_now_btn'),
          onPressed: () => setState(() => _stage = _TrainVoiceStage.welcome),
          child: const Text('Finish for Now'),
        ),
      ],
    );
  }
}
