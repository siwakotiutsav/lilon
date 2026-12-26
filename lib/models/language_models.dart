/// Core multilingual architecture models for LILON (Learn Indigenous Languages
/// of Nepal), cleanly separating:
/// 1. Interface language (UI labels & explanations)
/// 2. Known language (what the learner understands)
/// 3. Learning language + dialect/variety (what the learner is studying)
library;

enum CourseAvailability {
  available,
  beginnerAvailable,
  inDevelopment,
  communityNeeded,
}

enum ContentVerificationStatus {
  imported,
  sourceChecked,
  linguistReviewRequired,
  nativeSpeakerVerified,
  unverified,
  underReview,
  verified,
  published;

  String get displayLabel => switch (this) {
        ContentVerificationStatus.imported => 'Imported',
        ContentVerificationStatus.sourceChecked => 'Source-Checked',
        ContentVerificationStatus.linguistReviewRequired =>
          'Source-Checked • Awaiting Native Review',
        ContentVerificationStatus.nativeSpeakerVerified =>
          'Native-Speaker Verified',
        ContentVerificationStatus.unverified => 'Unverified',
        ContentVerificationStatus.underReview => 'Under Review',
        ContentVerificationStatus.verified => 'Verified',
        ContentVerificationStatus.published => 'Published',
      };

  static ContentVerificationStatus fromWire(String raw) {
    switch (raw.trim().toUpperCase()) {
      case 'PUBLISHED':
        return ContentVerificationStatus.published;
      case 'NATIVE_SPEAKER_VERIFIED':
        return ContentVerificationStatus.nativeSpeakerVerified;
      case 'VERIFIED':
        return ContentVerificationStatus.verified;
      case 'SOURCE_CHECKED':
        return ContentVerificationStatus.sourceChecked;
      case 'LINGUIST_REVIEW_REQUIRED':
        return ContentVerificationStatus.linguistReviewRequired;
      case 'UNDER_REVIEW':
        return ContentVerificationStatus.underReview;
      case 'IMPORTED':
        return ContentVerificationStatus.imported;
      default:
        return ContentVerificationStatus.unverified;
    }
  }
}

enum CulturalClothingPack {
  neutral(
    id: 'neutral',
    displayName: 'LILON Neutral Attire',
    verifiedReference:
        'Standard LILON educational attire used whenever a language variety does not yet have community-verified traditional dress.',
  ),
  tamang(
    id: 'tamang',
    displayName: 'Tamang-Inspired Attire',
    verifiedReference:
        'Inspired by Tamang traditional dress (Bhangra cross-wrap & cap; Cholo, Phariya/Syama striped apron & Hangpa shawl) worn during Sonam Lhosar and community gatherings.',
  ),
  newar(
    id: 'newar',
    displayName: 'Newar-Inspired Attire',
    verifiedReference:
        'Inspired by Kathmandu Valley Newar traditional dress (Haku Patasi black sari with crimson border & Chaubandi Cholo; Tapalan tunic, vest & Bhadgaunle topi).',
  ),
  gurung(
    id: 'gurung',
    displayName: 'Gurung (Tamu)-Inspired Attire',
    verifiedReference:
        'Inspired by Tamu (Gurung) traditional attire (Ghalek diagonal patterned shawl over Chaubandi Cholo & Phariya; Bhangra cross-wrap, Bhoto & Kachhad).',
  ),
  magar(
    id: 'magar',
    displayName: 'Magar-Inspired Attire',
    verifiedReference:
        'Inspired by Magar traditional hill attire (Ghalek, Gunyo Cholo & Patuka sash; Bhangra, Bhoto & Kachhad). Regional Magar varieties (Dhut, Kham, Kaike) have distinct dress traditions.',
  ),
  limbu(
    id: 'limbu',
    displayName: 'Limbu (Yakthung)-Inspired Attire',
    verifiedReference:
        'Inspired by Kirat-Yakthung Limbu traditional dress (Dhaka-trimmed Mekhli tunic & Phai waist sash; Taga tunic & Dhaka topi) worn during Chasok Tangnam.',
  ),
  maithili(
    id: 'maithili',
    displayName: 'Mithila-Inspired Attire',
    verifiedReference:
        'Inspired by Mithila traditional attire (border-accented Maithili sari; Kurta & ceremonial Paag headgear symbolizing honor and scholarship).',
  ),
  tharuDangaura(
    id: 'tharu_dangaura',
    displayName: 'Dangaura Tharu-Inspired Attire',
    verifiedReference:
        'Inspired specifically by Dangaura Tharu traditional dress (embroidered Choliya & Lehenga; white Dhoti/Kurta). Other Tharu communities (Rana, Chitwan, Eastern) have distinct dress and use neutral attire until verified.',
  );

  final String id;
  final String displayName;
  final String verifiedReference;

  const CulturalClothingPack({
    required this.id,
    required this.displayName,
    required this.verifiedReference,
  });

  static CulturalClothingPack fromId(String id) {
    for (final pack in values) {
      if (pack.id == id) return pack;
    }
    return CulturalClothingPack.neutral;
  }
}

class InterfaceLanguage {
  final String code;
  final String name;
  final String nativeName;
  final bool builtIn;

  const InterfaceLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
    this.builtIn = false,
  });
}

/// Explicitly distinguishes the provenance of every pronunciation audio entry
/// so synthetic speech is NEVER mislabeled as a human native-speaker recording.
enum AudioVoiceProvider {
  humanRecording('HUMAN_RECORDING'),
  googleAndroidTts('GOOGLE_ANDROID_TTS'),
  googleCloudTts('GOOGLE_CLOUD_TTS'),
  openSourceTts('OPEN_SOURCE_TTS'),
  unknown('UNKNOWN');

  final String wire;
  const AudioVoiceProvider(this.wire);

  static AudioVoiceProvider fromWire(String? value, {bool isSynthetic = false}) {
    switch ((value ?? '').toUpperCase()) {
      case 'HUMAN_RECORDING':
        return isSynthetic ? AudioVoiceProvider.openSourceTts : AudioVoiceProvider.humanRecording;
      case 'GOOGLE_ANDROID_TTS':
        return AudioVoiceProvider.googleAndroidTts;
      case 'GOOGLE_CLOUD_TTS':
        return AudioVoiceProvider.googleCloudTts;
      case 'OPEN_SOURCE_TTS':
        return AudioVoiceProvider.openSourceTts;
      default:
        return isSynthetic
            ? AudioVoiceProvider.openSourceTts
            : AudioVoiceProvider.unknown;
    }
  }
}

/// Structured per-word / per-sentence pronunciation audio metadata.
/// Every audio asset explicitly declares its language, dialect, source,
/// voice provider, model version, license, and verification status.
class AudioClipMetadata {
  final String languageId;
  final String dialect;
  final String wordId;
  final String text;
  final String? audioSource;
  final AudioVoiceProvider voiceProvider;
  final String? voiceIdentifier;
  final String? audioPath;
  final String? ttsModel;
  final String? modelVersion;
  final bool isSynthetic;
  final bool voiceVerified;
  final bool audioAvailable;
  final String license;
  final String verificationStatus; // 'verified' | 'experimental' | 'AWAITING_NATIVE_REVIEW' | 'pending' | 'unavailable'

  const AudioClipMetadata({
    required this.languageId,
    required this.dialect,
    required this.wordId,
    required this.text,
    this.audioSource,
    this.voiceProvider = AudioVoiceProvider.unknown,
    this.voiceIdentifier,
    this.audioPath,
    this.ttsModel,
    this.modelVersion,
    this.isSynthetic = false,
    this.voiceVerified = false,
    this.audioAvailable = false,
    this.license = '',
    this.verificationStatus = 'pending',
  });

  /// Guarantees synthetic speech is never treated as a human native recording.
  bool get isVerifiedHumanRecording =>
      !isSynthetic &&
      voiceVerified &&
      (voiceProvider == AudioVoiceProvider.humanRecording ||
          voiceProvider == AudioVoiceProvider.unknown);

  AudioVoiceProvider get effectiveProvider {
    if (voiceProvider != AudioVoiceProvider.unknown) {
      if (isSynthetic && voiceProvider == AudioVoiceProvider.humanRecording) {
        return AudioVoiceProvider.openSourceTts;
      }
      return voiceProvider;
    }
    if (isSynthetic) return AudioVoiceProvider.openSourceTts;
    if (voiceVerified && audioAvailable) {
      return AudioVoiceProvider.humanRecording;
    }
    return AudioVoiceProvider.unknown;
  }

