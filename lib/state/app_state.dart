import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/lilon_strings.dart';
import '../models/community_pronunciation_models.dart';
import '../models/curriculum_models.dart';
import '../models/language_models.dart';
import '../models/user_progress_models.dart';
import '../services/ai_tutor_service.dart';
import '../services/audio_pack_manager.dart';
import '../services/audio_service.dart';
import '../services/community_catalog_service.dart';
import '../services/community_submission_service.dart';
import '../services/curriculum_repository.dart';
import '../services/database_service.dart';
import '../services/google_cloud_tts_service.dart';
import '../services/language_pack_manager.dart';
import '../services/tts_model_manager.dart';
import '../utils/lesson_vocab_helper.dart';
import '../utils/platform_support.dart';
import '../utils/word_hint_lookup.dart';

class AppState extends ChangeNotifier {
  final DatabaseService db;
  final CurriculumRepository curriculum;
  final AudioService audio;
  final LanguagePackManager packManager;
  final AudioPackManager audioPacks;
  final CommunityCatalogService communityCatalog;
  final CommunitySubmissionService communitySubmissions;
  final AiTutorService tutor;
  final WordHintLookup wordHints = WordHintLookup();

  CommunityVoiceMode _communityVoiceMode = CommunityVoiceMode.consistent;
  bool _preferCommunityVoice = true;
  String? _preferredCommunityContributorId;
  String? _learnerMascotOverrideId;
  CommunityRecordingEntry? _lastPlayedCommunityRecording;
  bool _autoCheckVoicesDaily = false;
  final Set<String> _dismissedVoiceBanners = {};
  final Set<String> _declinedLessonVoicePromptLangs = {};
  final Set<String> _sessionVoiceSyncedLangs = {};
  final Set<String> _inFlightVoiceSyncLangs = {};
  final ValueNotifier<bool> isPlayingPronunciationNotifier =
      ValueNotifier<bool>(false);

  bool _isLoaded = false;
  String? _loadError;

  UserProfile _profile = const UserProfile();
  ActiveLessonSession? _activeSession;
  Map<String, DailyActivity> _dailyActivities = {};
  Map<String, LessonProgress> _lessonProgress = {};
  Map<String, SrsRecord> _srsRecords = {};
  Map<String, SeenWord> _seenWords = {};
  Map<String, EnrolledLanguage> _enrolledLanguages = {};
  Map<String, InstalledLanguagePack> _installedPacks = {};
  Map<String, InstalledAudioPack> _installedAudioPacks = {};

  int _selectedSectionIndex = 0;
  String? _streakFreezeNotice;

  AppState({
    required this.db,
    required this.curriculum,
    required this.audio,
    LanguagePackManager? packManager,
    AudioPackManager? audioPacks,
    CommunityCatalogService? communityCatalog,
    CommunitySubmissionService? communitySubmissions,
    AiTutorService? tutor,
  })  : packManager = packManager ?? LanguagePackManager(),
        audioPacks = audioPacks ?? AudioPackManager(),
        communityCatalog = communityCatalog ?? CommunityCatalogService(),
        communitySubmissions =
            communitySubmissions ?? CommunitySubmissionService(),
        tutor = tutor ?? AiTutorService();

  CommunityVoiceMode get communityVoiceMode => _communityVoiceMode;
  bool get preferCommunityVoice => _preferCommunityVoice;
  String? get preferredCommunityContributorId =>
      _preferredCommunityContributorId;
  String? get learnerMascotOverrideId => _learnerMascotOverrideId;
  CommunityRecordingEntry? get lastPlayedCommunityRecording =>
      _lastPlayedCommunityRecording;
  bool get autoCheckVoicesDaily => _autoCheckVoicesDaily;

  bool get hasActiveLanguageCommunityVoices =>
      communityCatalog.hasCommunityVoicesAvailableFor(activeLanguageId);

  bool get shouldShowCommunityVoiceBanner =>
      hasActiveLanguageCommunityVoices &&
      !_dismissedVoiceBanners.contains(activeLanguageId);

  String get activeVoiceSourcePillLabel {
    if (!preferCommunityVoice) return 'Voice: Device / TTS';
    if (!hasActiveLanguageCommunityVoices) {
      return isActiveLanguageTtsSupported ? 'Voice: Device TTS' : 'Voice: Offline';
    }
    if (_communityVoiceMode == CommunityVoiceMode.preferredContributor &&
        _preferredCommunityContributorId != null) {
      return 'Voice: Preferred';
    }
    if (_communityVoiceMode == CommunityVoiceMode.randomCommunity) {
      return 'Voice: Random Human';
    }
    return 'Voice: Best Human';
  }

  void setPreferCommunityVoice(bool prefer) {
    _preferCommunityVoice = prefer;
    communityCatalog.setPreferCommunityVoice(prefer).catchError((_) {});
    notifyListeners();
  }

  bool isLessonVoicePromptDeclinedForActiveLanguage() =>
      _declinedLessonVoicePromptLangs.contains(activeLanguageId);

  void declineLessonVoicePromptForActiveLanguage() {
    _declinedLessonVoicePromptLangs.add(activeLanguageId);
    notifyListeners();
  }

  /// Collects canonical `vocab_id`s and target texts belonging to a specific
  /// lesson so we can check/prioritize community voices strictly for that
  /// lesson and active learning language.
  ({Set<String> vocabIds, Set<String> texts}) _lessonVocabTargets(
    CurriculumUnit unit,
    Lesson lesson,
  ) {
    final ids = <String>{};
    final texts = <String>{};
    final cards = LessonVocabHelper.buildTeachCards(unit, lesson);
    for (final c in cards) {
      if (c.vocab.id.isNotEmpty) ids.add(c.vocab.id);
      if (c.vocab.spanish.trim().isNotEmpty) texts.add(c.vocab.spanish.trim());
    }
    for (final ex in lesson.exercises) {
      if (ex.vocabId.isNotEmpty) ids.add(ex.vocabId);
      if (ex.audioText.trim().isNotEmpty) texts.add(ex.audioText.trim());
      if (ex.correctAnswer.trim().isNotEmpty) {
        texts.add(ex.correctAnswer.trim());
      }
    }
    return (vocabIds: ids, texts: texts);
  }

