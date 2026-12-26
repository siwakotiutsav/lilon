import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../models/language_models.dart';
import '../services/community_catalog_service.dart';
import '../services/community_submission_service.dart';
import '../services/native_recording_store.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/tactile_button.dart';

/// LILON "Contribute Your Voice" — Community Pronunciation Studio (v3.7.0).
///
/// 3 Tabs:
///  1. Contribute: Invite-code auth (pseudonymous, zero GitHub tokens in app),
///     Language -> Dialect -> Category selection, missing-first priority queue
///     (P1..P5), RECORD/STOP/LISTEN/RETRY/SAVE/NEXT/SKIP/SUBMIT controls,
///     minimum 20-recording rule (with <20 remaining exception & unlimited extras),
///     local unfinished batch resume, and explicit 5-part no-AI-training consent.
///  2. Progress: Real contributor metrics (submitted, published, missing words,
///     unique-word dialect coverage %, active draft batch, submission history).
///  3. Review & Sync: Master catalog incremental sync, error reporting for
///     published recordings, and local community review queue (Approve/Reject).
class ContributorStudioScreen extends StatefulWidget {
  final AppState appState;
  final NativeRecordingStore? storeOverride;
  final CommunityCatalogService? catalogOverride;
  final CommunitySubmissionService? submissionOverride;
  final List<CommunityPromptItem>? promptsOverride;

  const ContributorStudioScreen({
    super.key,
    required this.appState,
    this.storeOverride,
    this.catalogOverride,
    this.submissionOverride,
    this.promptsOverride,
  });

  @override
  State<ContributorStudioScreen> createState() =>
      _ContributorStudioScreenState();
}