  Map<String, dynamic> toJson() => {
        'language_id': languageId,
        'dialect': dialect,
        'word_id': wordId,
        'text': text,
        'audio_source': audioSource,
        'voice_provider': effectiveProvider.wire,
        'voice_identifier': voiceIdentifier ?? ttsModel,
        'audio_path': audioPath,
        'tts_model': ttsModel,
        'model_version': modelVersion,
        'is_synthetic': isSynthetic,
        'voice_verified': voiceVerified,
        'audio_available': audioAvailable,
        'license': license,
        'verification_status': verificationStatus,
      };

  factory AudioClipMetadata.fromJson(Map<String, dynamic> json) {
    final synthetic = (json['is_synthetic'] as bool?) ?? false;
    final verified = (json['voice_verified'] as bool?) ?? false;
    final rawProvider = json['voice_provider'] as String?;
    final resolvedProvider = rawProvider != null
        ? AudioVoiceProvider.fromWire(rawProvider, isSynthetic: synthetic)
        : (synthetic
            ? AudioVoiceProvider.openSourceTts
            : (verified
                ? AudioVoiceProvider.humanRecording
                : AudioVoiceProvider.unknown));
    return AudioClipMetadata(
      languageId: (json['language_id'] as String?) ?? '',
      dialect: (json['dialect'] as String?) ?? '',
      wordId: (json['word_id'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      audioSource: json['audio_source'] as String?,
      voiceProvider: resolvedProvider,
      voiceIdentifier:
          (json['voice_identifier'] as String?) ?? (json['tts_model'] as String?),
      audioPath: json['audio_path'] as String?,
      ttsModel: json['tts_model'] as String?,
      modelVersion: json['model_version'] as String?,
      isSynthetic: synthetic,
      voiceVerified: verified,
      audioAvailable: (json['audio_available'] as bool?) ?? false,
      license: (json['license'] as String?) ?? '',
      verificationStatus: (json['verification_status'] as String?) ?? 'pending',
    );
  }
}

/// Verified per-language & per-dialect speech capability registry separating
/// Native Audio, Offline TTS (`sherpa-onnx`), Android System TTS, Optional
/// Online TTS, ASR (`sherpa-onnx` Whisper), and Pronunciation Assessment.
/// Features marked false MUST be gracefully disabled in the UI.
class SpeechCapabilities {
  final String language;
  final String dialect;
  final bool textLessons;
  final bool nativeAudio;
  final bool offlineTtsAvailable;
  final bool androidTtsAvailable;
  final bool onlineTtsAvailable;
  final bool ttsVerified;
  final bool asrVerified;
  final bool pronunciationScoringVerified;
  final bool modelDownloadRequired;
  final String? recommendedAsrModel;
  final String? recommendedTtsModelId;
  final String? ttsModelSource;
  final String? ttsModelLicense;
  final int ttsModelSizeBytes;
  final String ttsModelStatus; // 'WORKING' | 'EXPERIMENTAL' | 'NATIVE REVIEW REQUIRED' | 'UNAVAILABLE'
  final String asrStatus; // 'WORKING' | 'EXPERIMENTAL' | 'UNAVAILABLE'
  final String verificationStatus; // 'verified', 'experimental', 'pending', 'unsupported'
  final String? ttsLocale;
  final String? asrLanguageCode;
  final String notes;

  const SpeechCapabilities({
    required this.language,
    required this.dialect,
    required this.textLessons,
    required this.nativeAudio,
    this.offlineTtsAvailable = false,
    this.androidTtsAvailable = false,
    this.onlineTtsAvailable = false,
    required this.ttsVerified,
    required this.asrVerified,
    required this.pronunciationScoringVerified,
    this.modelDownloadRequired = false,
    this.recommendedAsrModel,
    this.recommendedTtsModelId,
    this.ttsModelSource,
    this.ttsModelLicense,
    this.ttsModelSizeBytes = 0,
    this.ttsModelStatus = 'UNAVAILABLE',
    this.asrStatus = 'UNAVAILABLE',
    this.verificationStatus = 'pending',
    this.ttsLocale,
    this.asrLanguageCode,
    this.notes = '',
  });

  bool get hasAnyValidatedAudio =>
      nativeAudio || offlineTtsAvailable || androidTtsAvailable || ttsVerified;

  String get ttsModelSizeLabel {
    if (ttsModelSizeBytes <= 0) return 'N/A';
    return '${(ttsModelSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toJson() => {
        'language_id': language,
        'dialect': dialect,
        'text_lessons': textLessons,
        'native_audio_available': nativeAudio,
        'offline_tts_available': offlineTtsAvailable,
        'android_tts_available': androidTtsAvailable,
        'online_tts_available': onlineTtsAvailable,
        'tts_supported': ttsVerified,
        'asr_supported': asrVerified,
        'pronunciation_scoring': pronunciationScoringVerified,
        'model_download_required': modelDownloadRequired,
        'recommended_asr_model': recommendedAsrModel,
        'recommended_tts_model': recommendedTtsModelId,
        'tts_model_source': ttsModelSource,
        'tts_model_license': ttsModelLicense,
        'tts_model_size_bytes': ttsModelSizeBytes,
        'tts_model_status': ttsModelStatus,
        'asr_status': asrStatus,
        'verification_status': verificationStatus,
        'tts_locale': ttsLocale,
        'asr_language_code': asrLanguageCode,
        'notes': notes,
      };

  factory SpeechCapabilities.fromJson(Map<String, dynamic> json) {
    return SpeechCapabilities(
      language: (json['language_id'] as String?) ??
          (json['language'] as String?) ??
          '',
      dialect: (json['dialect'] as String?) ?? '',
      textLessons: (json['text_lessons'] as bool?) ?? false,
      nativeAudio: (json['native_audio_available'] as bool?) ??
          (json['native_audio'] as bool?) ??
          false,
      offlineTtsAvailable: (json['offline_tts_available'] as bool?) ?? false,
      androidTtsAvailable: (json['android_tts_available'] as bool?) ?? false,
      onlineTtsAvailable: (json['online_tts_available'] as bool?) ?? false,
      ttsVerified: (json['tts_supported'] as bool?) ??
          (json['tts_verified'] as bool?) ??
          false,
      asrVerified: (json['asr_supported'] as bool?) ??
          (json['asr_verified'] as bool?) ??
          false,
      pronunciationScoringVerified:
          (json['pronunciation_scoring'] as bool?) ??
              (json['pronunciation_scoring_verified'] as bool?) ??
              false,
      modelDownloadRequired: (json['model_download_required'] as bool?) ?? false,
      recommendedAsrModel: json['recommended_asr_model'] as String?,
      recommendedTtsModelId: json['recommended_tts_model'] as String?,
      ttsModelSource: json['tts_model_source'] as String?,
      ttsModelLicense: json['tts_model_license'] as String?,
      ttsModelSizeBytes: (json['tts_model_size_bytes'] as int?) ?? 0,
      ttsModelStatus: (json['tts_model_status'] as String?) ?? 'UNAVAILABLE',
      asrStatus: (json['asr_status'] as String?) ?? 'UNAVAILABLE',
      verificationStatus: (json['verification_status'] as String?) ?? 'pending',
      ttsLocale: json['tts_locale'] as String?,
      asrLanguageCode: json['asr_language_code'] as String?,
      notes: (json['notes'] as String?) ?? '',
    );
  }
}

/// Distinct dialect or regional variety stored separately from the parent
/// language identifier so distinct varieties are never conflated.
class DialectVariety {
  final String dialectId;
  final String name;
  final String nativeName;
  final String region;
  final CulturalClothingPack clothingPack;
  final SpeechCapabilities capabilities;

  const DialectVariety({
    required this.dialectId,
    required this.name,
    required this.nativeName,
    required this.region,
    required this.clothingPack,
    required this.capabilities,
  });
}

class LanguageSourceAttribution {
  final String sourceId;
  final String name;
  final String url;
  final String license;
  final ContentVerificationStatus status;
  final String suitabilityNotes;

  const LanguageSourceAttribution({
    required this.sourceId,
    required this.name,
    required this.url,
    required this.license,
    required this.status,
    required this.suitabilityNotes,
  });
}

class LanguageCourseSpec {
  final String languageId;
  final String isoCode;
  final String name;
  final String nativeName;
  final String writingSystem;
  final String regionSummary;
  final bool isNepalLanguage;
  final CourseAvailability availability;
  final String supportedLevelLabel;
  final ContentVerificationStatus verificationStatus;
  final String packVersion;
  final int estimatedPackBytes;
  final bool isPrebundled;
  final String? bundledPackAssetPath;
  final List<DialectVariety> dialects;
  final List<String> sourceIds;
  final String culturalNote;

  const LanguageCourseSpec({
    required this.languageId,
    required this.isoCode,
    required this.name,
    required this.nativeName,
    required this.writingSystem,
    required this.regionSummary,
    required this.isNepalLanguage,
    required this.availability,
    this.supportedLevelLabel = 'No verified lessons yet',
    required this.verificationStatus,
    this.packVersion = '0.0.0',
    this.estimatedPackBytes = 0,
    this.isPrebundled = false,
    this.bundledPackAssetPath,
    required this.dialects,
    this.sourceIds = const [],
    this.culturalNote = '',
  });

  bool get hasInstallablePack =>
      isPrebundled ||
      bundledPackAssetPath != null ||
      availability == CourseAvailability.available ||
      availability == CourseAvailability.beginnerAvailable;

  DialectVariety dialectById(String? dialectId) {
    if (dialectId != null) {
      for (final d in dialects) {
        if (d.dialectId == dialectId) return d;
      }
    }
    return dialects.first;
  }

  String get sizeLabel {
    if (estimatedPackBytes <= 0) return 'TBD';
    if (estimatedPackBytes < 1024 * 1024) {
      return '${(estimatedPackBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(estimatedPackBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class InstalledLanguagePack {
  final String languageId;
  final String dialectId;
  final String version;
  final int sizeBytes;
  final String sha256;
  final int installedAt;
  final String localPath;

  const InstalledLanguagePack({
    required this.languageId,
    required this.dialectId,
    required this.version,
    required this.sizeBytes,
    required this.sha256,
    required this.installedAt,
    required this.localPath,
  });

  Map<String, dynamic> toMap() => {
        'language_id': languageId,
        'dialect_id': dialectId,
        'version': version,
        'size_bytes': sizeBytes,
        'sha256': sha256,
        'installed_at': installedAt,
        'local_path': localPath,
      };

  factory InstalledLanguagePack.fromMap(Map<String, dynamic> map) {
    return InstalledLanguagePack(
      languageId: (map['language_id'] as String?) ?? '',
      dialectId: (map['dialect_id'] as String?) ?? '',
      version: (map['version'] as String?) ?? '1.0.0',
      sizeBytes: (map['size_bytes'] as int?) ?? 0,
      sha256: (map['sha256'] as String?) ?? '',
      installedAt: (map['installed_at'] as int?) ?? 0,
      localPath: (map['local_path'] as String?) ?? '',
    );
  }
}

/// Independent per-language enrollment and progress statistics so multiple
/// learning languages NEVER mix progress, XP, accuracy, or course position.
class EnrolledLanguage {
  final String languageId;
  final String dialectId;
  final bool isPrimary;
  final int enrolledAt;
  final int lastSectionIndex;
  final String? lastUnitId;
  final int totalXp;
  final int totalAnswered;
  final int totalCorrect;

  const EnrolledLanguage({
    required this.languageId,
    required this.dialectId,
    this.isPrimary = false,
    required this.enrolledAt,
    this.lastSectionIndex = 0,
    this.lastUnitId,
    this.totalXp = 0,
    this.totalAnswered = 0,
    this.totalCorrect = 0,
  });

  double get accuracyPercent =>
      totalAnswered == 0 ? 100.0 : (totalCorrect / totalAnswered) * 100.0;

  EnrolledLanguage copyWith({
    String? dialectId,
    bool? isPrimary,
    int? lastSectionIndex,
    String? lastUnitId,
    int? totalXp,
    int? totalAnswered,
    int? totalCorrect,
  }) {
    return EnrolledLanguage(
      languageId: languageId,
      dialectId: dialectId ?? this.dialectId,
      isPrimary: isPrimary ?? this.isPrimary,
      enrolledAt: enrolledAt,
      lastSectionIndex: lastSectionIndex ?? this.lastSectionIndex,
      lastUnitId: lastUnitId ?? this.lastUnitId,
      totalXp: totalXp ?? this.totalXp,
      totalAnswered: totalAnswered ?? this.totalAnswered,
      totalCorrect: totalCorrect ?? this.totalCorrect,
    );
  }

  Map<String, dynamic> toMap() => {
        'language_id': languageId,
        'dialect_id': dialectId,
        'is_primary': isPrimary ? 1 : 0,
        'enrolled_at': enrolledAt,
        'last_section_index': lastSectionIndex,
        'last_unit_id': lastUnitId,
        'total_xp': totalXp,
        'total_answered': totalAnswered,
        'total_correct': totalCorrect,
      };

  factory EnrolledLanguage.fromMap(Map<String, dynamic> map) {
    return EnrolledLanguage(
      languageId: (map['language_id'] as String?) ?? 'es',
      dialectId: (map['dialect_id'] as String?) ?? '',
      isPrimary: ((map['is_primary'] as int?) ?? 0) == 1,
      enrolledAt: (map['enrolled_at'] as int?) ?? 0,
      lastSectionIndex: (map['last_section_index'] as int?) ?? 0,
      lastUnitId: map['last_unit_id'] as String?,
      totalXp: (map['total_xp'] as int?) ?? 0,
      totalAnswered: (map['total_answered'] as int?) ?? 0,
      totalCorrect: (map['total_correct'] as int?) ?? 0,
    );
  }
}

/// Authoritative LILON language catalog, capability registry, and audited
/// linguistic source list. Only verified courses expose live lessons; all
/// incomplete languages honestly declare their development status.
class LilonLanguageCatalog {
  static const List<InterfaceLanguage> interfaceLanguages = [
    InterfaceLanguage(
      code: 'en',
      name: 'English',
      nativeName: 'English',
      builtIn: true,
    ),
    InterfaceLanguage(
      code: 'ne',
      name: 'Nepali',
      nativeName: 'नेपाली',
      builtIn: true,
    ),
    InterfaceLanguage(
      code: 'es',
      name: 'Spanish',
      nativeName: 'Español',
      builtIn: false,
    ),
    InterfaceLanguage(
      code: 'zh',
      name: 'Mandarin Chinese',
      nativeName: '中文 (普通话)',
      builtIn: false,
    ),
    InterfaceLanguage(
      code: 'hi',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      builtIn: false,
    ),
  ];

  /// Audited external linguistic research datasets with honest license &
  /// suitability evaluations (never blindly imported).
  static const List<LanguageSourceAttribution> linguisticSources = [
    LanguageSourceAttribution(
      sourceId: 'lilon_es_curriculum',
      name: 'LILON Curated Spanish A1–C1 Course',
      url: 'https://github.com/siwakotiutsav/lilon',
      license: 'Project Original (Noncommercial)',
      status: ContentVerificationStatus.published,
      suitabilityNotes:
          '27 units, 116 lessons, 928 exercises verified and pre-bundled offline.',
    ),
    LanguageSourceAttribution(
      sourceId: 'lilon_ne_beginner',
      name: 'LILON Verified Beginner Nepali Foundations',
      url: 'https://github.com/siwakotiutsav/lilon',
      license: 'Project Original (Noncommercial)',
      status: ContentVerificationStatus.verified,
      suitabilityNotes:
          'Standard Kathmandu-register Nepali greetings, politeness, numbers 1–10, and daily essentials in Devanagari with transliteration.',
    ),
    LanguageSourceAttribution(
      sourceId: 'lexibank_halenepal',
      name: 'Austin Hale (1973) Wordlists in Selected Languages of Nepal (CLDF: lexibank/halenepal)',
      url: 'https://github.com/lexibank/halenepal',
      license: 'CC-BY-4.0',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Retrostandardized CLDF wordlists for Western Tamang (Sahu, tdg: 924 forms), Kathmandu Valley Newar (new: 1,034 forms), and Nepali (npi: 1,227 forms). Human-documented, dialect-specific; requires native-speaker pedagogical review.',
    ),
    LanguageSourceAttribution(
      sourceId: 'lexibank_liunewari',
      name: 'Liu et al. (2023) Comparative Wordlist of Newari Varieties (CLDF: lexibank/liunewari)',
      url: 'https://github.com/lexibank/liunewari',
      license: 'CC-BY-4.0',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Separately documents Kathmandu Newari (266 forms) and Dolakha Newari (178 forms). Only KathmanduNewari is used in the Kathmandu–Patan pack to preserve dialect purity.',
    ),
    LanguageSourceAttribution(
      sourceId: 'lexibank_lsi',
      name: 'Grierson (1928) Linguistic Survey of India Retrostandardized CLDF (lexibank/lsi)',
      url: 'https://github.com/lexibank/lsi',
      license: 'CC-BY-4.0',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Historical comparative CLDF dataset providing attested Maithili (BIHARIMAITHILI: 214 forms) and aligned Nepali glosses; requires modern native-speaker review.',
    ),
    LanguageSourceAttribution(
      sourceId: 'lexibank_asjp',
      name: 'ASJP Database v20 Retrostandardized CLDF (lexibank/asjp)',
      url: 'https://github.com/lexibank/asjp',
      license: 'CC-BY-4.0',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Separately documents Tharu varieties including Kathoriya Tharu (tkt: 97 Swadesh rows, Kailali) and Dangaura Tharu (thl: 36 rows). Used strictly for Kathoriya Tharu core vocabulary with IPA segments.',
    ),
    LanguageSourceAttribution(
      sourceId: 'en_wiktionary_new',
      name: 'English Wiktionary — Category:Newar lemmas',
      url: 'https://en.wiktionary.org/wiki/Category:Newar_lemmas',
      license: 'CC-BY-SA-4.0',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Community-edited Devanagari Newar lemmas with transliteration and POS metadata; source-checked and awaiting native-speaker review.',
    ),
    LanguageSourceAttribution(
      sourceId: 'en_wiktionary_mai',
      name: 'English Wiktionary — Category:Maithili lemmas',
      url: 'https://en.wiktionary.org/wiki/Category:Maithili_lemmas',
      license: 'CC-BY-SA-4.0',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Community-edited Devanagari Maithili lemmas with POS and English glosses; source-checked and awaiting native-speaker review.',
    ),
    LanguageSourceAttribution(
      sourceId: 'tatoeba_mai',
      name: 'Tatoeba Maithili–English Sentence Corpus',
      url: 'https://tatoeba.org/en/sentences/search?from=mai&to=eng',
      license: 'CC-BY-2.0 FR (contributor attribution: cueyayotl)',
      status: ContentVerificationStatus.sourceChecked,
      suitabilityNotes:
          'Verified everyday Devanagari Maithili greeting and introduction sentences with human English translations.',
    ),
    LanguageSourceAttribution(
      sourceId: 'ku_neptam',
      name: 'Kathmandu University ILPRL NepTam Parallel Corpus',
      url:
          'https://huggingface.co/datasets/ilprl-docse/NepTam-A-Nepali-Tamang-Parallel-Corpus',
      license: 'CC-BY-NC-4.0 (noncommercial research/educational use)',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'NepTam20k-standard-train contains 15,000 human-translated Nepali–Tamang sentences (NepTam80k synthetic & test splits excluded). Kept out of Western Tamang (Sahu) pack until Eastern vs. Western dialect tagging is confirmed.',
    ),
    LanguageSourceAttribution(
      sourceId: 'ku_nwacha_muna',
      name: 'ILPRL Nwāchā Munā Nepal Bhasa Speech Corpus',
      url: 'https://github.com/ilprl/nwacha-muna',
      license: 'No explicit GitHub SPDX license (academic open-research release)',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Devanagari Nepal Bhasa speech corpus for ASR research; verify redistribution terms and native-speaker consent before bundling audio.',
    ),
    LanguageSourceAttribution(
      sourceId: 'facebook_flores',
      name: 'Meta FLORES-200 Multilingual Evaluation Benchmark',
      url: 'https://huggingface.co/datasets/facebook/flores',
      license: 'CC-BY-SA-4.0',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Evaluation-only translation benchmark (includes Nepali, Maithili, Sanskrit). Must NOT be used to train models or treated as a complete pedagogical course.',
    ),
    LanguageSourceAttribution(
      sourceId: 'yak_corpus',
      name: 'Yak Corpus (South Asian Regional Text Collection)',
      url: 'https://huggingface.co/datasets/freaktopus/yak-corpus',
      license: 'Gated / Custom Terms of Use',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Requires manual Hugging Face access approval and per-source license compliance before any derivative use.',
    ),
    LanguageSourceAttribution(
      sourceId: 'universal_dependencies',
      name: 'Universal Dependencies',
      url: 'https://universaldependencies.org/',
      license: 'Varies by treebank (typically CC-BY-SA-4.0)',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Syntactic treebanks useful for verifying grammatical structures (e.g. Sanskrit, Hindi, Spanish); verify individual treebank license.',
    ),
    LanguageSourceAttribution(
      sourceId: 'opus_corpora',
      name: 'OPUS Open Parallel Corpora',
      url: 'https://opus.nlpl.eu/',
      license: 'Varies per sub-corpus',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Parallel corpora collection; requires per-dataset license verification and native speaker pedagogical filtering.',
    ),
    LanguageSourceAttribution(
      sourceId: 'tatoeba',
      name: 'Tatoeba Example Sentence Corpus',
      url: 'https://tatoeba.org/',
      license: 'CC-BY-2.0 FR (with contributor attribution)',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Community example sentences; requires attribution and native-speaker quality review before publishing as course material.',
    ),
    LanguageSourceAttribution(
      sourceId: 'mozilla_common_voice',
      name: 'Mozilla Common Voice',
      url: 'https://commonvoice.mozilla.org/',
      license: 'CC0-1.0 (Public Domain)',
      status: ContentVerificationStatus.underReview,
      suitabilityNotes:
          'Crowdsourced speech recordings (e.g. Nepali, Spanish); verify per-language clip count and audio quality before enabling native audio.',
    ),
  ];

  static SpeechCapabilities _unverifiedCaps(
    String lang,
    String dialect, {
    bool textLessons = false,
    String? candidateMmsIso,
    String notes = 'Speech models and native audio have not been verified yet.',
  }) {
    final hasMms = candidateMmsIso != null && candidateMmsIso.isNotEmpty;
    return SpeechCapabilities(
      language: lang,
      dialect: dialect,
      textLessons: textLessons,
      nativeAudio: false,
      offlineTtsAvailable: false,
      androidTtsAvailable: false,
      onlineTtsAvailable: false,
      ttsVerified: false,
      asrVerified: false,
      pronunciationScoringVerified: false,
      recommendedTtsModelId: hasMms ? 'facebook/mms-tts-$candidateMmsIso' : null,
      ttsModelSource: hasMms
          ? 'https://huggingface.co/facebook/mms-tts-$candidateMmsIso (ONNX export: OpenVoiceOS-Model-Exports/vits-$candidateMmsIso-mms-graphemes)'
          : null,
      ttsModelLicense: hasMms ? 'CC-BY-NC-4.0' : null,
      ttsModelSizeBytes: hasMms ? 114038456 : 0,
      ttsModelStatus: hasMms ? 'NATIVE REVIEW REQUIRED' : 'UNAVAILABLE',
      asrStatus: 'UNAVAILABLE',
      verificationStatus: 'unsupported',
      notes: notes,
    );
  }

  /// Complete LILON catalog prioritizing Nepal's 20 candidate languages,
  /// preserving the full Spanish A1–C1 course, and listing English/Hindi/Mandarin.
  static final List<LanguageCourseSpec> courses = [
    // 1. NEPALI (Verified Beginner Pack — instant offline bundled install!)
    LanguageCourseSpec(
      languageId: 'ne',
      isoCode: 'ne',
      name: 'Nepali',
      nativeName: 'नेपाली',
      writingSystem: 'Devanagari (देवनागरी)',
      regionSummary: 'National lingua franca across Nepal',
      isNepalLanguage: true,
      availability: CourseAvailability.beginnerAvailable,
      supportedLevelLabel: 'Beginner Foundations (2 Units • 4 Lessons)',
      verificationStatus: ContentVerificationStatus.verified,
      packVersion: '1.0.0',
      estimatedPackBytes: 60810,
      isPrebundled: false,
      bundledPackAssetPath: 'assets/language_packs/ne_np_beginner_v1.json',
      sourceIds: const ['lilon_ne_beginner', 'mozilla_common_voice'],
      culturalNote:
          'Nepali serves as a bridge language across Nepal and uses the Devanagari script. LILON includes a verified Beginner Foundations pack with transliteration (installs directly offline with zero internet required).',
      dialects: const [
        DialectVariety(
          dialectId: 'ne-NP',
          name: 'Standard Nepali (Kathmandu)',
          nativeName: 'मानक नेपाली',
          region: 'Kathmandu Valley & national standard',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: SpeechCapabilities(
            language: 'ne',
            dialect: 'ne-NP',
            textLessons: true,
            nativeAudio: false,
            offlineTtsAvailable: true,
            androidTtsAvailable: true,
            onlineTtsAvailable: false,
            ttsVerified: true,
            asrVerified: true,
            pronunciationScoringVerified: false,
            modelDownloadRequired: true,
            recommendedAsrModel: 'sherpa-onnx-whisper-base-multilingual-int8',
            recommendedTtsModelId: 'vits-piper-ne_NP-chitwan-medium-int8',
            ttsModelSource:
                'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
            ttsModelLicense: 'CC0-1.0 (OHF-Voice / Piper)',
            ttsModelSizeBytes: 21181235,
            ttsModelStatus: 'EXPERIMENTAL',
            asrStatus: 'EXPERIMENTAL',
            verificationStatus: 'experimental',
            ttsLocale: 'ne-NP',
            asrLanguageCode: 'ne',
            notes:
                'Nepali audio enabled via strictly validated Android system TTS (ne-NP, zero wrong-language fallback) AND optional on-demand offline sherpa-onnx neural Piper voice (vits-piper-ne_NP-chitwan-medium-int8, 20.2 MB, CC0). Whisper Base (~153 MB) supports experimental Nepali ASR.',
          ),
        ),
      ],
    ),

    // 2. TAMANG (Separate Eastern & Western varieties — Western Tamang Sahu downloadable!)
    LanguageCourseSpec(
      languageId: 'tamang',
      isoCode: 'tdg/taj',
      name: 'Tamang',
      nativeName: 'तामाङ',
      writingSystem: 'Linguistic Romanization (Hale 1973) / Devanagari & Tamyig',
      regionSummary: 'Central & Eastern mid-hills surrounding Kathmandu Valley',
      isNepalLanguage: true,
      availability: CourseAvailability.beginnerAvailable,
      supportedLevelLabel:
          'Beginner–Elementary Vocabulary (Western Tamang • 18 Units • 77 Lessons)',
      verificationStatus: ContentVerificationStatus.linguistReviewRequired,
      packVersion: '1.0.0',
      estimatedPackBytes: 514280,
      isPrebundled: false,
      bundledPackAssetPath: 'assets/language_packs/tamang_tdg_beginner_v1.json',
      sourceIds: const ['lexibank_halenepal', 'ku_neptam'],
      culturalNote:
          'Eastern Tamang (ISO: taj) and Western Tamang (ISO: tdg) are distinct varieties with lexical and tonal differences and are tracked separately in LILON. This downloadable pack strictly covers Western Tamang (Sahu variety, tdg) from Hale (1973, CC-BY-4.0).',
      dialects: [
        DialectVariety(
          dialectId: 'tamang_western',
          name: 'Western Tamang (Sahu)',
          nativeName: 'पश्चिमी तामाङ (साहु)',
          region: 'Rasuwa, Nuwakot, Dhading, Makwanpur',
          clothingPack: CulturalClothingPack.tamang,
          capabilities: _unverifiedCaps(
            'tamang',
            'tamang_western',
            textLessons: true,
            notes:
                'Source-checked Western Tamang (Sahu, tdg) text & vocabulary pack (373 words, 77 lessons) ready offline. Awaiting native-speaker review. Native audio, TTS, and ASR are not yet available and are disabled gracefully.',
          ),
        ),
        DialectVariety(
          dialectId: 'tamang_eastern',
          name: 'Eastern Tamang',
          nativeName: 'पूर्वी तामाङ',
          region: 'Kavrepalanchok, Sindhupalchok, Dolakha, Ramechhap',
          clothingPack: CulturalClothingPack.tamang,
          capabilities: _unverifiedCaps(
            'tamang',
            'tamang_eastern',
            textLessons: false,
            candidateMmsIso: 'taj',
            notes:
                'Eastern Tamang (taj) is tracked separately from Western Tamang (tdg). Meta MMS-TTS (facebook/mms-tts-taj, CC-BY-NC-4.0) exists upstream but requires sherpa-onnx packaging and native speaker validation before enabling.',
          ),
        ),
      ],
    ),

    // 3. NEPAL BHASA (NEWARI — Kathmandu–Patan downloadable!)
    LanguageCourseSpec(
      languageId: 'nepal_bhasa',
      isoCode: 'new',
      name: 'Nepal Bhasa (Newari)',
      nativeName: 'नेपाल भाषा',
      writingSystem: 'Devanagari / Phonetic CLDF (Prachalit & Ranjana traditional)',
      regionSummary: 'Kathmandu Valley (Yen, Yala, Khwopa) & Dolakha',
      isNepalLanguage: true,
      availability: CourseAvailability.beginnerAvailable,
      supportedLevelLabel:
          'Beginner–Elementary Vocabulary (Kathmandu–Patan • 20 Units • 93 Lessons)',
      verificationStatus: ContentVerificationStatus.linguistReviewRequired,
      packVersion: '1.0.0',
      estimatedPackBytes: 652813,
      isPrebundled: false,
      bundledPackAssetPath:
          'assets/language_packs/nepal_bhasa_new_beginner_v1.json',
      sourceIds: const [
        'en_wiktionary_new',
        'lexibank_halenepal',
        'lexibank_liunewari',
        'ku_nwacha_muna',
      ],
      culturalNote:
          'Kathmandu–Patan (Yen–Yala), Bhaktapur (Khwopa), and Dolakha Newar are distinct varieties stored separately. This downloadable pack uses strictly Kathmandu Valley Newar sources (457 words, 93 lessons) and excludes Dolakha Newar.',
      dialects: [
        DialectVariety(
          dialectId: 'new_kathmandu_patan',
          name: 'Kathmandu–Patan (Yen–Yala)',
          nativeName: 'येँ–यल नेपाल भाषा',
          region: 'Kathmandu & Lalitpur',
          clothingPack: CulturalClothingPack.newar,
          capabilities: _unverifiedCaps(
            'nepal_bhasa',
            'new_kathmandu_patan',
            textLessons: true,
            candidateMmsIso: 'new',
            notes:
                'Source-checked Kathmandu–Patan Newar text & vocabulary pack (457 words, 93 lessons) ready offline, plus 25 synthesized Devanagari WAV clips via Meta MMS-TTS (new, CC-BY-NC-4.0, marked synthetic • AWAITING_NATIVE_REVIEW). Nwāchā Munā is ASR-only (CC-BY-NC-4.0, MDC login required).',
          ),
        ),
        DialectVariety(
          dialectId: 'new_bhaktapur',
          name: 'Bhaktapur (Khwopa)',
          nativeName: 'ख्वप नेपाल भाषा',
          region: 'Bhaktapur',
          clothingPack: CulturalClothingPack.newar,
          capabilities: _unverifiedCaps('nepal_bhasa', 'new_bhaktapur'),
        ),
        DialectVariety(
          dialectId: 'new_dolakha',
          name: 'Dolakha Newar',
          nativeName: 'दोलखा नेपाल भाषा',
          region: 'Dolakha',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('nepal_bhasa', 'new_dolakha'),
        ),
      ],
    ),

    // 4. MAITHILI (Standard Mithila / Janakpur downloadable!)
    LanguageCourseSpec(
      languageId: 'maithili',
      isoCode: 'mai',
      name: 'Maithili',
      nativeName: 'मैथिली',
      writingSystem: 'Devanagari / Historical Mithilakshar (Tirhuta)',
      regionSummary: 'Madhesh Province / Eastern Terai (Janakpur, Siraha, Saptari)',
      isNepalLanguage: true,
      availability: CourseAvailability.beginnerAvailable,
      supportedLevelLabel:
          'Beginner Course (Maithili • 14 Units • 39 Lessons)',
      verificationStatus: ContentVerificationStatus.linguistReviewRequired,
      packVersion: '1.0.0',
      estimatedPackBytes: 295918,
      isPrebundled: false,
      bundledPackAssetPath:
          'assets/language_packs/maithili_mai_beginner_v1.json',
      sourceIds: const [
        'tatoeba_mai',
        'en_wiktionary_mai',
        'lexibank_lsi',
        'facebook_flores',
      ],
      culturalNote:
          'Rich literary and artistic heritage centered around Janakpur and the wider Mithila region. Includes verified Devanagari greetings & introductions from Tatoeba plus Wiktionary and LSI Maithili vocabulary (181 entries, 39 lessons).',
      dialects: [
        DialectVariety(
          dialectId: 'mai_nepal_standard',
          name: 'Nepal Maithili (Janakpur)',
          nativeName: 'मैथिली (जनकपुर)',
          region: 'Dhanusha, Mahottari, Siraha, Saptari',
          clothingPack: CulturalClothingPack.maithili,
          capabilities: _unverifiedCaps(
            'maithili',
            'mai_nepal_standard',
            textLessons: true,
            candidateMmsIso: 'mai',
            notes:
                'Source-checked Maithili text, greeting, and vocabulary pack (181 words/phrases, 39 lessons) ready offline, plus 25 synthesized Devanagari WAV clips via Meta MMS-TTS (mai, CC-BY-NC-4.0, marked synthetic • AWAITING_NATIVE_REVIEW).',
          ),
        ),
      ],
    ),

    // 5. BHOJPURI
    LanguageCourseSpec(
      languageId: 'bhojpuri',
      isoCode: 'bho',
      name: 'Bhojpuri',
      nativeName: 'भोजपुरी',
      writingSystem: 'Devanagari',
      regionSummary: 'Central-Western Terai (Parsa, Bara, Rautahat, Rupandehi)',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.unverified,
      sourceIds: const ['yak_corpus'],
      dialects: [
        DialectVariety(
          dialectId: 'bho_nepal',
          name: 'Nepal Bhojpuri',
          nativeName: 'भोजपुरी (नेपाल)',
          region: 'Parsa, Bara, Rautahat, Nawalparasi',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('bhojpuri', 'bho_nepal'),
        ),
      ],
    ),

    // 6. AWADHI
    LanguageCourseSpec(
      languageId: 'awadhi',
      isoCode: 'awa',
      name: 'Awadhi',
      nativeName: 'अवधी',
      writingSystem: 'Devanagari',
      regionSummary: 'Western Terai (Banke, Kapilvastu, Bardiya)',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.unverified,
      sourceIds: const ['yak_corpus'],
      dialects: [
        DialectVariety(
          dialectId: 'awa_nepal',
          name: 'Nepal Awadhi',
          nativeName: 'अवधी (नेपाल)',
          region: 'Kapilvastu, Banke, Rupandehi',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps(
            'awadhi',
            'awa_nepal',
            candidateMmsIso: 'awa',
            notes:
                'Upstream Meta MMS-TTS (facebook/mms-tts-awa, CC-BY-NC-4.0) exists; requires sherpa-onnx conversion & native validation.',
          ),
        ),
      ],
    ),

    // 7. THARU (Separate regional varieties — Kathoriya Tharu tkt downloadable!)
    LanguageCourseSpec(
      languageId: 'tharu',
      isoCode: 'tkt/thl/thr/the/thq',
      name: 'Tharu',
      nativeName: 'थारू',
      writingSystem: 'Phonetic Romanization (ASJP CLDF) / Devanagari',
      regionSummary: 'Terai plains across Nepal (distinct regional languages)',
      isNepalLanguage: true,
      availability: CourseAvailability.beginnerAvailable,
      supportedLevelLabel:
          'Beginner Core Vocabulary (Kathoriya Tharu • 9 Units • 17 Lessons)',
      verificationStatus: ContentVerificationStatus.linguistReviewRequired,
      packVersion: '1.0.0',
      estimatedPackBytes: 112785,
      isPrebundled: false,
      bundledPackAssetPath: 'assets/language_packs/tharu_tkt_beginner_v1.json',
      sourceIds: const ['lexibank_asjp'],
      culturalNote:
          'Tharu comprises multiple distinct varieties (Kathoriya, Dangaura, Rana, Chitwania, Kochila/Eastern) with unique vocabulary and traditional dress. This first downloadable pack strictly documents Kathoriya Tharu (ISO: tkt, Kailali) using neutral attire until Kathoriya dress is community-verified; Dangaura Tharu attire is preserved separately for Dangaura.',
      dialects: [
        DialectVariety(
          dialectId: 'tharu_kathoriya',
          name: 'Kathoriya Tharu (Kailali)',
          nativeName: 'कठरिया थारू',
          region: 'Kailali District, Sudurpashchim Province',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps(
            'tharu',
            'tharu_kathoriya',
            textLessons: true,
            notes:
                'Source-checked Kathoriya Tharu (tkt) Swadesh core vocabulary pack (71 words, 17 lessons) from lexibank/asjp (CC-BY-4.0). Awaiting native-speaker review & Devanagari orthography. Speech/audio features disabled gracefully.',
          ),
        ),
        DialectVariety(
          dialectId: 'tharu_dangaura',
          name: 'Dangaura Tharu',
          nativeName: 'डंगौरा थारू',
          region: 'Dang, Banke, Bardiya, Kailali',
          clothingPack: CulturalClothingPack.tharuDangaura,
          capabilities: _unverifiedCaps(
            'tharu',
            'tharu_dangaura',
            candidateMmsIso: 'thl',
            notes:
                'Upstream Meta MMS-TTS (facebook/mms-tts-thl, CC-BY-NC-4.0) covers Dangaura Tharu (thl) only; not used for Kathoriya Tharu (tkt). Requires sherpa-onnx conversion & native review.',
          ),
        ),
        DialectVariety(
          dialectId: 'tharu_rana',
          name: 'Rana Tharu',
          nativeName: 'राना थारू',
          region: 'Kailali & Kanchanpur',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('tharu', 'tharu_rana'),
        ),
        DialectVariety(
          dialectId: 'tharu_chitwan',
          name: 'Chitwania Tharu',
          nativeName: 'चितवनिया थारू',
          region: 'Chitwan & Nawalparasi',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('tharu', 'tharu_chitwan'),
        ),
        DialectVariety(
          dialectId: 'tharu_eastern',
          name: 'Kochila (Eastern) Tharu',
          nativeName: 'कोचिला थारू',
          region: 'Saptari, Sunsari, Morang, Udayapur',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('tharu', 'tharu_eastern'),
        ),
      ],
    ),

    // 8. LIMBU (YAKTHUNG)
    LanguageCourseSpec(
      languageId: 'limbu',
      isoCode: 'lif',
      name: 'Limbu (Yakthung)',
      nativeName: 'याक्थुङ पान (लिम्बू)',
      writingSystem: 'Sirijonga (ᤕᤠᤰᤌᤢᤅ) / Devanagari',
      regionSummary: 'Eastern Nepal (Limbuwan: Taplejung, Panchthar, Ilam, Terhathum)',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.underReview,
      sourceIds: const ['yak_corpus'],
      dialects: [
        DialectVariety(
          dialectId: 'limbu_panthare',
          name: 'Panthare Limbu',
          nativeName: 'पान्थरे लिम्बू',
          region: 'Panchthar & Ilam',
          clothingPack: CulturalClothingPack.limbu,
          capabilities: _unverifiedCaps(
            'limbu',
            'limbu_panthare',
            candidateMmsIso: 'lif',
            notes:
                'Upstream Meta MMS-TTS (facebook/mms-tts-lif, CC-BY-NC-4.0) exists; requires sherpa-onnx conversion & native validation.',
          ),
        ),
        DialectVariety(
          dialectId: 'limbu_phedappe',
          name: 'Phedappe Limbu',
          nativeName: 'फेदापे लिम्बू',
          region: 'Terhathum',
          clothingPack: CulturalClothingPack.limbu,
          capabilities: _unverifiedCaps('limbu', 'limbu_phedappe'),
        ),
      ],
    ),

    // 9. GURUNG (TAMU)
    LanguageCourseSpec(
      languageId: 'gurung',
      isoCode: 'gvr',
      name: 'Gurung (Tamu Kyi)',
      nativeName: 'तमु क्यी (गुरुङ)',
      writingSystem: 'Devanagari / Khema',
      regionSummary: 'Gandaki Province (Kaski, Lamjung, Syangja, Manang, Gorkha)',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'gurung_western',
          name: 'Western Gurung',
          nativeName: 'पश्चिमी तमु क्यी',
          region: 'Kaski, Parbat, Syangja',
          clothingPack: CulturalClothingPack.gurung,
          capabilities: _unverifiedCaps('gurung', 'gurung_western'),
        ),
        DialectVariety(
          dialectId: 'gurung_eastern',
          name: 'Eastern Gurung',
          nativeName: 'पूर्वी तमु क्यी',
          region: 'Lamjung, Gorkha, Tanahun',
          clothingPack: CulturalClothingPack.gurung,
          capabilities: _unverifiedCaps('gurung', 'gurung_eastern'),
        ),
      ],
    ),

    // 10. MAGAR (Separate Dhut, Kham, Kaike!)
    LanguageCourseSpec(
      languageId: 'magar',
      isoCode: 'mgp/mrd/kjl',
      name: 'Magar',
      nativeName: 'मगर',
      writingSystem: 'Devanagari / Akkha',
      regionSummary: 'Western & Mid-Western Hills (Palpa, Tanahun, Rolpa, Rukum)',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.unverified,
      culturalNote:
          'Magar Dhut (Eastern/Western), Magar Kham, and Kaike are distinct languages stored separately.',
      dialects: [
        DialectVariety(
          dialectId: 'magar_dhut_eastern',
          name: 'Eastern Magar (Dhut)',
          nativeName: 'पूर्वी मगर ढुट',
          region: 'Tanahun, Nawalparasi, Palpa',
          clothingPack: CulturalClothingPack.magar,
          capabilities: _unverifiedCaps('magar', 'magar_dhut_eastern'),
        ),
        DialectVariety(
          dialectId: 'magar_kham',
          name: 'Magar Kham (Parbate)',
          nativeName: 'मगर खाम',
          region: 'Rolpa, Rukum, Baglung',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('magar', 'magar_kham'),
        ),
        DialectVariety(
          dialectId: 'magar_kaike',
          name: 'Magar Kaike',
          nativeName: 'मगर काइके',
          region: 'Dolpa',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('magar', 'magar_kaike'),
        ),
      ],
    ),

    // 11. SHERPA
    LanguageCourseSpec(
      languageId: 'sherpa',
      isoCode: 'xsr',
      name: 'Sherpa',
      nativeName: 'शेर्पा (ཤར་པ)',
      writingSystem: 'Tibetan / Devanagari',
      regionSummary: 'Solukhumbu, Dolakha, Taplejung & Himalayan highlands',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'sherpa_solukhumbu',
          name: 'Solukhumbu Sherpa',
          nativeName: 'सोलुखुम्बु शेर्पा',
          region: 'Khumbu & Solu',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps(
            'sherpa',
            'sherpa_solukhumbu',
            candidateMmsIso: 'xsr',
            notes:
                'Upstream Meta MMS-TTS (facebook/mms-tts-xsr, CC-BY-NC-4.0) exists; requires sherpa-onnx conversion & native validation.',
          ),
        ),
      ],
    ),

    // 12. DOTELI
    LanguageCourseSpec(
      languageId: 'doteli',
      isoCode: 'dty',
      name: 'Doteli',
      nativeName: 'डोटेली',
      writingSystem: 'Devanagari',
      regionSummary: 'Sudurpashchim Province (Far-Western Nepal)',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.unverified,
      sourceIds: const ['yak_corpus'],
      dialects: [
        DialectVariety(
          dialectId: 'doteli_standard',
          name: 'Doteli',
          nativeName: 'डोटेली',
          region: 'Doti, Dadeldhura, Baitadi, Kailali',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('doteli', 'doteli_standard'),
        ),
      ],
    ),

    // 13. SANTALI
    LanguageCourseSpec(
      languageId: 'santali',
      isoCode: 'sat',
      name: 'Santali',
      nativeName: 'ᱥᱟᱱᱛᱟᱲᱤ (सन्ताली)',
      writingSystem: 'Ol Chiki / Devanagari',
      regionSummary: 'Jhapa & Morang (Eastern Terai)',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      sourceIds: const ['yak_corpus'],
      dialects: [
        DialectVariety(
          dialectId: 'santali_nepal',
          name: 'Nepal Santali',
          nativeName: 'सन्ताली',
          region: 'Jhapa & Morang',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('santali', 'santali_nepal'),
        ),
      ],
    ),

    // 14. RAJBANSHI
    LanguageCourseSpec(
      languageId: 'rajbanshi',
      isoCode: 'rjs',
      name: 'Rajbanshi',
      nativeName: 'राजवंशी',
      writingSystem: 'Devanagari',
      regionSummary: 'Jhapa, Morang & Sunsari (Eastern Terai)',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'rajbanshi_nepal',
          name: 'Nepal Rajbanshi',
          nativeName: 'राजवंशी',
          region: 'Jhapa & Morang',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('rajbanshi', 'rajbanshi_nepal'),
        ),
      ],
    ),

    // 15. BANTAWA (Distinct Kirati / Rai language)
    LanguageCourseSpec(
      languageId: 'bantawa',
      isoCode: 'bap',
      name: 'Bantawa (Rai)',
      nativeName: 'बान्तावा राई',
      writingSystem: 'Devanagari / Kirat Rai',
      regionSummary: 'Bhojpur, Khotang, Dhankuta & Ilam (Eastern Hills)',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      culturalNote:
          'Bantawa is one of 25+ distinct Kirati (Rai) languages; other Rai languages (Chamling, Kulung, Thulung, etc.) will be cataloged separately rather than merged.',
      dialects: [
        DialectVariety(
          dialectId: 'bantawa_bhojpur',
          name: 'Bhojpur Bantawa',
          nativeName: 'भोजपुर बान्तावा',
          region: 'Bhojpur & Khotang',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('bantawa', 'bantawa_bhojpur'),
        ),
      ],
    ),

    // 16. SUNUWAR (KOINTS)
    LanguageCourseSpec(
      languageId: 'sunuwar',
      isoCode: 'suz',
      name: 'Sunuwar (Koints)',
      nativeName: 'सुनुवार (कोइँच)',
      writingSystem: 'Devanagari / Koints',
      regionSummary: 'Okhaldhunga, Ramechhap & Sindhuli',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'sunuwar_koints',
          name: 'Sunuwar (Koints)',
          nativeName: 'कोइँच',
          region: 'Okhaldhunga & Ramechhap',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps(
            'sunuwar',
            'sunuwar_koints',
            candidateMmsIso: 'suz',
            notes:
                'Upstream Meta MMS-TTS (facebook/mms-tts-suz, CC-BY-NC-4.0) exists; requires sherpa-onnx conversion & native validation.',
          ),
        ),
      ],
    ),

    // 17. CHEPANG
    LanguageCourseSpec(
      languageId: 'chepang',
      isoCode: 'cdm',
      name: 'Chepang',
      nativeName: 'चेपाङ',
      writingSystem: 'Devanagari',
      regionSummary: 'Makwanpur, Chitwan, Dhading & Gorkha',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'chepang_central',
          name: 'Central Chepang',
          nativeName: 'चेपाङ',
          region: 'Makwanpur & Chitwan',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('chepang', 'chepang_central'),
        ),
      ],
    ),

    // 18. DHIMAL
    LanguageCourseSpec(
      languageId: 'dhimal',
      isoCode: 'dhi',
      name: 'Dhimal',
      nativeName: 'धिमाल',
      writingSystem: 'Devanagari',
      regionSummary: 'Morang & Jhapa (Eastern Terai)',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'dhimal_eastern',
          name: 'Eastern Dhimal',
          nativeName: 'पूर्वी धिमाल',
          region: 'Jhapa',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps(
            'dhimal',
            'dhimal_eastern',
            candidateMmsIso: 'dhi',
            notes:
                'Upstream Meta MMS-TTS (facebook/mms-tts-dhi, CC-BY-NC-4.0) exists; requires sherpa-onnx conversion & native validation.',
          ),
        ),
        DialectVariety(
          dialectId: 'dhimal_western',
          name: 'Western Dhimal',
          nativeName: 'पश्चिमी धिमाल',
          region: 'Morang',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('dhimal', 'dhimal_western'),
        ),
      ],
    ),

    // 19. THAKALI
    LanguageCourseSpec(
      languageId: 'thakali',
      isoCode: 'ths',
      name: 'Thakali',
      nativeName: 'थकाली',
      writingSystem: 'Devanagari',
      regionSummary: 'Mustang (Thak Khola) & Myagdi',
      isNepalLanguage: true,
      availability: CourseAvailability.communityNeeded,
      verificationStatus: ContentVerificationStatus.unverified,
      dialects: [
        DialectVariety(
          dialectId: 'thakali_thakkhola',
          name: 'Thak Khola Thakali',
          nativeName: 'थाक खोला थकाली',
          region: 'Mustang',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('thakali', 'thakali_thakkhola'),
        ),
      ],
    ),

    // 20. SANSKRIT
    LanguageCourseSpec(
      languageId: 'sanskrit',
      isoCode: 'sa',
      name: 'Sanskrit',
      nativeName: 'संस्कृतम्',
      writingSystem: 'Devanagari (देवनागरी)',
      regionSummary: 'Classical & liturgical heritage across Nepal & South Asia',
      isNepalLanguage: true,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.underReview,
      sourceIds: const ['facebook_flores', 'universal_dependencies', 'yak_corpus'],
      dialects: [
        DialectVariety(
          dialectId: 'sa_classical',
          name: 'Classical Sanskrit',
          nativeName: 'लौकिक संस्कृतम्',
          region: 'Pan-Himalayan & South Asian classical register',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: _unverifiedCaps('sanskrit', 'sa_classical'),
        ),
      ],
    ),

    // 21. SPANISH (PRESERVED COMPLETE A1–C1 COURSE!)
    LanguageCourseSpec(
      languageId: 'es',
      isoCode: 'es',
      name: 'Spanish',
      nativeName: 'Español',
      writingSystem: 'Latin',
      regionSummary: 'Latin America & Spain (Complete A1–C1 Course)',
      isNepalLanguage: false,
      availability: CourseAvailability.available,
      supportedLevelLabel: 'Complete A1–C1 (27 Units • 116 Lessons)',
      verificationStatus: ContentVerificationStatus.published,
      packVersion: '2.1.0',
      estimatedPackBytes: 940000,
      isPrebundled: true,
      sourceIds: const ['lilon_es_curriculum'],
      culturalNote:
          'Complete A1–C1 course (27 units, 116 lessons, 928 exercises) preserved with offline TTS and multilingual Whisper hands-free speaking.',
      dialects: const [
        DialectVariety(
          dialectId: 'es-MX',
          name: 'Latin American Spanish',
          nativeName: 'Español (México / LatAm)',
          region: 'Latin America',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: SpeechCapabilities(
            language: 'es',
            dialect: 'es-MX',
            textLessons: true,
            nativeAudio: false,
            offlineTtsAvailable: true,
            androidTtsAvailable: true,
            onlineTtsAvailable: false,
            ttsVerified: true,
            asrVerified: true,
            pronunciationScoringVerified: false,
            modelDownloadRequired: true,
            recommendedAsrModel: 'sherpa-onnx-whisper-tiny-multilingual-int8',
            recommendedTtsModelId: 'vits-piper-es_MX-ald-medium-int8',
            ttsModelSource:
                'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
            ttsModelLicense: 'MIT / CC0 (Piper)',
            ttsModelSizeBytes: 21286092,
            ttsModelStatus: 'WORKING',
            asrStatus: 'WORKING',
            verificationStatus: 'verified',
            ttsLocale: 'es-MX',
            asrLanguageCode: 'es',
            notes:
                'Offline Android TTS (es-MX), optional sherpa-onnx Piper voice (20.3 MB), and optional on-demand multilingual Whisper ASR (es) verified. Word-level transcript matching used (not phoneme pronunciation scoring).',
          ),
        ),
        DialectVariety(
          dialectId: 'es-ES',
          name: 'Castilian Spanish',
          nativeName: 'Español (España)',
          region: 'Spain',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: SpeechCapabilities(
            language: 'es',
            dialect: 'es-ES',
            textLessons: true,
            nativeAudio: false,
            offlineTtsAvailable: true,
            androidTtsAvailable: true,
            onlineTtsAvailable: false,
            ttsVerified: true,
            asrVerified: true,
            pronunciationScoringVerified: false,
            modelDownloadRequired: true,
            recommendedAsrModel: 'sherpa-onnx-whisper-tiny-multilingual-int8',
            recommendedTtsModelId: 'vits-piper-es_MX-ald-medium-int8',
            ttsModelSource:
                'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
            ttsModelLicense: 'MIT / CC0 (Piper)',
            ttsModelSizeBytes: 21286092,
            ttsModelStatus: 'WORKING',
            asrStatus: 'WORKING',
            verificationStatus: 'verified',
            ttsLocale: 'es-ES',
            asrLanguageCode: 'es',
            notes:
                'Offline Android TTS (es-ES) and optional on-demand multilingual Whisper ASR (es) verified.',
          ),
        ),
      ],
    ),

    // 22. ENGLISH (Future verified course; Whisper & Android TTS model-capable)
    LanguageCourseSpec(
      languageId: 'en',
      isoCode: 'en',
      name: 'English',
      nativeName: 'English',
      writingSystem: 'Latin',
      regionSummary: 'Global language (course pack in development)',
      isNepalLanguage: false,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.underReview,
      dialects: const [
        DialectVariety(
          dialectId: 'en-US',
          name: 'International English',
          nativeName: 'English',
          region: 'Global',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: SpeechCapabilities(
            language: 'en',
            dialect: 'en-US',
            textLessons: false,
            nativeAudio: false,
            offlineTtsAvailable: true,
            androidTtsAvailable: true,
            onlineTtsAvailable: false,
            ttsVerified: true,
            asrVerified: true,
            pronunciationScoringVerified: false,
            modelDownloadRequired: true,
            recommendedAsrModel: 'sherpa-onnx-whisper-tiny-multilingual-int8',
            recommendedTtsModelId: 'vits-piper-en_US-amy-medium-int8',
            ttsModelSource:
                'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
            ttsModelLicense: 'MIT / CC0 (Piper)',
            ttsModelSizeBytes: 21076377,
            ttsModelStatus: 'WORKING',
            asrStatus: 'WORKING',
            verificationStatus: 'verified',
            ttsLocale: 'en-US',
            asrLanguageCode: 'en',
            notes:
                'Multilingual Whisper (en), Android TTS (en-US), and optional sherpa-onnx Piper voice (20.1 MB) supported; verified course pack is in development.',
          ),
        ),
      ],
    ),

    // 23. HINDI (Future verified course; Whisper multilingual capable)
    LanguageCourseSpec(
      languageId: 'hi',
      isoCode: 'hi',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      writingSystem: 'Devanagari (देवनागरी)',
      regionSummary: 'South Asia (course pack in development)',
      isNepalLanguage: false,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.underReview,
      sourceIds: const ['universal_dependencies'],
      dialects: const [
        DialectVariety(
          dialectId: 'hi-IN',
          name: 'Standard Hindi',
          nativeName: 'मानक हिन्दी',
          region: 'South Asia',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: SpeechCapabilities(
            language: 'hi',
            dialect: 'hi-IN',
            textLessons: false,
            nativeAudio: false,
            offlineTtsAvailable: true,
            androidTtsAvailable: true,
            onlineTtsAvailable: false,
            ttsVerified: true,
            asrVerified: true,
            pronunciationScoringVerified: false,
            modelDownloadRequired: true,
            recommendedAsrModel: 'sherpa-onnx-whisper-base-multilingual-int8',
            recommendedTtsModelId: 'vits-piper-hi_IN-rohan-medium-int8',
            ttsModelSource:
                'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
            ttsModelLicense: 'MIT / CC0 (Piper)',
            ttsModelSizeBytes: 21076377,
            ttsModelStatus: 'EXPERIMENTAL',
            asrStatus: 'EXPERIMENTAL',
            verificationStatus: 'experimental',
            ttsLocale: 'hi-IN',
            asrLanguageCode: 'hi',
            notes:
                'Multilingual Whisper supports Hindi ASR (Base ~153 MB recommended); Android TTS (hi-IN) and optional sherpa-onnx Piper voice (20.1 MB) available; course pack is in development.',
          ),
        ),
      ],
    ),

    // 24. MANDARIN CHINESE (Future verified course; Whisper multilingual capable)
    LanguageCourseSpec(
      languageId: 'zh',
      isoCode: 'zh',
      name: 'Mandarin Chinese',
      nativeName: '中文 (普通话)',
      writingSystem: 'Simplified Hanzi / Pinyin',
      regionSummary: 'East Asia (course pack in development)',
      isNepalLanguage: false,
      availability: CourseAvailability.inDevelopment,
      verificationStatus: ContentVerificationStatus.underReview,
      dialects: const [
        DialectVariety(
          dialectId: 'zh-CN',
          name: 'Standard Mandarin',
          nativeName: '普通话',
          region: 'Standard Mandarin',
          clothingPack: CulturalClothingPack.neutral,
          capabilities: SpeechCapabilities(
            language: 'zh',
            dialect: 'zh-CN',
            textLessons: false,
            nativeAudio: false,
            offlineTtsAvailable: true,
            androidTtsAvailable: true,
            onlineTtsAvailable: false,
            ttsVerified: true,
            asrVerified: true,
            pronunciationScoringVerified: false,
            modelDownloadRequired: true,
            recommendedAsrModel: 'sherpa-onnx-whisper-base-multilingual-int8',
            recommendedTtsModelId: 'vits-piper-zh_CN-huayan-medium',
            ttsModelSource:
                'https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models',
            ttsModelLicense: 'MIT / CC0 (Piper)',
            ttsModelSizeBytes: 67213721,
            ttsModelStatus: 'EXPERIMENTAL',
            asrStatus: 'EXPERIMENTAL',
            verificationStatus: 'experimental',
            ttsLocale: 'zh-CN',
            asrLanguageCode: 'zh',
            notes:
                'Multilingual Whisper supports Mandarin ASR (Base ~153 MB recommended); Android TTS (zh-CN) and optional sherpa-onnx Piper voice (64.1 MB) available; tone pronunciation scoring and course pack are in development.',
          ),
        ),
      ],
    ),
  ];

  static LanguageCourseSpec byId(String languageId) {
    for (final c in courses) {
      if (c.languageId == languageId) return c;
    }
    return courses.firstWhere((c) => c.languageId == 'es');
  }

  static LanguageCourseSpec? maybeById(String languageId) {
    for (final c in courses) {
      if (c.languageId == languageId) return c;
    }
    return null;
  }

  static LanguageSourceAttribution? sourceById(String sourceId) {
    for (final s in linguisticSources) {
      if (s.sourceId == sourceId) return s;
    }
    return null;
  }
}