  /// Non-blocking check when a learner selects/opens a Lesson: strictly
  /// isolated to [activeLanguageId], checks if published community voice clips
  /// are available and not yet cached on disk.
  Future<LessonVoiceAvailability> checkMissingVoicesForLesson(
    CurriculumUnit unit,
    Lesson lesson,
  ) async {
    final langId = activeLanguageId;
    if (!_preferCommunityVoice) return LessonVoiceAvailability.none;
    if (_declinedLessonVoicePromptLangs.contains(langId)) {
      return LessonVoiceAvailability.none;
    }
    if (!_isLoaded && !communityCatalog.hasCustomDirectoryResolver) {
      return LessonVoiceAvailability.none;
    }
    try {
      final targets = _lessonVocabTargets(unit, lesson);
      return await communityCatalog.checkMissingVoicesForLesson(
        languageId: langId,
        dialectId: activeDialect.dialectId,
        lessonVocabIds: targets.vocabIds,
        lessonTexts: targets.texts,
      );
    } catch (_) {
      return LessonVoiceAvailability.none;
    }
  }

  /// Downloads missing verified community `.wav` clips strictly for
  /// [activeLanguageId] (prioritizing the opened lesson's words first),
  /// validating RIFF/WAVE + SHA-256 on every clip and refreshing playback
  /// immediately without restarting the lesson.
  Future<IncrementalSyncResult> downloadMissingVoicesForLesson(
    CurriculumUnit unit,
    Lesson lesson, {
    void Function(int processed, int total)? onClipProgress,
  }) async {
    final langId = activeLanguageId;
    _declinedLessonVoicePromptLangs.remove(langId);
    final targets = _lessonVocabTargets(unit, lesson);
    final res = await communityCatalog.downloadMissingVoicesForLesson(
      languageId: langId,
      priorityVocabIds: targets.vocabIds,
      priorityTexts: targets.texts,
      onClipProgress: onClipProgress,
    );
    await communityCatalog.loadLocalRecordings(langId);
    _sessionVoiceSyncedLangs.add(langId);
    notifyListeners();
    return res;
  }

  Future<void> dismissCommunityVoiceBannerForActiveLanguage() async {
    _dismissedVoiceBanners.add(activeLanguageId);
    await communityCatalog.dismissVoiceBanner(activeLanguageId);
    notifyListeners();
  }

  Future<void> setAutoCheckVoicesDaily(bool enabled) async {
    _autoCheckVoicesDaily = enabled;
    await communityCatalog.setAutoCheckVoicesDaily(enabled);
    notifyListeners();
  }

  /// Strictly updates community voices ONLY for the currently active learning
  /// language (never downloads clips from other languages).
  Future<ManualVoiceUpdateResult> updateVoicesNow({
    void Function(String status)? onStatus,
  }) async {
    final res = await communityCatalog.updateVoicesNow(
      languageIds: [activeLanguageId],
      onStatus: onStatus,
    );
    _sessionVoiceSyncedLangs.add(activeLanguageId);
    notifyListeners();
    return res;
  }

  /// On-demand lesson voice check: when opening or selecting a lesson for the
  /// active language, automatically fetches missing/updated SHA-256-verified
  /// community voices strictly for [activeLanguageId] once per session if online.
  Future<void> ensureActiveLanguageVoicesFresh() async {
    final langId = activeLanguageId;
    if (_sessionVoiceSyncedLangs.contains(langId) ||
        _inFlightVoiceSyncLangs.contains(langId)) {
      return;
    }
    _inFlightVoiceSyncLangs.add(langId);
    try {
      await communityCatalog.loadLocalRecordings(langId);
      final cat = communityCatalog.cachedCatalog ??
          await communityCatalog.fetchMasterCatalog(forceRefresh: false);
      final summary = cat.byLanguageId(langId);
      if (summary != null && summary.publishedRecordingCount > 0) {
        await communityCatalog.syncLanguageAudioIncremental(langId);
        await communityCatalog.loadLocalRecordings(langId);
      }
      _sessionVoiceSyncedLangs.add(langId);
      notifyListeners();
    } catch (_) {
      // Offline or unreachable — cached voices remain ready without blocking lesson UI
    } finally {
      _inFlightVoiceSyncLangs.remove(langId);
    }
  }

  /// Resolves which mascot animates during pronunciation playback (Section 19):
  /// 1. Learner's explicit mascot override (if set)
  /// 2. Active community recording's contributor-preferred presentation mascot
  /// 3. Gopi the Parrot as the primary pronunciation companion
  /// Never assigns mascots by speaker gender and never claims the mascot is the contributor.
  String get activePronunciationMascotId {
    if (_learnerMascotOverrideId != null && _learnerMascotOverrideId!.isNotEmpty) {
      return _learnerMascotOverrideId!;
    }
    if (_lastPlayedCommunityRecording != null &&
        _lastPlayedCommunityRecording!.preferredMascotId.isNotEmpty) {
      return _lastPlayedCommunityRecording!.preferredMascotId;
    }
    return 'parrot';
  }

  void setCommunityVoiceMode(CommunityVoiceMode mode) {
    _communityVoiceMode = mode;
    communityCatalog.setCommunityVoiceMode(mode).catchError((_) {});
    notifyListeners();
  }

  void setPreferredCommunityContributor(String? contributorId) {
    _preferredCommunityContributorId =
        (contributorId == null || contributorId.isEmpty) ? null : contributorId;
    communityCatalog
        .setPreferredCommunityContributorId(_preferredCommunityContributorId)
        .catchError((_) {});
    notifyListeners();
  }

  void setLearnerMascotOverride(String? mascotId) {
    _learnerMascotOverrideId =
        (mascotId == null || mascotId.isEmpty) ? null : mascotId;
    notifyListeners();
  }

  Future<MasterLanguageCatalog?> refreshCommunityCatalog({
    bool forceRefresh = false,
  }) async {
    // Always load locally cached recordings from disk FIRST so offline/startup
    // Lesson playback immediately sees the exact same clips as Preview!
    try {
      await communityCatalog.loadLocalRecordings(activeLanguageId);
    } catch (_) {}
    try {
      final cat = await communityCatalog.fetchMasterCatalog(
        forceRefresh: forceRefresh,
      );
      await communityCatalog.loadLocalRecordings(activeLanguageId);
      notifyListeners();
      return cat;
    } catch (_) {
      return communityCatalog.cachedCatalog;
    }
  }

  Future<IncrementalSyncResult> syncActiveLanguageCommunityAudio() async {
    final res = await communityCatalog.syncLanguageAudioIncremental(
      activeLanguageId,
    );
    notifyListeners();
    return res;
  }

  bool get isLoaded => _isLoaded;
  String? get loadError => _loadError;
  UserProfile get profile => _profile;
  ActiveLessonSession? get activeSession => _activeSession;
  Map<String, DailyActivity> get dailyActivities => _dailyActivities;
  Map<String, LessonProgress> get lessonProgress => _lessonProgress;
  Map<String, SrsRecord> get srsRecords => _srsRecords;
  Map<String, SeenWord> get seenWords => _seenWords;
  Set<String> get seenWordKeys => _seenWords.keys.toSet();
  Map<String, EnrolledLanguage> get enrolledLanguages => _enrolledLanguages;
  Map<String, InstalledLanguagePack> get installedPacks => _installedPacks;
  Map<String, InstalledAudioPack> get installedAudioPacks =>
      _installedAudioPacks;
  int get selectedSectionIndex => _selectedSectionIndex;
  String? get streakFreezeNotice => _streakFreezeNotice;