class _ContributorStudioScreenState extends State<ContributorStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final NativeRecordingStore _store;
  late final CommunityCatalogService _catalog;
  late final CommunitySubmissionService _submission;

  late String _selectedLangId;
  late String _selectedDialectId;
  String _selectedCategory = 'All';

  // Contributor invite auth (pseudonymous; zero GitHub tokens!)
  ContributorSession? _session;
  final TextEditingController _inviteCodeCtrl = TextEditingController();
  final TextEditingController _pseudonymCtrl = TextEditingController();
  final TextEditingController _backendUrlCtrl = TextEditingController();
  String _preferredMascotId = CharacterType.parrot.id;

  // Prioritized queue & draft batch
  List<CommunityPromptItem> _allLanguagePrompts = [];
  List<CommunityPromptItem> _queue = [];
  List<CommunityRecordingEntry> _publishedRecordings = [];
  List<ContributorVoiceSummary> _contributorSummaries = [];
  SavedRecordingBatch? _draftBatch;
  List<ContributionHistoryRecord> _history = [];
  List<NativeRecordingSubmission> _legacyReviewQueue = [];
  int _promptIndex = 0;

  // Active recording state
  bool _recording = false;
  bool _playingPreview = false;
  String? _currentTempRecordingPath;
  AudioValidationReport? _currentValidation;
  String? _statusMsg;
  bool _syncingCatalog = false;

  // Explicit 5-part consent (Section 22)
  bool _consentPublic = false;
  bool _consentRedistribute = false;
  bool _consentOffline = false;
  bool _consentNoAiTraining = false;
  bool _consentNonRetractable = false;
  final String _selectedLicense = 'CC-BY-4.0';

  AppState get appState => widget.appState;

  List<LanguageCourseSpec> get _nepalCourses =>
      LilonLanguageCatalog.courses.where((c) => c.isNepalLanguage).toList();

  LanguageCourseSpec get _course => LilonLanguageCatalog.byId(_selectedLangId);

  List<String> get _categories {
    final cats = <String>{'All'};
    for (final p in _allLanguagePrompts) {
      if (p.category.isNotEmpty) cats.add(p.category);
    }
    return cats.toList();
  }

  CommunityPromptItem? get _currentPrompt {
    if (_queue.isEmpty) return null;
    return _queue[_promptIndex.clamp(0, _queue.length - 1)];
  }

  DialectCoverageStats get _dialectCoverage {
    final ids = _allLanguagePrompts.map((e) => e.wordId).toSet();
    return ContributionPriorityEngine.computeUniqueCoverage(
      verifiedWordIds: ids,
      recordings: _publishedRecordings,
      dialectId: _selectedDialectId,
    );
  }

  int get _savedInBatchCount => _draftBatch?.recordings.length ?? 0;

  int get _requiredMinimumForBatch {
    final remaining = _dialectCoverage.missingWordCount;
    return ContributionPriorityEngine.minimumBatchSize(
      remainingUncoveredPrompts: remaining,
    );
  }

  bool get _batchMeetsMinimum =>
      _savedInBatchCount >= _requiredMinimumForBatch && _savedInBatchCount > 0;

  ContributorConsent get _consent => ContributorConsent(
        publicPlayback: _consentPublic,
        packRedistribution: _consentRedistribute,
        offlineDownload: _consentOffline,
        noAiTrainingAcknowledged: _consentNoAiTraining,
        offlineCopyDisclosureAcknowledged: _consentNonRetractable,
        license: _selectedLicense,
      );

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _store = widget.storeOverride ?? NativeRecordingStore();
    _catalog = widget.catalogOverride ?? appState.communityCatalog;
    _submission = widget.submissionOverride ?? appState.communitySubmissions;
    _selectedLangId = appState.activeCourse.isNepalLanguage
        ? appState.activeLanguageId
        : 'ne';
    _selectedDialectId = _course.dialects.first.dialectId;
    _backendUrlCtrl.text =
        CommunitySubmissionService.defaultProductionBackendUrl;
    _bootstrapStudio();
  }

  Future<void> _bootstrapStudio() async {
    final session = await _submission.loadSession();
    final history = await _submission.loadHistory();
    final legacy = await _store.loadAll();
    if (!mounted) return;
    setState(() {
      _session = session;
      if (session != null) {
        _pseudonymCtrl.text = session.pseudonym;
        _backendUrlCtrl.text = session.backendUrl.trim().isNotEmpty
            ? session.backendUrl.trim()
            : CommunitySubmissionService.defaultProductionBackendUrl;
        _preferredMascotId = session.preferredMascotId;
      }
      _history = history;
      _legacyReviewQueue = legacy;
    });
    await _loadLanguageWorkspace();
  }

  Future<void> _loadLanguageWorkspace() async {
    final published = await _catalog.loadLocalRecordings(_selectedLangId);
    final contributorSummaries =
        await _catalog.listAllContributorsWithStatus(_selectedLangId);
    final draft = await _submission.loadDraftBatch(
      _selectedLangId,
      _selectedDialectId,
    );
    final prompts = await _loadVerifiedPromptsFor(_selectedLangId, _selectedDialectId);

    Set<String> busy = const {};
    if (_session != null && _session!.backendUrl.isNotEmpty) {
      busy = await _submission.fetchBusyReservations(
        session: _session!,
        languageId: _selectedLangId,
        dialectId: _selectedDialectId,
        candidateWordIds: prompts.map((e) => e.wordId).toList(),
      );
    }

    final prioritized = ContributionPriorityEngine.prioritizePrompts(
      prompts: prompts,
      publishedRecordings: published,
      dialectId: _selectedDialectId,
      reservedByOtherWordIds: busy,
      categoryFilter: _selectedCategory,
    );

    // Jump to first item not yet saved in current draft batch
    final recordedIds =
        (draft?.recordings ?? const []).map((r) => r.wordId).toSet();
    int startIdx = prioritized.indexWhere((p) => !recordedIds.contains(p.wordId));
    if (startIdx < 0) startIdx = 0;

    if (!mounted) return;
    setState(() {
      _publishedRecordings = published;
      _contributorSummaries = contributorSummaries;
      _draftBatch = draft;
      _allLanguagePrompts = prompts;
      _queue = prioritized;
      _promptIndex = startIdx;
      _currentTempRecordingPath = null;
      _currentValidation = null;
    });
  }

  Future<List<CommunityPromptItem>> _loadVerifiedPromptsFor(
    String langId,
    String dialectId,
  ) async {
    if (widget.promptsOverride != null) {
      return widget.promptsOverride!;
    }
    final spec = LilonLanguageCatalog.byId(langId);
    final assetPath = spec.bundledPackAssetPath;
    if (assetPath == null || assetPath.isEmpty) {
      return const [];
    }
    try {
      final raw = await rootBundle.loadString(assetPath);
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final list = <CommunityPromptItem>[];
      for (final sec in (json['sections'] as List<dynamic>? ?? const [])) {
        for (final unit in ((sec as Map)['units'] as List<dynamic>? ?? const [])) {
          final u = unit as Map<String, dynamic>;
          final cat = (u['title'] as String?) ?? 'Core Vocabulary';
          for (final rawV in (u['vocabulary'] as List<dynamic>? ?? const [])) {
            final v = rawV as Map<String, dynamic>;
            final wid = (v['id'] as String?) ?? '';
            final txt = (v['es'] as String?) ?? (v['spanish'] as String?) ?? '';
            if (wid.isEmpty || txt.isEmpty) continue;
            list.add(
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
              list.add(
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
      return list;
    } catch (_) {
      return const [];
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _inviteCodeCtrl.dispose();
    _pseudonymCtrl.dispose();
    _backendUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _verifyInvite() async {
    appState.hapticLight();
    try {
      final session = await _submission.verifyInviteCode(
        inviteCode: _inviteCodeCtrl.text,
        pseudonym: _pseudonymCtrl.text,
        preferredMascotId: _preferredMascotId,
        backendUrl: _backendUrlCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _statusMsg =
            'Invited contributor verified (${session.contributorId}). Ready to record!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMsg = e.toString());
    }
  }

  Future<void> _recordOrStop({bool forceStop = false}) async {
    appState.hapticMedium();
    if (_recording || forceStop) {
      final path = await appState.audio.stopComparisonRecording();
      if (!mounted) return;
      AudioValidationReport? report;
      if (path != null && path.isNotEmpty) {
        final existingHashes = <String>{
          ..._publishedRecordings.map((r) => r.sha256),
          ...(_draftBatch?.recordings ?? const []).map((r) => r.sha256),
        }..remove('');
        report = await _submission.validateWavFile(
          path,
          existingHashes: existingHashes,
        );
      }
      if (!mounted) return;
      setState(() {
        _recording = false;
        _currentTempRecordingPath = path;
        _currentValidation = report;
        _statusMsg = report == null
            ? 'Recording stopped.'
            : (report.isValid
                ? 'Technical check passed (${report.durationSec.toStringAsFixed(2)}s). Tap LISTEN or SAVE.'
                : 'Audio needs retry: ${report.errorMessage}');
      });
    } else {
      final ok = await appState.audio.startComparisonRecording();
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _statusMsg = 'Microphone permission is required to record.';
        });
        return;
      }
      setState(() {
        _recording = true;
        _currentTempRecordingPath = null;
        _currentValidation = null;
        _statusMsg = 'Recording authentic human voice... Tap STOP when finished.';
      });
    }
  }

  Future<void> _listenPreview() async {
    final path = _currentTempRecordingPath;
    if (path == null || path.isEmpty) return;
    appState.hapticLight();
    setState(() => _playingPreview = true);
    try {
      await appState.audio.playbackEngine.playLocalFile(path, speed: 1.0);
    } finally {
      if (mounted) setState(() => _playingPreview = false);
    }
  }

  void _retryCurrent() {
    appState.hapticLight();
    setState(() {
      _currentTempRecordingPath = null;
      _currentValidation = null;
      _statusMsg = 'Cleared recording. Tap RECORD to try again.';
    });
  }

  Future<void> _saveCurrentToBatch() async {
    final prompt = _currentPrompt;
    if (prompt == null || _currentTempRecordingPath == null) {
      setState(() => _statusMsg = 'Record audio before saving.');
      return;
    }
    if (_session == null || !_session!.inviteVerified) {
      setState(() {
        _statusMsg =
            'Please verify your contributor invite code first to save a batch.';
      });
      return;
    }
    final validation = _currentValidation ??
        await _submission.validateWavFile(_currentTempRecordingPath!);
    if (!validation.isValid) {
      setState(() {
        _currentValidation = validation;
        _statusMsg = 'Cannot save invalid recording: ${validation.errorMessage}';
      });
      return;
    }

    final batch = await _submission.saveRecordingToDraftBatch(
      session: _session!,
      languageId: _selectedLangId,
      dialectId: _selectedDialectId,
      prompt: prompt,
      tempAudioPath: _currentTempRecordingPath!,
      validation: validation,
    );
    if (!mounted) return;
    final count = batch.recordings.length;
    final minReq = _requiredMinimumForBatch;
    setState(() {
      _draftBatch = batch;
      _currentTempRecordingPath = null;
      _currentValidation = null;
      _statusMsg = count >= minReq
          ? '$count words ready • Minimum $minReq met — submit anytime or keep adding!'
          : 'Saved locally ($count / $minReq). Unfinished batches resume automatically!';
      if (_promptIndex + 1 < _queue.length) {
        _promptIndex++;
      }
    });
  }

  void _nextPrompt() {
    if (_queue.isEmpty) return;
    appState.hapticLight();
    setState(() {
      _promptIndex = (_promptIndex + 1) % _queue.length;
      _currentTempRecordingPath = null;
      _currentValidation = null;
    });
  }

  Future<void> _submitBatch() async {
    if (_session == null || !_session!.inviteVerified) {
      setState(() => _statusMsg = 'Verify your contributor invite code first.');
      return;
    }
    if (_draftBatch == null || !_batchMeetsMinimum) {
      setState(() {
        _statusMsg =
            'Record and save at least $_requiredMinimumForBatch items before submitting.';
      });
      return;
    }
    if (!_consent.isComplete) {
      setState(() {
        _statusMsg = 'Please confirm all 5 publication & no-AI-training consent checkboxes.';
      });
      return;
    }

    try {
      final result = await _submission.submitBatch(
        session: _session!,
        batch: _draftBatch!,
        remainingUncoveredPrompts: _dialectCoverage.missingWordCount,
        consent: _consent,
      );
      await _catalog.mergeLocalRecordings(
        _selectedLangId,
        result.publishedEntries,
      );
      final updatedHistory = await _submission.loadHistory();
      if (!mounted) return;
      setState(() {
        _history = updatedHistory;
        _consentPublic = false;
        _consentRedistribute = false;
        _consentOffline = false;
        _consentNoAiTraining = false;
        _consentNonRetractable = false;
        _statusMsg =
            'Batch submitted! ${result.acceptedCount} recordings published as COMMUNITY_CONTRIBUTED.';
      });
      await _loadLanguageWorkspace();
    } catch (e) {
      if (mounted) setState(() => _statusMsg = 'Submission error: $e');
    }
  }

  Future<void> _syncCommunityCatalog() async {
    setState(() {
      _syncingCatalog = true;
      _statusMsg = 'Checking lilon-languages master catalog...';
    });
    try {
      await _catalog.fetchMasterCatalog(forceRefresh: true);
      final syncRes = await _catalog.syncLanguageAudioIncremental(_selectedLangId);
      await _loadLanguageWorkspace();
      if (!mounted) return;
      setState(() {
        _syncingCatalog = false;
        _statusMsg =
            'Synced ${_course.name} v${syncRes.audioVersion}: ${syncRes.newlyDownloadedCount} new, ${syncRes.skippedAlreadyCachedCount} cached offline.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncingCatalog = false;
        _statusMsg = 'Offline mode active — cached recordings remain playable.';
      });
    }
  }

  Future<void> _moderateContributorVoice(
    ContributorVoiceSummary summary, {
    required bool restore,
  }) async {
    final adminCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          restore
              ? 'Restore ${summary.pseudonym}\'s Voice?'
              : 'Flag / Remove ${summary.pseudonym}\'s Voice?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              restore
                  ? 'Re-enables all ${summary.totalCount} recordings by "${summary.pseudonym}" (${summary.contributorId}) for playback.'
                  : 'Hides all ${summary.totalCount} recordings by "${summary.pseudonym}" (${summary.contributorId}) from playback immediately.',
              style: const TextStyle(fontSize: 13),
            ),
            if ((_session?.backendUrl ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              TextField(
                controller: adminCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Admin Secret (Optional — also withdraw on GitHub)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(restore ? 'Restore Voice' : 'Flag / Remove Voice'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final res = restore
          ? await _catalog.restoreContributorVoice(
              languageId: _selectedLangId,
              contributorIdOrName: summary.contributorId,
              backendBaseUrl: _session?.backendUrl,
              adminSecret: adminCtrl.text.trim(),
            )
          : await _catalog.flagOrRemoveContributorVoice(
              languageId: _selectedLangId,
              contributorIdOrName: summary.contributorId,
              backendBaseUrl: _session?.backendUrl,
              adminSecret: adminCtrl.text.trim(),
            );
      await _loadLanguageWorkspace();
      if (mounted) {
        setState(() {
          _statusMsg = restore
              ? 'Restored ${res.affectedRecordings} recordings by ${summary.pseudonym}${res.removedOnGitHub ? " (synced to GitHub)" : ""}.'
              : 'Removed ${res.affectedRecordings} recordings by ${summary.pseudonym} from active playback${res.removedOnGitHub ? " & withdrawn on GitHub!" : "."}';
        });
      }
    }
    adminCtrl.dispose();
  }

  Future<void> _openReportDialog(CommunityRecordingEntry rec) async {
    PronunciationErrorReason chosen =
        PronunciationErrorReason.incorrectPronunciation;
    final notesCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Report Pronunciation Issue'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<PronunciationErrorReason>(
                initialValue: chosen,
                isExpanded: true,
                items: PronunciationErrorReason.values
                    .map(
                      (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => chosen = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Optional details',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
    if (submitted == true) {
      final res = await _catalog.reportRecording(
        recordingId: rec.recordingId,
        reason: chosen,
        notes: notesCtrl.text.trim(),
        backendBaseUrl: _session?.backendUrl,
      );
      await _loadLanguageWorkspace();
      if (mounted) {
        setState(() {
          _statusMsg = res.flaggedLocally
              ? 'Recording flagged and removed from active playback pending review.'
              : 'Report logged (${res.localReportCount} report; never deleted on a single report).';
        });
      }
    }
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dialects = _course.dialects;
    final coverage = _dialectCoverage;
    final prompt = _currentPrompt;
    final minReq = _requiredMinimumForBatch;
    final batchCount = _savedInBatchCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Native Recording Studio'),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            const Tab(icon: Icon(Icons.mic_rounded), text: 'Contribute'),
            const Tab(icon: Icon(Icons.insights_rounded), text: 'Progress'),
            Tab(
              icon: const Icon(Icons.fact_check_rounded),
              text: 'Review (${_publishedRecordings.length + _legacyReviewQueue.length})',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          // ==================================================================
          // TAB 1: CONTRIBUTE YOUR VOICE
          // ==================================================================
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Invite / Contributor Identity Card
              Card(
                color: (_session?.inviteVerified ?? false)
                    ? AppColors.emerald.withValues(alpha: 0.10)
                    : AppColors.sky.withValues(alpha: 0.10),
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
                                : (_playingPreview
                                    ? MascotMood.speaking
                                    : MascotMood.happy),
                            size: 52,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (_session?.inviteVerified ?? false)
                                      ? 'Invited Contributor: ${_session!.pseudonym}'
                                      : 'Contribute Your Voice (Invited Pilot)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  (_session?.inviteVerified ?? false)
                                      ? 'ID: ${_session!.contributorId} • Mascot is an animated companion only (not the human speaker).'
                                      : 'Enter your trusted invite code (e.g. LILON-PILOT-2026). Pseudonyms welcome — never requires your real name or GitHub token.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!(_session?.inviteVerified ?? false)) ...[
                        const SizedBox(height: 10),
                        TextField(
                          key: const ValueKey('contrib_invite_code_field'),
                          controller: _inviteCodeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Contributor Invite Code',
                            hintText: 'LILON-PILOT-2026',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const ValueKey('contrib_pseudonym_field'),
                          controller: _pseudonymCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Pseudonym / Display Alias (Optional)',
                            hintText: 'e.g. Tamang Speaker Ktm',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const ValueKey('contrib_backend_url_field'),
                          controller: _backendUrlCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Submission Server URL (Live Render Default)',
                            hintText:
                                CommunitySubmissionService.defaultProductionBackendUrl,
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _preferredMascotId,
                          decoration: const InputDecoration(
                            labelText: 'Preferred Presentation Mascot (Optional)',
                            isDense: true,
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
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          key: const ValueKey('contrib_verify_invite_btn'),
                          onPressed: _verifyInvite,
                          icon: const Icon(Icons.verified_user_rounded, size: 18),
                          label: const Text('Verify Invite Code'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Language, Dialect & Category Selectors
              DropdownButtonFormField<String>(
                key: const ValueKey('contrib_lang_dropdown'),
                initialValue: _selectedLangId,
                decoration: const InputDecoration(
                  labelText: '1. Language',
                  border: OutlineInputBorder(),
                  isDense: true,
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
                  final nextCourse = LilonLanguageCatalog.byId(val);
                  setState(() {
                    _selectedLangId = val;
                    _selectedDialectId = nextCourse.dialects.first.dialectId;
                    _selectedCategory = 'All';
                  });
                  _loadLanguageWorkspace();
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: const ValueKey('contrib_dialect_dropdown'),
                initialValue:
                    dialects.any((d) => d.dialectId == _selectedDialectId)
                        ? _selectedDialectId
                        : dialects.first.dialectId,
                decoration: const InputDecoration(
                  labelText: '2. Dialect / Variety (Strictly Isolated)',
                  border: OutlineInputBorder(),
                  isDense: true,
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
                  if (val == null) return;
                  setState(() => _selectedDialectId = val);
                  _loadLanguageWorkspace();
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: const ValueKey('contrib_category_dropdown'),
                initialValue: _categories.contains(_selectedCategory)
                    ? _selectedCategory
                    : 'All',
                decoration: const InputDecoration(
                  labelText: '3. Vocabulary Category',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: _categories
                    .map(
                      (cat) => DropdownMenuItem(
                        value: cat,
                        child: Text(cat, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val == null) return;
                  setState(() => _selectedCategory = val);
                  _loadLanguageWorkspace();
                },
              ),
              const SizedBox(height: 12),

              // Minimum 20 Batch Progress & Dialect Coverage Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              batchCount >= minReq
                                  ? '$batchCount recordings completed!'
                                  : 'Current Batch: $batchCount / $minReq recordings',
                              key: const ValueKey('contrib_batch_counter'),
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                color: batchCount >= minReq
                                    ? AppColors.emerald
                                    : AppColors.sky,
                              ),
                            ),
                          ),
                          Text(
                            'Coverage: ${coverage.coveredUniqueWords}/${coverage.totalVerifiedWords} (${coverage.coveragePercent.toStringAsFixed(1)}%)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: minReq > 0
                            ? (batchCount / minReq).clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        batchCount >= minReq
                            ? '$batchCount words ready • Minimum $minReq met — submit anytime or keep adding!'
                            : 'Missing pronunciations are prioritized first. Save unfinished batches locally and resume anytime.',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Active Recording Task Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                                  fontWeight: FontWeight.w900,
                                  fontSize: 10.5,
                                  color: prompt.priorityTier <= 2
                                      ? AppColors.coral
                                      : AppColors.emerald,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Task ${_promptIndex + 1} / ${_queue.length}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          prompt.text,
                          key: const ValueKey('contrib_prompt_text'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 26,
                          ),
                        ),
                        if (prompt.transliteration.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            '/${prompt.transliteration}/',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontSize: 13.5),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          'Meaning: ${prompt.translation}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_course.name} • ${_course.dialectById(_selectedDialectId).name} • ID: ${prompt.wordId}',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 11.5),
                        ),
                      ] else ...[
                        const Text(
                          'No verified vocabulary prompts are published for this language yet. LILON never fabricates words to reach 20 recordings.',
                          style: TextStyle(fontSize: 13.5),
                        ),
                      ],
                      const SizedBox(height: 14),
                      // Full 8-Control Toolbar: RECORD, STOP, LISTEN, RETRY, SAVE, NEXT, SKIP
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            key: const ValueKey('studio_record_btn'),
                            onPressed: _recording ? null : () => _recordOrStop(),
                            icon: const Icon(Icons.mic_rounded, size: 18),
                            label: const Text('RECORD'),
                          ),
                          FilledButton.tonalIcon(
                            key: const ValueKey('studio_stop_btn'),
                            onPressed:
                                _recording ? () => _recordOrStop(forceStop: true) : null,
                            icon: const Icon(Icons.stop_rounded, size: 18),
                            label: const Text('STOP'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('studio_listen_btn'),
                            onPressed: _currentTempRecordingPath != null
                                ? _listenPreview
                                : null,
                            icon: const Icon(Icons.play_arrow_rounded, size: 18),
                            label: const Text('LISTEN'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('studio_retry_btn'),
                            onPressed: _currentTempRecordingPath != null
                                ? _retryCurrent
                                : null,
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: const Text('RETRY'),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('studio_save_btn'),
                            onPressed: (_currentTempRecordingPath != null &&
                                    (_currentValidation?.isValid ?? true))
                                ? _saveCurrentToBatch
                                : null,
                            icon: const Icon(Icons.save_rounded, size: 18),
                            label: const Text('SAVE'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('studio_next_btn'),
                            onPressed: _queue.isNotEmpty ? _nextPrompt : null,
                            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                            label: const Text('NEXT'),
                          ),
                          TextButton.icon(
                            key: const ValueKey('studio_skip_btn'),
                            onPressed: _queue.isNotEmpty ? _nextPrompt : null,
                            icon: const Icon(Icons.skip_next_rounded, size: 18),
                            label: const Text('SKIP'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Explicit 5-Point Consent & Submission Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Publication Consent & Privacy Policy',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _consentPublic,
                        onChanged: (v) => setState(() => _consentPublic = v ?? false),
                        title: const Text('I permit public pronunciation playback in LILON.', style: TextStyle(fontSize: 12.5)),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _consentRedistribute,
                        onChanged: (v) => setState(() => _consentRedistribute = v ?? false),
                        title: Text('I permit redistribution in open language packs ($_selectedLicense).', style: const TextStyle(fontSize: 12.5)),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _consentOffline,
                        onChanged: (v) => setState(() => _consentOffline = v ?? false),
                        title: const Text('I permit learners to download my recordings for offline learning.', style: TextStyle(fontSize: 12.5)),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _consentNoAiTraining,
                        onChanged: (v) => setState(() => _consentNoAiTraining = v ?? false),
                        title: const Text('I understand recordings are NEVER used for AI voice training or cloning.', style: TextStyle(fontSize: 12.5)),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _consentNonRetractable,
                        onChanged: (v) => setState(() => _consentNonRetractable = v ?? false),
                        title: const Text('I can request removal later, and understand previously downloaded offline copies may not be retractable.', style: TextStyle(fontSize: 12.5)),
                      ),
                      const SizedBox(height: 10),
                      TactileButton(
                        key: const ValueKey('studio_submit_btn'),
                        color: (_batchMeetsMinimum && _consent.isComplete)
                            ? AppColors.emerald
                            : AppColors.lightSubtext,
                        onPressed: (_batchMeetsMinimum && _consent.isComplete)
                            ? _submitBatch
                            : null,
                        child: Text(
                          _batchMeetsMinimum
                              ? 'SUBMIT $batchCount RECORDINGS (COMMUNITY_CONTRIBUTED)'
                              : 'SUBMIT (REACH $minReq RECORDINGS FIRST: $batchCount / $minReq)',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMsg!,
                  key: const ValueKey('studio_status_msg'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: AppColors.emerald,
                  ),
                ),
              ],
            ],
          ),

          // ==================================================================
          // TAB 2: CONTRIBUTOR PROGRESS (Section 20)
          // ==================================================================
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Builder(
                builder: (ctx) {
                  final totalSubmitted = _history.fold<int>(
                    0,
                    (sum, h) => sum + h.submittedCount,
                  );
                  final totalPublished = _history.fold<int>(
                    0,
                    (sum, h) => sum + h.publishedCount,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Card(
                        color: AppColors.emerald.withValues(alpha: 0.12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            totalPublished > 0
                                ? 'You helped add pronunciation to $totalPublished ${_course.name} words!'
                                : 'Start recording missing ${_course.name} words to grow community pronunciation coverage!',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              title: const Text('Total Recordings Submitted'),
                              trailing: Text('$totalSubmitted', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              title: const Text('Recordings Published (COMMUNITY_CONTRIBUTED)'),
                              trailing: Text('$totalPublished', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.emerald)),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              title: const Text('Current Saved Batch'),
                              trailing: Text('$batchCount / $minReq', style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              title: Text('Missing Words (${_course.dialectById(_selectedDialectId).name})'),
                              trailing: Text('${coverage.missingWordCount}', style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.coral)),
                            ),
                            const Divider(height: 1),
                            ListTile(
                              title: const Text('Unique-Word Dialect Coverage'),
                              trailing: Text('${coverage.coveragePercent.toStringAsFixed(1)}%', style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'CONTRIBUTION HISTORY',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 8),
                      if (_history.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('No submitted batches yet.'),
                          ),
                        )
                      else
                        ..._history.map(
                          (h) => Card(
                            child: ListTile(
                              leading: const Icon(Icons.check_circle_rounded, color: AppColors.emerald),
                              title: Text('${h.languageId} (${h.dialectId}) • ${h.publishedCount} published'),
                              subtitle: Text('Batch ${h.batchId} • ${h.status}'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),

          // ==================================================================
          // TAB 3: CATALOG SYNC, PUBLISHED AUDIO & ERROR REPORTS
          // ==================================================================
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Community Pronunciation Catalog Sync',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Checks siwakotiutsav/lilon-languages via ETag caching and downloads only new/updated recordings with SHA-256 verification — no new APK required.',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        key: const ValueKey('studio_sync_catalog_btn'),
                        onPressed: _syncingCatalog ? null : _syncCommunityCatalog,
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: Text(
                          _syncingCatalog
                              ? 'Syncing...'
                              : 'Check for New ${_course.name} Pronunciations',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Manage Contributors (Flag / Remove Specific Contributor Voice by Name)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Manage Contributors (Flag / Remove Voice)',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Select a contributor by name to hide or withdraw all of their recordings from active playback (or restore them later).',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      if (_contributorSummaries.isEmpty)
                        const Text(
                          'No contributors cached for this language yet.',
                          style: TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic),
                        )
                      else
                        ..._contributorSummaries.map(
                          (c) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              c.isFlaggedOrRemoved
                                  ? Icons.voice_over_off_rounded
                                  : Icons.record_voice_over_rounded,
                              color: c.isFlaggedOrRemoved
                                  ? AppColors.coral
                                  : AppColors.emerald,
                            ),
                            title: Text(
                              c.pseudonym,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              '${c.contributorId} • ${c.activeCount}/${c.totalCount} active clips',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: OutlinedButton(
                              key: ValueKey('moderate_contrib_${c.contributorId}'),
                              onPressed: () => _moderateContributorVoice(
                                c,
                                restore: c.isFlaggedOrRemoved,
                              ),
                              child: Text(
                                c.isFlaggedOrRemoved ? 'Restore' : 'Remove Voice',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_publishedRecordings.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No community recordings cached locally for this language yet.'),
                  ),
                )
              else
                ..._publishedRecordings.map(
                  (rec) => Card(
                    child: ListTile(
                      title: Text('${rec.text.isNotEmpty ? rec.text : rec.wordId} (${rec.dialectId})'),
                      subtitle: Text(
                        '${rec.contributorPseudonym} • ${rec.publicationStatus.wire}${rec.flagged ? " • FLAGGED" : ""}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (rec.localPath != null && File(rec.localPath!).existsSync())
                            IconButton(
                              tooltip: 'Play recording',
                              icon: const Icon(Icons.play_arrow_rounded),
                              onPressed: () => appState.audio.playbackEngine
                                  .playLocalFile(rec.localPath!, speed: 1.0),
                            ),
                          IconButton(
                            tooltip: 'Report issue',
                            icon: const Icon(Icons.flag_outlined, color: AppColors.coral),
                            onPressed: () => _openReportDialog(rec),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
