import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Official Google Cloud TTS voice tiers.
enum GoogleCloudVoiceTier {
  standard(
    label: 'Standard',
    freeMonthlyChars: 4000000,
    usdPerMillionCharsAfterFree: 4.0,
  ),
  wavenet(
    label: 'WaveNet',
    freeMonthlyChars: 4000000,
    usdPerMillionCharsAfterFree: 4.0,
  ),
  neural2(
    label: 'Neural2',
    freeMonthlyChars: 1000000,
    usdPerMillionCharsAfterFree: 16.0,
  ),
  chirp3Hd(
    label: 'Chirp 3 HD',
    freeMonthlyChars: 1000000,
    usdPerMillionCharsAfterFree: 30.0,
  ),
  geminiTts(
    label: 'Gemini-TTS (Preview)',
    freeMonthlyChars: 0,
    usdPerMillionCharsAfterFree: 15.0, // Estimated token-equivalent cost
  );

  final String label;
  final int freeMonthlyChars;
  final double usdPerMillionCharsAfterFree;

  const GoogleCloudVoiceTier({
    required this.label,
    required this.freeMonthlyChars,
    required this.usdPerMillionCharsAfterFree,
  });
}

/// Official verified Google Cloud Text-to-Speech voice entry.
class GoogleCloudVoiceSpec {
  final String languageId; // LILON language ID ('ne', 'es', 'en', 'hi', 'zh')
  final String languageCode; // Official BCP-47 code ('ne-NP', 'es-US', etc.)
  final String voiceName; // Official voice ID or Gemini prebuilt voice name
  final String? modelName; // Required for Gemini-TTS e.g. 'gemini-2.5-flash-tts'
  final GoogleCloudVoiceTier tier;
  final String gender;
  final String verificationStatus; // 'WORKING' | 'EXPERIMENTAL' | 'AWAITING NATIVE REVIEW'
  final String notes;

  const GoogleCloudVoiceSpec({
    required this.languageId,
    required this.languageCode,
    required this.voiceName,
    this.modelName,
    required this.tier,
    required this.gender,
    required this.verificationStatus,
    this.notes = '',
  });

  String get displayLabel => modelName != null
      ? '$voiceName ($modelName • $languageCode)'
      : '$voiceName (${tier.label})';
}