  // LILON multilingual helpers
  LilonStrings get strings => LilonStrings(_profile.interfaceLanguage);
  String get activeLanguageId => _profile.activeLanguageId;
  LanguageCourseSpec get activeCourse =>
      LilonLanguageCatalog.byId(_profile.activeLanguageId);
  DialectVariety get activeDialect =>
      activeCourse.dialectById(_profile.activeDialectId);
  SpeechCapabilities get activeSpeechCapabilities => activeDialect.capabilities;
  CulturalClothingPack get activeClothingPack => activeDialect.clothingPack;
  bool get isActiveLanguageTtsSupported =>
      activeSpeechCapabilities.hasAnyValidatedAudio ||
      audio.installedTtsModelIds.any(
        (id) => TtsModelManager.specById(id)?.languageId == activeLanguageId,
      );
  bool get isActiveLanguageAsrSupported => activeSpeechCapabilities.asrVerified;
  bool get isActiveCourseCommunityCreated {
    final summary = communityCatalog.cachedCatalog?.byLanguageId(activeLanguageId);
    if (summary != null && summary.isCommunityCreated) return true;
    return curriculum.verificationStatus == ContentVerificationStatus.underReview ||
        curriculum.verificationStatus == ContentVerificationStatus.unverified;
  }
  double get playbackSpeed => audio.playbackSpeed;

  void setPlaybackSpeed(double speed) {
    audio.setPlaybackSpeed(speed);
    hapticLight();
    notifyListeners();
  }

  bool isPackInstalled(String languageId) {
    final spec = LilonLanguageCatalog.maybeById(languageId);
    if (spec?.isPrebundled == true) return true;
    return _installedPacks.containsKey(languageId);
  }

  bool isAudioPackInstalled(String languageId) =>
      _installedAudioPacks.containsKey(languageId);

  Future<void> refreshAudioPacks() async {
    try {
      _installedAudioPacks = await audioPacks.loadInstalledPacks();
      notifyListeners();
    } catch (_) {}
  }

  Future<InstalledAudioPack> installAudioPack(
    AudioPackSpec spec, {
    void Function(AudioPackProgress progress)? onProgress,
  }) async {
    final installed = await audioPacks.installAudioPack(
      spec,
      onProgress: onProgress,
    );
    _installedAudioPacks[spec.languageId] = installed;
    notifyListeners();
    return installed;
  }

  Future<void> removeAudioPack(String languageId) async {
    await audioPacks.removeAudioPack(languageId);
    _installedAudioPacks.remove(languageId);
    notifyListeners();
  }

  EnrolledLanguage? enrollmentFor(String languageId) =>
      _enrolledLanguages[languageId];

  CefrSection? get currentSection => curriculum.sections.isEmpty
      ? null
      : curriculum.sections[
          _selectedSectionIndex.clamp(0, curriculum.sections.length - 1)];

  String get todayKey => _formatDate(DateTime.now());

  int get todayXp => _dailyActivities[todayKey]?.xp ?? 0;

  double get dailyGoalProgress =>
      (todayXp / _profile.dailyGoalXp).clamp(0.0, 1.0);

  int get totalCompletedLessons =>
      _lessonProgress.values.where((p) => p.isCompleted).length;

  int get masteredVocabCount =>
      _srsRecords.values.where((r) => r.masteryLevel >= 4).length;

  int get dueSrsCount => getDueSrsVocab().length;

  int get weakVocabCount => _srsRecords.values.where((r) => r.isWeak).length;

  Future<void> init() async {
    try {
      await _reloadFromDb();
      await _loadActiveLanguageCurriculum();
      audio.setActiveCapabilities(activeSpeechCapabilities);
      final ttsLocale = activeSpeechCapabilities.ttsLocale ?? _profile.ttsLocale;
      await audio.init(locale: ttsLocale);
      await refreshAudioPacks();
      await refreshCommunityCatalog();
      // Restore persisted voice override (defaults to Best Community Voice ON)
      _preferCommunityVoice = await communityCatalog.getPreferCommunityVoice();
      _communityVoiceMode = await communityCatalog.getCommunityVoiceMode();
      _preferredCommunityContributorId =
          await communityCatalog.getPreferredCommunityContributorId();
      _autoCheckVoicesDaily = await communityCatalog.getAutoCheckVoicesDaily();
      if (await communityCatalog.isVoiceBannerDismissed(activeLanguageId)) {
        _dismissedVoiceBanners.add(activeLanguageId);
      }
      // Optional daily ETag voice check (strictly active language only, when ON)
      if (_autoCheckVoicesDaily) {
        try {
          await communityCatalog.checkDailyVoicesIfEnabled(
            activeLanguageIds: [activeLanguageId],
          );
        } catch (_) {}
      }
      _isLoaded = true;
      _loadError = null;
    } catch (e) {
      _loadError = e.toString();
    }
    notifyListeners();
  }