/// Curated catalog of ONLY officially documented Google Cloud Text-to-Speech
/// voices. Languages not present here (e.g. Tamang, Nepal Bhasa, Maithili,
/// Tharu, Limbu, Gurung, Magar, etc.) have NO official standalone Google Cloud
/// TTS voice and are strictly rejected to prevent wrong-language substitution.
class GoogleCloudTtsCatalog {
  static const List<GoogleCloudVoiceSpec> verifiedVoices = [
    // NEPALI (ne-NP) — Official Gemini-TTS Preview (no legacy Standard/WaveNet/Neural2)
    GoogleCloudVoiceSpec(
      languageId: 'ne',
      languageCode: 'ne-NP',
      voiceName: 'Kore',
      modelName: 'gemini-2.5-flash-tts',
      tier: GoogleCloudVoiceTier.geminiTts,
      gender: 'FEMALE',
      verificationStatus: 'EXPERIMENTAL',
      notes:
          'Official Google Cloud Gemini-TTS (Preview) supporting ne-NP. Requires native Nepali pronunciation review before claiming native quality.',
    ),
    GoogleCloudVoiceSpec(
      languageId: 'ne',
      languageCode: 'ne-NP',
      voiceName: 'Puck',
      modelName: 'gemini-2.5-flash-tts',
      tier: GoogleCloudVoiceTier.geminiTts,
      gender: 'MALE',
      verificationStatus: 'EXPERIMENTAL',
      notes:
          'Official Google Cloud Gemini-TTS (Preview) male voice supporting ne-NP.',
    ),

    // SPANISH (es-US / es-ES) — Neural2 & Chirp 3 HD
    GoogleCloudVoiceSpec(
      languageId: 'es',
      languageCode: 'es-US',
      voiceName: 'es-US-Neural2-A',
      tier: GoogleCloudVoiceTier.neural2,
      gender: 'FEMALE',
      verificationStatus: 'WORKING',
      notes: 'Official Google Cloud Neural2 Latin American / US Spanish voice.',
    ),
    GoogleCloudVoiceSpec(
      languageId: 'es',
      languageCode: 'es-US',
      voiceName: 'es-US-Chirp3-HD-Aoede',
      tier: GoogleCloudVoiceTier.chirp3Hd,
      gender: 'FEMALE',
      verificationStatus: 'WORKING',
      notes: 'Official Google Cloud Chirp 3 HD Latin American Spanish voice.',
    ),
    GoogleCloudVoiceSpec(
      languageId: 'es',
      languageCode: 'es-ES',
      voiceName: 'es-ES-Neural2-A',
      tier: GoogleCloudVoiceTier.neural2,
      gender: 'FEMALE',
      verificationStatus: 'WORKING',
      notes: 'Official Google Cloud Neural2 Peninsular Spanish voice.',
    ),

    // ENGLISH (en-US) — Neural2 & Chirp 3 HD
    GoogleCloudVoiceSpec(
      languageId: 'en',
      languageCode: 'en-US',
      voiceName: 'en-US-Neural2-F',
      tier: GoogleCloudVoiceTier.neural2,
      gender: 'FEMALE',
      verificationStatus: 'WORKING',
    ),
    GoogleCloudVoiceSpec(
      languageId: 'en',
      languageCode: 'en-US',
      voiceName: 'en-US-Chirp3-HD-Aoede',
      tier: GoogleCloudVoiceTier.chirp3Hd,
      gender: 'FEMALE',
      verificationStatus: 'WORKING',
    ),

    // HINDI (hi-IN) — Neural2 & Chirp 3 HD
    GoogleCloudVoiceSpec(
      languageId: 'hi',
      languageCode: 'hi-IN',
      voiceName: 'hi-IN-Neural2-A',
      tier: GoogleCloudVoiceTier.neural2,
      gender: 'FEMALE',
      verificationStatus: 'EXPERIMENTAL',
    ),
    GoogleCloudVoiceSpec(
      languageId: 'hi',
      languageCode: 'hi-IN',
      voiceName: 'hi-IN-Chirp3-HD-Aoede',
      tier: GoogleCloudVoiceTier.chirp3Hd,
      gender: 'FEMALE',
      verificationStatus: 'EXPERIMENTAL',
    ),

    // MANDARIN CHINESE (cmn-CN) — WaveNet & Chirp 3 HD
    GoogleCloudVoiceSpec(
      languageId: 'zh',
      languageCode: 'cmn-CN',
      voiceName: 'cmn-CN-Wavenet-A',
      tier: GoogleCloudVoiceTier.wavenet,
      gender: 'FEMALE',
      verificationStatus: 'EXPERIMENTAL',
    ),
    GoogleCloudVoiceSpec(
      languageId: 'zh',
      languageCode: 'cmn-CN',
      voiceName: 'cmn-CN-Chirp3-HD-Aoede',
      tier: GoogleCloudVoiceTier.chirp3Hd,
      gender: 'FEMALE',
      verificationStatus: 'EXPERIMENTAL',
    ),
  ];

  static List<GoogleCloudVoiceSpec> voicesForLanguage(String languageId) {
    return verifiedVoices.where((v) => v.languageId == languageId).toList();
  }

  static GoogleCloudVoiceSpec? defaultVoiceForLanguage(
    String languageId, {
    String? preferredLocale,
  }) {
    final list = voicesForLanguage(languageId);
    if (list.isEmpty) return null;
    if (preferredLocale != null && preferredLocale.isNotEmpty) {
      final norm = preferredLocale.toLowerCase();
      for (final v in list) {
        if (v.languageCode.toLowerCase() == norm) return v;
      }
    }
    return list.first;
  }

  static bool isLanguageSupported(String languageId) =>
      voicesForLanguage(languageId).isNotEmpty;
}

class CloudTtsException implements Exception {
  final String code;
  final String message;

  const CloudTtsException(this.code, this.message);