  /// Universal audio router honoring LILON v4.5.5 fallback chain:
  ///   1. Verified Community `.wav` clip for exact `language` + `vocab_id`
  ///      (via `playVerifiedLocalWav`, guarded by RIFF/WAVE + SHA-256 — any
  ///      missing/corrupt clip or playback error immediately falls through!)
  ///   2. Bundled offline WAV clip for exact `language` (validated PCM)
  ///   3. Android / Device / Platform TTS (strictly exact-language only, or
  ///      `sherpa-onnx` offline TTS if installed)
  ///   4. Clear honest unavailable notice (never hiss, static, or silent click)
  Future<AudioPlaybackResult> speakTargetText(
    String text, {
    bool slow = false,
    double? speed,
    AudioClipMetadata? audioClip,
    String? wordId,
    String lessonScopeKey = 'default',
    String source = 'lesson',
  }) async {
    audio.setActiveCapabilities(activeSpeechCapabilities);
    isPlayingPronunciationNotifier.value = true;
    try {
      final resolvedWordId = wordId ?? audioClip?.wordId;
      if (_preferCommunityVoice &&
          ((resolvedWordId != null && resolvedWordId.isNotEmpty) ||
              text.trim().isNotEmpty)) {
        // Guarantee cached recordings are loaded from disk even if Lesson opened
        // before Voice Packs or offline before catalog fetch completed!
        if (!communityCatalog.isLanguageLoadedInMemory(activeLanguageId) &&
            (_isLoaded || communityCatalog.hasCustomDirectoryResolver)) {
          try {
            await communityCatalog.loadLocalRecordings(activeLanguageId);
          } catch (_) {}
        }
        final communityRec = communityCatalog.selectCommunityRecordingFromMemory(
          languageId: activeLanguageId,
          dialectId: activeDialect.dialectId,
          wordId: resolvedWordId,
          targetText: text,
          mode: _communityVoiceMode,
          preferredContributorId: _preferredCommunityContributorId,
          lessonScopeKey: lessonScopeKey,
        );
        if (communityRec != null) {
          final allowRepair =
              !_declinedLessonVoicePromptLangs.contains(activeLanguageId);
          final verifiedPath = await communityCatalog.verifyOrRepairCachedClip(
            communityRec,
            allowNetworkRepair: allowRepair,
          );
          if (verifiedPath != null) {
            try {
              final effectiveSpeed = slow ? 0.75 : (speed ?? playbackSpeed);
              await audio.stopTtsOnly();
              // Identical single playback path shared with Preview / Voice Cache Inspector
              await audio.playbackEngine.playVerifiedLocalWav(
                localPath: verifiedPath,
                source: source,
                vocabId: resolvedWordId ?? communityRec.wordId,
                speed: effectiveSpeed,
              );
              _lastPlayedCommunityRecording =
                  communityRec.copyWith(localPath: verifiedPath);
              notifyListeners();
              return AudioPlaybackResult(
                played: true,
                source: AudioPlaybackSource.nativeRecording,
                providerType: AudioVoiceProvider.humanRecording,
                voiceIdentifier: communityRec.recordingId,
                message:
                    'Community voice (${communityRec.displayAttributionName} • ${communityRec.publicationStatus.wire})',
              );
            } catch (e) {
              debugPrint(
                'LILON AudioPlay | source=$source vocab_id=${resolvedWordId ?? communityRec.wordId} '
                'local_path=$verifiedPath byte_size=0 duration_ms=0 player_error=$e (falling back)',
              );
            }
          } else {
            debugPrint(
              'LILON AudioPlay | source=$source vocab_id=${resolvedWordId ?? communityRec.wordId} '
              'local_path=${communityRec.localPath ?? "none"} byte_size=0 duration_ms=0 '
              'player_error=community_clip_invalid_or_missing (falling back)',
            );
          }
        } else {
          debugPrint(
            'LILON AudioPlay | source=$source vocab_id=${resolvedWordId ?? ""} '
            'local_path=none byte_size=0 duration_ms=0 player_error=no_community_clip_for_word',
          );
        }
      }

      return await audio.speakUniversal(
        text: text,
        languageId: activeLanguageId,
        capabilities: activeSpeechCapabilities,
        audioClip: audioClip,
        slow: slow,
        speed: speed,
        preferDeviceTtsOverride: !_preferCommunityVoice,
      );
    } catch (e) {
      debugPrint('Audio playback error handled safely: $e');
      return AudioPlaybackResult(
        played: false,
        source: AudioPlaybackSource.unavailable,
        providerType: AudioVoiceProvider.unknown,
        message: 'Audio playback unavailable right now (check sound output device).',
      );
    } finally {
      isPlayingPronunciationNotifier.value = false;
    }
  }

  /// Allows tests to index loaded vocabulary cleanly without full asset bundle load.
  void indexVocabForHints(List<VocabItem> vocab) {
    wordHints.indexVocabulary(vocab);
  }

  Future<void> _loadActiveLanguageCurriculum() async {
    final langId = _profile.activeLanguageId;
    final installedPack = _installedPacks[langId];
    await curriculum.loadForLanguage(
      languageId: langId,
      installedPack: installedPack,
      packManager: packManager,
    );
    wordHints.indexVocabulary(curriculum.allVocab);

    final enrolled = _enrolledLanguages[langId];
    int restoredSection =
        enrolled?.lastSectionIndex ?? _profile.lastSectionIndex;
    if (_activeSession != null && _activeSession!.languageId == langId) {
      final idx = sectionIndexForUnit(_activeSession!.unitId);
      if (idx != null) restoredSection = idx;
    } else if (enrolled?.lastUnitId != null) {
      final idx = sectionIndexForUnit(enrolled!.lastUnitId!);
      if (idx != null) restoredSection = idx;
    } else if (_profile.lastUnitId != null) {
      final idx = sectionIndexForUnit(_profile.lastUnitId!);
      if (idx != null) restoredSection = idx;
    }

    if (curriculum.sections.isNotEmpty) {
      _selectedSectionIndex =
          restoredSection.clamp(0, curriculum.sections.length - 1);
    } else {
      _selectedSectionIndex = 0;
    }
  }

  Future<void> _reloadFromDb() async {
    _profile = await db.loadProfile();
    _enrolledLanguages = await db.loadEnrolledLanguages();
    _installedPacks = await db.loadInstalledLanguagePacks();

    // Ensure active language has an enrollment entry
    final activeLang = _profile.activeLanguageId;
    if (!_enrolledLanguages.containsKey(activeLang)) {
      final entry = EnrolledLanguage(
        languageId: activeLang,
        dialectId: _profile.activeDialectId,
        isPrimary: _profile.primaryLanguageId == activeLang,
        enrolledAt: DateTime.now().millisecondsSinceEpoch,
        lastSectionIndex: _profile.lastSectionIndex,
        lastUnitId: _profile.lastUnitId,
        totalXp: activeLang == 'es' ? _profile.totalXp : 0,
        totalAnswered: activeLang == 'es' ? _profile.totalAnswered : 0,
        totalCorrect: activeLang == 'es' ? _profile.totalCorrect : 0,
      );
      _enrolledLanguages[activeLang] = entry;
      await db.saveEnrolledLanguage(entry);
    }

    await _reloadLanguageScopedProgress(activeLang);
    _dailyActivities = await db.loadDailyActivities();
    _reconcileStreakOnLoad();
  }

  /// Loads ONLY the specified language's progress so languages NEVER mix!
  Future<void> _reloadLanguageScopedProgress(String languageId) async {
    _activeSession = await db.loadActiveLessonSession(languageId: languageId);
    _lessonProgress = await db.loadLessonProgress(languageId: languageId);
    _srsRecords = await db.loadSrsRecords(languageId: languageId);
    _seenWords = await db.loadSeenWords(languageId: languageId);
  }

  Future<void> setInterfaceLanguage(String code) async {
    _profile = _profile.copyWith(interfaceLanguage: code);
    await db.saveProfile(_profile);
    hapticLight();
    notifyListeners();
  }