  @override
  String toString() => 'CloudTtsException($code): $message';
}

class CloudTtsConfig {
  final bool enabled;
  final String proxyBaseUrl;
  final String? clientAccessToken; // Optional runtime proxy token, never committed
  final int dailyCharLimit;
  final int monthlyCharLimit;
  final bool enableLocalCache;

  const CloudTtsConfig({
    this.enabled = false,
    this.proxyBaseUrl = '',
    this.clientAccessToken,
    this.dailyCharLimit = 5000,
    this.monthlyCharLimit = 50000,
    this.enableLocalCache = true,
  });

  bool get isConfiguredAndEnabled =>
      enabled &&
      proxyBaseUrl.trim().isNotEmpty &&
      (proxyBaseUrl.startsWith('https://') ||
          proxyBaseUrl.startsWith('http://localhost') ||
          proxyBaseUrl.startsWith('http://127.0.0.1'));

  CloudTtsConfig copyWith({
    bool? enabled,
    String? proxyBaseUrl,
    String? clientAccessToken,
    int? dailyCharLimit,
    int? monthlyCharLimit,
    bool? enableLocalCache,
  }) {
    return CloudTtsConfig(
      enabled: enabled ?? this.enabled,
      proxyBaseUrl: proxyBaseUrl ?? this.proxyBaseUrl,
      clientAccessToken: clientAccessToken ?? this.clientAccessToken,
      dailyCharLimit: dailyCharLimit ?? this.dailyCharLimit,
      monthlyCharLimit: monthlyCharLimit ?? this.monthlyCharLimit,
      enableLocalCache: enableLocalCache ?? this.enableLocalCache,
    );
  }
}

class CloudTtsUsageSnapshot {
  final String dayKey; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final int dailyCharsUsed;
  final int monthlyCharsUsed;
  final int totalCacheHits;
  final int totalNetworkRequests;

  const CloudTtsUsageSnapshot({
    required this.dayKey,
    required this.monthKey,
    this.dailyCharsUsed = 0,
    this.monthlyCharsUsed = 0,
    this.totalCacheHits = 0,
    this.totalNetworkRequests = 0,
  });

  double estimatedMonthlyCostUsd(GoogleCloudVoiceTier tier) {
    final billable =
        (monthlyCharsUsed - tier.freeMonthlyChars).clamp(0, 1 << 30);
    return (billable / 1000000.0) * tier.usdPerMillionCharsAfterFree;
  }

  Map<String, dynamic> toJson() => {
        'day_key': dayKey,
        'month_key': monthKey,
        'daily_chars_used': dailyCharsUsed,
        'monthly_chars_used': monthlyCharsUsed,
        'total_cache_hits': totalCacheHits,
        'total_network_requests': totalNetworkRequests,
      };

  factory CloudTtsUsageSnapshot.fromJson(
    Map<String, dynamic> json,
    String currentDay,
    String currentMonth,
  ) {
    final sameDay = json['day_key'] == currentDay;
    final sameMonth = json['month_key'] == currentMonth;
    return CloudTtsUsageSnapshot(
      dayKey: currentDay,
      monthKey: currentMonth,
      dailyCharsUsed: sameDay ? ((json['daily_chars_used'] as int?) ?? 0) : 0,
      monthlyCharsUsed:
          sameMonth ? ((json['monthly_chars_used'] as int?) ?? 0) : 0,
      totalCacheHits: (json['total_cache_hits'] as int?) ?? 0,
      totalNetworkRequests: (json['total_network_requests'] as int?) ?? 0,
    );
  }
}

class CloudTtsSynthesisResult {
  final String audioFilePath;
  final GoogleCloudVoiceSpec voice;
  final bool fromCache;
  final int charactersBilled;

  const CloudTtsSynthesisResult({
    required this.audioFilePath,
    required this.voice,
    required this.fromCache,
    required this.charactersBilled,
  });
}

/// Optional, disabled-by-default Google Cloud Text-to-Speech client talking
/// strictly to a secure server-side backend proxy (NEVER embeds Google Cloud
/// keys or credentials in the Flutter client).
///
/// Includes strict per-day/per-month character quotas, cost estimation,
/// language validation, and local personal-use audio caching.
class GoogleCloudTtsService {
  CloudTtsConfig _config;
  final http.Client _http;
  final Future<Directory> Function()? _dirResolver;
  final DateTime Function() _clock;

  GoogleCloudTtsService({
    CloudTtsConfig config = const CloudTtsConfig(),
    http.Client? httpClient,
    Future<Directory> Function()? directoryResolver,
    DateTime Function()? clock,
  })  : _config = config,
        _http = httpClient ?? http.Client(),
        _dirResolver = directoryResolver,
        _clock = clock ?? DateTime.now;

  CloudTtsConfig get config => _config;
  bool get isEnabled => _config.isConfiguredAndEnabled;

  void updateConfig(CloudTtsConfig newConfig) {
    _config = newConfig;
  }

  String _dayKey() {
    final now = _clock().toUtc();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  String _monthKey() {
    final now = _clock().toUtc();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}';
  }

  Future<Directory> _cacheDir() async {
    final base = _dirResolver != null
        ? await _dirResolver()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'lilon_cloud_tts_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _usageFile() async {
    final dir = await _cacheDir();
    return File(p.join(dir.path, 'usage_quota.json'));
  }

  Future<CloudTtsUsageSnapshot> getUsageSnapshot() async {
    final day = _dayKey();
    final month = _monthKey();
    final file = await _usageFile();
    if (!await file.exists()) {
      return CloudTtsUsageSnapshot(dayKey: day, monthKey: month);
    }
    try {
      final decoded =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return CloudTtsUsageSnapshot.fromJson(decoded, day, month);
    } catch (_) {
      return CloudTtsUsageSnapshot(dayKey: day, monthKey: month);
    }
  }

  Future<void> _saveUsageSnapshot(CloudTtsUsageSnapshot snapshot) async {
    final file = await _usageFile();
    await file.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
  }

  String _cacheKey({
    required String languageCode,
    required String voiceName,
    required String? modelName,
    required String text,
    required double speakingRate,
  }) {
    final raw =
        '$languageCode|$voiceName|${modelName ?? ""}|${speakingRate.toStringAsFixed(2)}|$text';
    return sha256.convert(utf8.encode(raw)).toString();
  }

  /// Synthesizes [text] via the configured secure Google Cloud TTS proxy.
  /// Enforces disabled-by-default mode, official language allowlist, local
  /// cache deduplication, and daily/monthly character quotas.
  Future<CloudTtsSynthesisResult> synthesize({
    required String text,
    required String languageId,
    String? preferredLocale,
    String? preferredVoiceName,
    double speakingRate = 1.0,
  }) async {
    if (!_config.isConfiguredAndEnabled) {
      throw const CloudTtsException(
        'disabled',
        'Google Cloud TTS is disabled by default. Configure a secure backend proxy in Settings to enable optional cloud voices.',
      );
    }

    final voices = GoogleCloudTtsCatalog.voicesForLanguage(languageId);
    if (voices.isEmpty) {
      throw CloudTtsException(
        'unsupported_language',
        'Google Cloud Text-to-Speech does not officially support "$languageId". LILON never substitutes another language.',
      );
    }

    GoogleCloudVoiceSpec voice = voices.first;
    if (preferredVoiceName != null && preferredVoiceName.isNotEmpty) {
      final matched = voices.where((v) => v.voiceName == preferredVoiceName);
      if (matched.isNotEmpty) {
        voice = matched.first;
      }
    } else if (preferredLocale != null && preferredLocale.isNotEmpty) {
      final matched = voices.where(
        (v) => v.languageCode.toLowerCase() == preferredLocale.toLowerCase(),
      );
      if (matched.isNotEmpty) {
        voice = matched.first;
      }
    }

    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const CloudTtsException('empty_text', 'Cannot synthesize empty text.');
    }

    final clampedRate = speakingRate.clamp(0.75, 1.25);
    final dir = await _cacheDir();
    final hash = _cacheKey(
      languageCode: voice.languageCode,
      voiceName: voice.voiceName,
      modelName: voice.modelName,
      text: trimmed,
      speakingRate: clampedRate,
    );
    final cachedFile = File(p.join(dir.path, '$hash.mp3'));