  Future<void> setKnownLanguage(String code) async {
    _profile = _profile.copyWith(knownLanguage: code);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> completeOnboarding({
    required String interfaceLanguage,
    required String knownLanguage,
    required String learningLanguageId,
    required String dialectId,
    void Function(LanguagePackInstallProgress)? onPackProgress,
  }) async {
    final spec = LilonLanguageCatalog.byId(learningLanguageId);
    final chosenDialect = spec.dialectById(dialectId);

    // Install pack automatically if it's a verified downloadable/modular pack
    if (spec.hasInstallablePack && !isPackInstalled(spec.languageId)) {
      await installLanguagePack(
        spec.languageId,
        dialectId: chosenDialect.dialectId,
        onProgress: onPackProgress,
      );
    }

    // If user chose an in-development language, keep it bookmarked as enrolled
    // while activating a verified pack if needed; otherwise activate chosen language!
    final targetActiveId =
        spec.hasInstallablePack ? spec.languageId : 'es';
    final targetActiveSpec = LilonLanguageCatalog.byId(targetActiveId);
    final targetDialectId = spec.hasInstallablePack
        ? chosenDialect.dialectId
        : targetActiveSpec.dialects.first.dialectId;

    // Enroll the selected language
    final now = DateTime.now().millisecondsSinceEpoch;
    final selectedEnrollment = EnrolledLanguage(
      languageId: spec.languageId,
      dialectId: chosenDialect.dialectId,
      isPrimary: true,
      enrolledAt: now,
    );
    _enrolledLanguages[spec.languageId] = selectedEnrollment;
    await db.saveEnrolledLanguage(selectedEnrollment);

    if (targetActiveId != spec.languageId &&
        !_enrolledLanguages.containsKey(targetActiveId)) {
      final fallbackEnroll = EnrolledLanguage(
        languageId: targetActiveId,
        dialectId: targetDialectId,
        isPrimary: false,
        enrolledAt: now,
      );
      _enrolledLanguages[targetActiveId] = fallbackEnroll;
      await db.saveEnrolledLanguage(fallbackEnroll);
    }

    _profile = _profile.copyWith(
      interfaceLanguage: interfaceLanguage,
      knownLanguage: knownLanguage,
      activeLanguageId: targetActiveId,
      activeDialectId: targetDialectId,
      primaryLanguageId: spec.languageId,
      onboardingCompleted: true,
      ttsLocale: targetActiveId == 'es' ? targetDialectId : _profile.ttsLocale,
    );
    await db.saveProfile(_profile);

    await _reloadLanguageScopedProgress(targetActiveId);
    await _loadActiveLanguageCurriculum();
    audio.setActiveCapabilities(activeSpeechCapabilities);
    if (activeSpeechCapabilities.androidTtsAvailable &&
        activeSpeechCapabilities.ttsLocale != null) {
      await audio.setLocale(activeSpeechCapabilities.ttsLocale!);
    }
    notifyListeners();
  }

  /// Installs a verified modular language pack locally with SHA-256 verification.
  Future<InstalledLanguagePack> installLanguagePack(
    String languageId, {
    String? dialectId,
    void Function(LanguagePackInstallProgress progress)? onProgress,
  }) async {
    final spec = LilonLanguageCatalog.byId(languageId);
    final chosenDialect = spec.dialectById(dialectId);
    final installed = await packManager.installPack(
      course: spec,
      dialectId: chosenDialect.dialectId,
      onProgress: onProgress,
    );

    _installedPacks[languageId] = installed;
    await db.saveInstalledLanguagePack(installed);

    if (!_enrolledLanguages.containsKey(languageId)) {
      final enroll = EnrolledLanguage(
        languageId: languageId,
        dialectId: chosenDialect.dialectId,
        isPrimary: _enrolledLanguages.isEmpty,
        enrolledAt: DateTime.now().millisecondsSinceEpoch,
      );
      _enrolledLanguages[languageId] = enroll;
      await db.saveEnrolledLanguage(enroll);
    }

    notifyListeners();
    return installed;
  }

  /// Removes a downloaded language pack to free storage WITHOUT deleting any
  /// user progress, completed lessons, XP, or SRS records!
  Future<void> removeLanguagePack(String languageId) async {
    final spec = LilonLanguageCatalog.maybeById(languageId);
    if (spec?.isPrebundled == true) return; // Pre-bundled Spanish stays intact

    final pack = _installedPacks.remove(languageId);
    if (pack != null) {
      await packManager.removePackFiles(pack);
    }
    await db.deleteInstalledLanguagePack(languageId);

    // If the currently active pack was removed, switch cleanly back to Spanish
    if (_profile.activeLanguageId == languageId) {
      await switchLearningLanguage('es', dialectId: _profile.ttsLocale);
      return;
    }
    notifyListeners();
  }

  /// Switches the active learning language & dialect, preserving all previous
  /// language progress independently and lazily loading only the new pack.
  Future<void> switchLearningLanguage(
    String languageId, {
    String? dialectId,
  }) async {
    final spec = LilonLanguageCatalog.byId(languageId);
    final existingEnroll = _enrolledLanguages[languageId];
    final chosenDialect = spec.dialectById(
      dialectId ?? existingEnroll?.dialectId,
    );

    // Save current language's section index before switching away
    final prevLangId = _profile.activeLanguageId;
    final prevEnroll = _enrolledLanguages[prevLangId];
    if (prevEnroll != null) {
      final updatedPrev = prevEnroll.copyWith(
        lastSectionIndex: _selectedSectionIndex,
      );
      _enrolledLanguages[prevLangId] = updatedPrev;
      await db.saveEnrolledLanguage(updatedPrev);
    }

    // Create or update enrollment for target language
    final targetEnroll = (existingEnroll ??
            EnrolledLanguage(
              languageId: languageId,
              dialectId: chosenDialect.dialectId,
              isPrimary: _profile.primaryLanguageId == languageId,
              enrolledAt: DateTime.now().millisecondsSinceEpoch,
            ))
        .copyWith(dialectId: chosenDialect.dialectId);
    _enrolledLanguages[languageId] = targetEnroll;
    await db.saveEnrolledLanguage(targetEnroll);

    _profile = _profile.copyWith(
      activeLanguageId: languageId,
      activeDialectId: chosenDialect.dialectId,
      lastSectionIndex: targetEnroll.lastSectionIndex,
      lastUnitId: targetEnroll.lastUnitId,
      ttsLocale: languageId == 'es' ? chosenDialect.dialectId : _profile.ttsLocale,
    );
    await db.saveProfile(_profile);

    await _reloadLanguageScopedProgress(languageId);
    await _loadActiveLanguageCurriculum();
    try {
      await communityCatalog.loadLocalRecordings(languageId);
      if (await communityCatalog.isVoiceBannerDismissed(languageId)) {
        _dismissedVoiceBanners.add(languageId);
      }
    } catch (_) {}
    audio.setActiveCapabilities(activeSpeechCapabilities);

    if (activeSpeechCapabilities.androidTtsAvailable &&
        activeSpeechCapabilities.ttsLocale != null) {
      await audio.setLocale(activeSpeechCapabilities.ttsLocale!);
    }
    hapticLight();
    notifyListeners();
  }

  Future<void> setPrimaryLanguage(String languageId) async {
    _profile = _profile.copyWith(primaryLanguageId: languageId);
    await db.saveProfile(_profile);

    for (final entry in _enrolledLanguages.entries.toList()) {
      final updated = entry.value.copyWith(
        isPrimary: entry.key == languageId,
      );
      _enrolledLanguages[entry.key] = updated;
      await db.saveEnrolledLanguage(updated);
    }
    hapticLight();
    notifyListeners();
  }

  int? sectionIndexForUnit(String unitId) {
    for (int i = 0; i < curriculum.sections.length; i++) {
      if (curriculum.sections[i].units.any((u) => u.id == unitId)) {
        return i;
      }
    }
    return null;
  }

  /// Returns true if this vocabulary word has already been completed in the
  /// active learning language (`seen_words` table).
  bool isWordSeen(String word) {
    final key = WordHintLookup.normalizeKey(word);
    if (key.isEmpty) return true;
    return _seenWords.containsKey(key);
  }

  /// Marks all vocabulary words taught/practiced in a completed lesson as seen
  /// for the active learning language.
  Future<void> markLessonWordsSeen(CurriculumUnit unit, Lesson lesson) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final langId = _profile.activeLanguageId;
    final teachCards = LessonVocabHelper.buildTeachCards(unit, lesson);
    final toSave = <SeenWord>[];

    void addTokens(String targetText, String vocabId) {
      final fullKey = WordHintLookup.normalizeKey(targetText);
      if (fullKey.isNotEmpty && !_seenWords.containsKey(fullKey)) {
        final sw = SeenWord(
          wordKey: fullKey,
          languageId: langId,
          vocabId: vocabId,
          seenAt: now,
        );
        _seenWords[fullKey] = sw;
        toSave.add(sw);
      }
      for (final token in WordHintLookup.extractWordKeys(targetText)) {
        if (token.length >= 3 && !_seenWords.containsKey(token)) {
          final sw = SeenWord(
            wordKey: token,
            languageId: langId,
            vocabId: vocabId,
            seenAt: now,
          );
          _seenWords[token] = sw;
          toSave.add(sw);
        }
      }
    }

    for (final card in teachCards) {
      addTokens(card.vocab.spanish, card.vocab.id);
    }
    for (final ex in lesson.exercises) {
      if (ex.audioText.isNotEmpty) {
        addTokens(ex.audioText, ex.vocabId);
      }
      for (final pair in ex.pairs) {
        addTokens(pair.spanish, ex.vocabId);
      }
    }

    await db.saveSeenWordsBatch(toSave);
    notifyListeners();
  }