    final usage = await getUsageSnapshot();
    if (_config.enableLocalCache && await cachedFile.exists()) {
      await _saveUsageSnapshot(
        CloudTtsUsageSnapshot(
          dayKey: usage.dayKey,
          monthKey: usage.monthKey,
          dailyCharsUsed: usage.dailyCharsUsed,
          monthlyCharsUsed: usage.monthlyCharsUsed,
          totalCacheHits: usage.totalCacheHits + 1,
          totalNetworkRequests: usage.totalNetworkRequests,
        ),
      );
      return CloudTtsSynthesisResult(
        audioFilePath: cachedFile.path,
        voice: voice,
        fromCache: true,
        charactersBilled: 0,
      );
    }

    final charCount = trimmed.length;
    if (usage.dailyCharsUsed + charCount > _config.dailyCharLimit) {
      throw CloudTtsException(
        'daily_quota_exceeded',
        'Daily Cloud TTS budget reached (${usage.dailyCharsUsed}/${_config.dailyCharLimit} chars). Falling back to offline voices.',
      );
    }
    if (usage.monthlyCharsUsed + charCount > _config.monthlyCharLimit) {
      throw CloudTtsException(
        'monthly_quota_exceeded',
        'Monthly Cloud TTS budget reached (${usage.monthlyCharsUsed}/${_config.monthlyCharLimit} chars). Falling back to offline voices.',
      );
    }

    final base = _config.proxyBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/api/v1/tts/synthesize');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (_config.clientAccessToken != null &&
          _config.clientAccessToken!.trim().isNotEmpty)
        'Authorization': 'Bearer ${_config.clientAccessToken!.trim()}',
    };

    // Send ONLY linguistic synthesis parameters — zero personal user data
    final payload = <String, dynamic>{
      'language_id': languageId,
      'language_code': voice.languageCode,
      'voice_name': voice.voiceName,
      if (voice.modelName != null) 'model_name': voice.modelName,
      'text': trimmed,
      'speaking_rate': clampedRate,
      'audio_encoding': 'MP3',
    };

    final http.Response response;
    try {
      response = await _http
          .post(uri, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      throw CloudTtsException(
        'network_error',
        'Could not reach Cloud TTS proxy: $e',
      );
    }

    if (response.statusCode == 429) {
      throw const CloudTtsException(
        'rate_limited',
        'Cloud TTS proxy rate limit reached. Try again later or use offline voices.',
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const CloudTtsException(
        'unauthorized',
        'Cloud TTS proxy rejected authorization.',
      );
    }
    if (response.statusCode != 200) {
      throw CloudTtsException(
        'http_${response.statusCode}',
        'Cloud TTS proxy returned HTTP ${response.statusCode}.',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final b64 = decoded['audioContent'] as String? ?? '';
    if (b64.isEmpty) {
      throw const CloudTtsException(
        'empty_audio',
        'Cloud TTS proxy returned empty audio content.',
      );
    }

    final audioBytes = base64Decode(b64);
    await cachedFile.writeAsBytes(audioBytes, flush: true);

    await _saveUsageSnapshot(
      CloudTtsUsageSnapshot(
        dayKey: usage.dayKey,
        monthKey: usage.monthKey,
        dailyCharsUsed: usage.dailyCharsUsed + charCount,
        monthlyCharsUsed: usage.monthlyCharsUsed + charCount,
        totalCacheHits: usage.totalCacheHits,
        totalNetworkRequests: usage.totalNetworkRequests + 1,
      ),
    );

    return CloudTtsSynthesisResult(
      audioFilePath: cachedFile.path,
      voice: voice,
      fromCache: false,
      charactersBilled: charCount,
    );
  }

  /// Clears locally cached Google Cloud TTS audio files without deleting
  /// user progress or offline language packs.
  Future<void> clearCache() async {
    final dir = await _cacheDir();
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.mp3')) {
        await entity.delete();
      }
    }
  }
}