  Future<void> markWordKeySeen(String word, {String vocabId = ''}) async {
    final key = WordHintLookup.normalizeKey(word);
    if (key.isEmpty || _seenWords.containsKey(key)) return;
    final sw = SeenWord(
      wordKey: key,
      languageId: _profile.activeLanguageId,
      vocabId: vocabId,
      seenAt: DateTime.now().millisecondsSinceEpoch,
    );
    _seenWords[key] = sw;
    await db.saveSeenWordsBatch([sw]);
    notifyListeners();
  }

  Future<void> dismissHintNudge() async {
    if (_profile.hintNudgeDismissed) return;
    _profile = _profile.copyWith(hintNudgeDismissed: true);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> setProfileAvatar(String avatarId) async {
    _profile = _profile.copyWith(avatarId: avatarId);
    await db.saveProfile(_profile);
    hapticLight();
    notifyListeners();
  }

  /// Gentle Streak Freeze protection: if the user missed exactly 1 day and has
  /// a Streak Freeze available, automatically preserve their streak!
  void _reconcileStreakOnLoad({DateTime? nowOverride}) {
    final last = _profile.lastActiveDate;
    if (last == null || _profile.currentStreak <= 0) return;

    final now = nowOverride ?? DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final lastDate = _parseDate(last);
    if (lastDate == null) return;

    final dayGap = todayDate.difference(lastDate).inDays;
    if (dayGap <= 1) {
      return;
    }

    if (dayGap == 2 && _profile.streakFreezes > 0) {
      final yesterdayKey = _formatDate(
        todayDate.subtract(const Duration(days: 1)),
      );
      _profile = _profile.copyWith(
        streakFreezes: _profile.streakFreezes - 1,
        lastActiveDate: yesterdayKey,
        lastFreezeUsedDate: yesterdayKey,
      );
      _streakFreezeNotice =
          'Streak Freeze protected your ${_profile.currentStreak}-day streak! (${_profile.streakFreezes} left)';
      db.saveProfile(_profile);
      return;
    }

    _profile = _profile.copyWith(currentStreak: 0);
    db.saveProfile(_profile);
  }

  @visibleForTesting
  void reconcileStreakForTest({
    required UserProfile profile,
    DateTime? nowOverride,
  }) {
    _profile = profile;
    _streakFreezeNotice = null;
    _reconcileStreakOnLoad(nowOverride: nowOverride);
  }

  void dismissStreakFreezeNotice() {
    _streakFreezeNotice = null;
    notifyListeners();
  }

  void selectSection(int index) {
    if (index < 0 || index >= curriculum.sections.length) return;
    _selectedSectionIndex = index;
    final firstUnitId = curriculum.sections[index].units.isNotEmpty
        ? curriculum.sections[index].units.first.id
        : _profile.lastUnitId;
    _profile = _profile.copyWith(
      lastSectionIndex: index,
      lastUnitId: firstUnitId,
    );
    db.saveProfile(_profile);

    final enrolled = _enrolledLanguages[_profile.activeLanguageId];
    if (enrolled != null) {
      final updated = enrolled.copyWith(
        lastSectionIndex: index,
        lastUnitId: firstUnitId,
      );
      _enrolledLanguages[_profile.activeLanguageId] = updated;
      db.saveEnrolledLanguage(updated);
    }

    hapticLight();
    notifyListeners();
  }

  Future<void> rememberActiveUnit(String unitId) async {
    final secIdx = sectionIndexForUnit(unitId) ?? _selectedSectionIndex;
    _selectedSectionIndex = secIdx;
    _profile = _profile.copyWith(
      lastSectionIndex: secIdx,
      lastUnitId: unitId,
    );
    await db.saveProfile(_profile);

    final enrolled = _enrolledLanguages[_profile.activeLanguageId];
    if (enrolled != null) {
      final updated = enrolled.copyWith(
        lastSectionIndex: secIdx,
        lastUnitId: unitId,
      );
      _enrolledLanguages[_profile.activeLanguageId] = updated;
      await db.saveEnrolledLanguage(updated);
    }
  }

  Future<void> saveActiveSession(ActiveLessonSession session) async {
    final scoped = ActiveLessonSession(
      languageId: _profile.activeLanguageId,
      unitId: session.unitId,
      lessonId: session.lessonId,
      phase: session.phase,
      currentIndex: session.currentIndex,
      answeredCorrectly: session.answeredCorrectly,
      answeredIncorrectly: session.answeredIncorrectly,
      retryExerciseIds: session.retryExerciseIds,
      sessionXpEarned: session.sessionXpEarned,
      lastUpdated: session.lastUpdated,
    );
    _activeSession = scoped;
    final secIdx = sectionIndexForUnit(scoped.unitId) ?? _selectedSectionIndex;
    _selectedSectionIndex = secIdx;
    _profile = _profile.copyWith(
      lastSectionIndex: secIdx,
      lastUnitId: scoped.unitId,
    );
    await db.saveActiveLessonSession(scoped);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> clearActiveSession() async {
    if (_activeSession == null) return;
    _activeSession = null;
    await db.clearActiveLessonSession();
    notifyListeners();
  }

  void hapticLight() {
    if (_profile.hapticsEnabled && PlatformSupport.supportsHaptics) {
      HapticFeedback.lightImpact();
    }
  }

  void hapticMedium() {
    if (_profile.hapticsEnabled && PlatformSupport.supportsHaptics) {
      HapticFeedback.mediumImpact();
    }
  }

  void hapticHeavy() {
    if (_profile.hapticsEnabled && PlatformSupport.supportsHaptics) {
      HapticFeedback.heavyImpact();
    }
  }

  bool isLessonCompleted(String lessonId) {
    return (_lessonProgress[lessonId]?.completedCount ?? 0) > 0;
  }

  bool isLessonInProgress(String lessonId) {
    return _activeSession?.lessonId == lessonId &&
        _activeSession?.languageId == _profile.activeLanguageId;
  }

  double unitCompletionRatio(CurriculumUnit unit) {
    if (unit.lessons.isEmpty) return 0;
    final done = unit.lessons.where((l) => isLessonCompleted(l.id)).length;
    return done / unit.lessons.length;
  }

  int masteryLevelFor(String vocabId) {
    return _srsRecords[vocabId]?.masteryLevel ?? 0;
  }

  /// Finds either the active mid-lesson checkpoint or the very next unfinished
  /// lesson in the current section.
  (CurriculumUnit, Lesson, bool isResume)? nextRecommendedLesson() {
    if (_activeSession != null &&
        _activeSession!.languageId == _profile.activeLanguageId) {
      final u = curriculum.unitById(_activeSession!.unitId);
      final l = curriculum.lessonById(_activeSession!.lessonId);
      if (u != null && l != null) return (u, l, true);
    }

    final sec = currentSection;
    if (sec != null) {
      for (final u in sec.units) {
        for (final l in u.lessons) {
          if (!isLessonCompleted(l.id)) return (u, l, false);
        }
      }
      if (sec.units.isNotEmpty && sec.units.first.lessons.isNotEmpty) {
        return (sec.units.first, sec.units.first.lessons.first, false);
      }
    }
    return null;
  }

  List<VocabItem> getDueSrsVocab({int limit = 20}) {
    final dueRecords =
        _srsRecords.values.where((r) => r.isDue || r.isWeak).toList();
    dueRecords.sort((a, b) {
      if (a.isWeak != b.isWeak) return a.isWeak ? -1 : 1;
      if (a.wrongCount != b.wrongCount) {
        return b.wrongCount.compareTo(a.wrongCount);
      }
      return a.nextReviewAt.compareTo(b.nextReviewAt);
    });

    final result = <VocabItem>[];
    for (final rec in dueRecords) {
      final item = curriculum.vocabById(rec.vocabId);
      if (item != null) {
        result.add(item);
        if (result.length >= limit) break;
      }
    }
    return result;
  }

  List<VocabItem> getPracticeVocabPool({int count = 12, String? cefrFilter}) {
    final pool = <VocabItem>[];
    final seen = <String>{};

    for (final item in getDueSrsVocab(limit: count)) {
      if (cefrFilter == null || item.cefr == cefrFilter) {
        if (seen.add(item.id)) pool.add(item);
      }
    }

    if (pool.length < count) {
      for (final item in curriculum.allVocab) {
        if (cefrFilter != null && item.cefr != cefrFilter) continue;
        if (seen.add(item.id)) {
          pool.add(item);
          if (pool.length >= count) break;
        }
      }
    }
    return pool;
  }

  Future<void> recordExerciseAnswer({
    required bool isCorrect,
    String? vocabId,
    String? unitId,
  }) async {
    _profile = _profile.copyWith(
      totalAnswered: _profile.totalAnswered + 1,
      totalCorrect: _profile.totalCorrect + (isCorrect ? 1 : 0),
    );
    await db.saveProfile(_profile);

    final enrolled = _enrolledLanguages[_profile.activeLanguageId];
    if (enrolled != null) {
      final updated = enrolled.copyWith(
        totalAnswered: enrolled.totalAnswered + 1,
        totalCorrect: enrolled.totalCorrect + (isCorrect ? 1 : 0),
      );
      _enrolledLanguages[_profile.activeLanguageId] = updated;
      await db.saveEnrolledLanguage(updated);
    }

    if (vocabId != null && vocabId.isNotEmpty) {
      await recordSrsQuality(
        vocabId: vocabId,
        unitId: unitId ?? curriculum.vocabById(vocabId)?.unitId ?? '',
        quality: isCorrect ? 4 : 1,
      );
    }
    notifyListeners();
  }

  Future<void> recordSrsQuality({
    required String vocabId,
    required String unitId,
    required int quality,
  }) async {
    final existing = _srsRecords[vocabId] ??
        SrsRecord(
          vocabId: vocabId,
          languageId: _profile.activeLanguageId,
          unitId: unitId,
          nextReviewAt: DateTime.now().millisecondsSinceEpoch,
        );
    final updated = existing.applyReview(quality);
    _srsRecords[vocabId] = updated;
    await db.saveSrsRecord(updated);
    notifyListeners();
  }

  Future<void> awardPracticeXp(int xp) async {
    await _addXpAndStreak(xp: xp, incrementLessonCount: false);
    notifyListeners();
  }

  Future<void> completeLesson({
    required Lesson lesson,
    required double accuracy,
    required int earnedXp,
    CurriculumUnit? unitOverride,
  }) async {
    final langId = _profile.activeLanguageId;
    final existing = _lessonProgress[lesson.id];
    final updated = LessonProgress(
      lessonId: lesson.id,
      languageId: langId,
      completedCount: (existing?.completedCount ?? 0) + 1,
      bestAccuracy: existing == null
          ? accuracy
          : (accuracy > existing.bestAccuracy ? accuracy : existing.bestAccuracy),
      lastCompletedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _lessonProgress[lesson.id] = updated;
    await db.saveLessonProgress(updated);

    final unit = unitOverride ?? curriculum.unitById(lesson.unitId);
    if (unit != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final newSeeds = <SrsRecord>[];
      for (final v in unit.vocabulary) {
        if (!_srsRecords.containsKey(v.id)) {
          final seed = SrsRecord(
            vocabId: v.id,
            languageId: langId,
            unitId: unit.id,
            repetitions: 1,
            intervalDays: 1,
            correctCount: 1,
            nextReviewAt: now + const Duration(hours: 12).inMilliseconds,
          );
          _srsRecords[v.id] = seed;
          newSeeds.add(seed);
        }
      }
      await db.saveSrsRecordsBatch(newSeeds);
      await markLessonWordsSeen(unit, lesson);
    }

    await _addXpAndStreak(xp: earnedXp, incrementLessonCount: true);

    if (_activeSession?.lessonId == lesson.id) {
      _activeSession = null;
      await db.clearActiveLessonSession();
    }

    notifyListeners();
  }

  Future<void> _addXpAndStreak({
    required int xp,
    required bool incrementLessonCount,
  }) async {
    final today = todayKey;
    final yesterday = _formatDate(
      DateTime.now().subtract(const Duration(days: 1)),
    );

    int newStreak = _profile.currentStreak;
    if (_profile.lastActiveDate != today) {
      if (_profile.lastActiveDate == yesterday) {
        newStreak = _profile.currentStreak + 1;
      } else {
        newStreak = 1;
      }
    } else if (newStreak == 0) {
      newStreak = 1;
    }

    final newLongest =
        newStreak > _profile.longestStreak ? newStreak : _profile.longestStreak;

    int freezes = _profile.streakFreezes;
    if (newStreak > 0 &&
        newStreak % 7 == 0 &&
        _profile.lastActiveDate != today &&
        freezes < 2) {
      freezes = (freezes + 1).clamp(0, 2);
    }

    _profile = _profile.copyWith(
      totalXp: _profile.totalXp + xp,
      currentStreak: newStreak,
      longestStreak: newLongest,
      lastActiveDate: today,
      streakFreezes: freezes,
    );
    await db.saveProfile(_profile);

    // Track independent XP inside the active language enrollment too
    final enrolled = _enrolledLanguages[_profile.activeLanguageId];
    if (enrolled != null) {
      final updatedEnroll = enrolled.copyWith(totalXp: enrolled.totalXp + xp);
      _enrolledLanguages[_profile.activeLanguageId] = updatedEnroll;
      await db.saveEnrolledLanguage(updatedEnroll);
    }

    final prevDay = _dailyActivities[today];
    final updatedDay = DailyActivity(
      date: today,
      xp: (prevDay?.xp ?? 0) + xp,
      lessonsCompleted:
          (prevDay?.lessonsCompleted ?? 0) + (incrementLessonCount ? 1 : 0),
    );
    _dailyActivities[today] = updatedDay;
    await db.saveDailyActivity(updatedDay);
  }

  Future<void> toggleDarkMode(bool value) async {
    _profile = _profile.copyWith(darkMode: value);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> setTtsLocale(String locale) async {
    _profile = _profile.copyWith(
      ttsLocale: locale,
      activeDialectId:
          _profile.activeLanguageId == 'es' ? locale : _profile.activeDialectId,
    );
    await db.saveProfile(_profile);
    await audio.setLocale(locale);
    notifyListeners();
  }

  void setSpeechProviderPreference(SpeechProviderPreference pref) {
    audio.setProviderPreference(pref);
    notifyListeners();
  }

  void setPreferredAndroidVoice(String languageId, String? voiceName) {
    audio.setSelectedAndroidVoice(languageId, voiceName);
    notifyListeners();
  }

  void setPreferredCloudVoice(String languageId, String? voiceName) {
    audio.setSelectedCloudVoice(languageId, voiceName);
    notifyListeners();
  }

  void configureGoogleCloudTts(CloudTtsConfig config) {
    audio.configureCloudTts(config);
    notifyListeners();
  }

  Future<bool> openAndroidVoiceDataSettings() =>
      audio.openInstallAndroidVoiceData();

  /// Speaks a verified sample sentence for the active language so learners can
  /// preview available Google Android / Cloud / Offline voices directly.
  Future<AudioPlaybackResult> testActiveVoice() async {
    final langId = _profile.activeLanguageId;
    final sampleText = switch (langId) {
      'ne' => 'नमस्ते, तपाईंलाई कस्तो छ?',
      'es' => '¡Hola! ¿Cómo estás hoy?',
      'en' => 'Hello, welcome to LILON.',
      'hi' => 'नमस्ते, आप कैसे हैं?',
      'zh' => '你好，很高兴认识你。',
      _ => curriculum.allVocab.isNotEmpty
          ? curriculum.allVocab.first.spanish
          : activeCourse.nativeName,
    };
    final sampleClip = curriculum.allVocab.isNotEmpty
        ? curriculum.allVocab.first.audio
        : null;
    return audio.speakUniversal(
      text: sampleText,
      languageId: langId,
      capabilities: activeSpeechCapabilities,
      audioClip: (langId == 'maithili' || langId == 'nepal_bhasa')
          ? sampleClip
          : null,
    );
  }

  Future<void> toggleHaptics(bool value) async {
    _profile = _profile.copyWith(hapticsEnabled: value);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<void> setDailyGoal(int xp) async {
    _profile = _profile.copyWith(dailyGoalXp: xp);
    await db.saveProfile(_profile);
    notifyListeners();
  }

  Future<String> exportBackupJson() => db.exportBackupJson();
  Future<String> saveBackupFile() => db.saveBackupToFile();
  Future<List<File>> listBackupFiles() => db.listLocalBackupFiles();

  Future<void> importBackupJson(String jsonString) async {
    await db.importBackupJson(jsonString);
    await _reloadFromDb();
    await _loadActiveLanguageCurriculum();
    if (activeSpeechCapabilities.ttsVerified) {
      await audio.setLocale(
        activeSpeechCapabilities.ttsLocale ?? _profile.ttsLocale,
      );
    }
    notifyListeners();
  }

  Future<void> resetAllProgress() async {
    await db.resetAllProgress();
    await _reloadFromDb();
    await _loadActiveLanguageCurriculum();
    notifyListeners();
  }

  @override
  void dispose() {
    isPlayingPronunciationNotifier.dispose();
    audio.dispose();
    super.dispose();
  }

  static String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseDate(String raw) {
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }
}
