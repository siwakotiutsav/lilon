import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/platform_support.dart';

/// Represents an installed Android TextToSpeech engine (e.g. Google Speech Services).
class AndroidTtsEngineInfo {
  final String packageName;
  final String label;
  final bool isDefault;
  final bool isGoogle;
  final bool isActive;

  const AndroidTtsEngineInfo({
    required this.packageName,
    required this.label,
    required this.isDefault,
    required this.isGoogle,
    required this.isActive,
  });

  factory AndroidTtsEngineInfo.fromMap(Map<dynamic, dynamic> map) {
    return AndroidTtsEngineInfo(
      packageName: (map['name'] as String?) ?? '',
      label: (map['label'] as String?) ?? '',
      isDefault: (map['isDefault'] as bool?) ?? false,
      isGoogle: (map['isGoogle'] as bool?) ?? false,
      isActive: (map['isActive'] as bool?) ?? false,
    );
  }
}

/// Represents a concrete voice returned by Android's `TextToSpeech.getVoices()`.
class AndroidTtsVoiceInfo {
  final String name;
  final String locale; // BCP-47 tag e.g. 'ne-NP', 'es-MX', 'hi-IN'
  final String language; // ISO 639 base e.g. 'ne', 'es', 'hi'
  final String country;
  final int quality; // 100 (very low) .. 500 (very high)
  final int latency;
  final bool networkRequired;
  final bool notInstalled;
  final String engine;

  const AndroidTtsVoiceInfo({
    required this.name,
    required this.locale,
    required this.language,
    this.country = '',
    this.quality = 300,
    this.latency = 300,
    this.networkRequired = false,
    this.notInstalled = false,
    this.engine = '',
  });

  bool get isOfflineReady => !networkRequired && !notInstalled;
  bool get isGoogleVoice =>
      engine == GoogleAndroidTtsService.googleTtsPackage ||
      name.toLowerCase().contains('-x-');

  String get qualityLabel {
    if (quality >= 450) return 'Very High';
    if (quality >= 380) return 'High';
    if (quality >= 250) return 'Normal';
    return 'Low';
  }

  String get displayName {
    final offlineTag = isOfflineReady ? 'Offline' : 'Network';
    return '$name ($locale • $qualityLabel • $offlineTag)';
  }

  factory AndroidTtsVoiceInfo.fromMap(Map<dynamic, dynamic> map) {
    final loc = (map['locale'] as String?) ?? '';
    final lang = (map['language'] as String?) ??
        (loc.isNotEmpty ? loc.split(RegExp(r'[-_]')).first.toLowerCase() : '');
    return AndroidTtsVoiceInfo(
      name: (map['name'] as String?) ?? '',
      locale: loc,
      language: lang.toLowerCase(),
      country: (map['country'] as String?) ?? '',
      quality: (map['quality'] as int?) ?? 300,
      latency: (map['latency'] as int?) ?? 300,
      networkRequired: (map['networkRequired'] as bool?) ?? false,
      notInstalled: (map['notInstalled'] as bool?) ?? false,
      engine: (map['engine'] as String?) ?? '',
    );
  }
}

class AndroidLanguageStatus {
  final String locale;
  final bool available;
  final bool missingData;
  final String status;

  const AndroidLanguageStatus({
    required this.locale,
    required this.available,
    required this.missingData,
    required this.status,
  });

  factory AndroidLanguageStatus.fromMap(Map<dynamic, dynamic> map) {
    return AndroidLanguageStatus(
      locale: (map['locale'] as String?) ?? '',
      available: (map['available'] as bool?) ?? false,
      missingData: (map['missingData'] as bool?) ?? false,
      status: (map['status'] as String?) ?? 'not_supported',
    );
  }
}

class AndroidTtsSpeakResult {
  final bool played;
  final String status;
  final String? voiceUsed;
  final String? engineUsed;

  const AndroidTtsSpeakResult({
    required this.played,
    required this.status,
    this.voiceUsed,
    this.engineUsed,
  });
}

/// Abstract platform bridge for Google-preferred Android TextToSpeech so unit &
/// widget tests can deterministically test voice enumeration, Google engine
/// selection, offline preference, and strict zero-wrong-language protection.
abstract class GoogleAndroidTtsBackend {
  Future<({bool initialized, String engine, bool isGoogleEngine})> initEngine({
    bool preferGoogle = true,
    String? enginePackage,
  });

  Future<List<AndroidTtsEngineInfo>> getEngines();
  Future<List<AndroidTtsVoiceInfo>> getVoices();
  Future<AndroidLanguageStatus> checkLanguageAvailability(String locale);
  Future<AndroidTtsSpeakResult> speak({
    required String text,
    required String locale,
    String? voiceName,
    double speechRate = 1.0,
  });
  Future<void> stop();
  Future<bool> openInstallVoiceData();
  Future<void> dispose();
}

class MethodChannelGoogleAndroidTtsBackend implements GoogleAndroidTtsBackend {
  static const MethodChannel _channel =
      MethodChannel('com.lilon.speech/android_tts');

  @override
  Future<({bool initialized, String engine, bool isGoogleEngine})> initEngine({
    bool preferGoogle = true,
    String? enginePackage,
  }) async {
    if (!PlatformSupport.supportsAndroidNativeTts) {
      return (initialized: false, engine: '', isGoogleEngine: false);
    }
    try {
      final res = await _channel.invokeMapMethod<dynamic, dynamic>(
        'initEngine',
        {
          'preferGoogle': preferGoogle,
          if (enginePackage != null) 'enginePackage': enginePackage,
        },
      );
      if (res == null) {
        return (initialized: false, engine: '', isGoogleEngine: false);
      }
      return (
        initialized: (res['initialized'] as bool?) ?? false,
        engine: (res['engine'] as String?) ?? '',
        isGoogleEngine: (res['isGoogleEngine'] as bool?) ?? false,
      );
    } on MissingPluginException {
      return (initialized: false, engine: '', isGoogleEngine: false);
    } on PlatformException {
      return (initialized: false, engine: '', isGoogleEngine: false);
    }
  }

  @override
  Future<List<AndroidTtsEngineInfo>> getEngines() async {
    if (!PlatformSupport.supportsAndroidNativeTts) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>('getEngines');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(AndroidTtsEngineInfo.fromMap)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<AndroidTtsVoiceInfo>> getVoices() async {
    if (!PlatformSupport.supportsAndroidNativeTts) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>('getVoices');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(AndroidTtsVoiceInfo.fromMap)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<AndroidLanguageStatus> checkLanguageAvailability(String locale) async {
    if (!PlatformSupport.supportsAndroidNativeTts) {
      return AndroidLanguageStatus(
        locale: locale,
        available: false,
        missingData: false,
        status: 'desktop_not_applicable',
      );
    }
    try {
      final res = await _channel.invokeMapMethod<dynamic, dynamic>(
        'checkLanguageAvailability',
        {'locale': locale},
      );
      if (res == null) {
        return AndroidLanguageStatus(
          locale: locale,
          available: false,
          missingData: false,
          status: 'unavailable',
        );
      }
      return AndroidLanguageStatus.fromMap(res);
    } catch (_) {
      return AndroidLanguageStatus(
        locale: locale,
        available: false,
        missingData: false,
        status: 'unavailable',
      );
    }
  }

  @override
  Future<AndroidTtsSpeakResult> speak({
    required String text,
    required String locale,
    String? voiceName,
    double speechRate = 1.0,
  }) async {
    if (!PlatformSupport.supportsAndroidNativeTts) {
      return const AndroidTtsSpeakResult(
        played: false,
        status: 'desktop_not_applicable',
      );
    }
    try {
      final res = await _channel.invokeMapMethod<dynamic, dynamic>(
        'speak',
        {
          'text': text,
          'locale': locale,
          if (voiceName != null && voiceName.isNotEmpty) 'voiceName': voiceName,
          'speechRate': speechRate,
        },
      );
      if (res == null) {
        return const AndroidTtsSpeakResult(
          played: false,
          status: 'channel_unavailable',
        );
      }
      return AndroidTtsSpeakResult(
        played: (res['played'] as bool?) ?? false,
        status: (res['status'] as String?) ?? 'unknown',
        voiceUsed: res['voice'] as String?,
      );
    } catch (_) {
      return const AndroidTtsSpeakResult(
        played: false,
        status: 'channel_error',
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<dynamic>('stop');
    } catch (_) {}
  }

  @override
  Future<bool> openInstallVoiceData() async {
    if (!PlatformSupport.supportsAndroidNativeTts) return false;
    try {
      return (await _channel.invokeMethod<bool>('openInstallVoiceData')) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await _channel.invokeMethod<dynamic>('dispose');
    } catch (_) {}
  }
}

/// High-level Google-preferred Android TextToSpeech coordinator.
///
/// Strictly enforces language-specific voice matching:
/// - Prefers Google Speech Services (`com.google.android.tts`) when installed.
/// - Enumerates real voices via `TextToSpeech.getVoices()`.
/// - NEVER substitutes Hindi (`hi-IN`) for Nepali (`ne-NP`) or Nepali for Tamang.
/// - Supports offline-only voice preference and opening Android's official
///   `ACTION_INSTALL_TTS_DATA` settings for missing voice data.
class GoogleAndroidTtsService {
  static const String googleTtsPackage = 'com.google.android.tts';

  /// Strict map from LILON language IDs to their ONLY permitted BCP-47 base
  /// language codes on Android TextToSpeech. Languages absent from this map
  /// have NO officially supported Google Android TTS voice and will NEVER
  /// receive a substitute voice.
  static const Map<String, Set<String>> allowedAndroidBaseLanguages = {
    'es': {'es'},
    'ne': {'ne'},
    'en': {'en'},
    'hi': {'hi'},
    'zh': {'zh', 'cmn'},
  };

  final GoogleAndroidTtsBackend _backend;

  bool _initialized = false;
  String _activeEngine = '';
  bool _isGoogleEngine = false;
  List<AndroidTtsEngineInfo> _engines = const [];
  List<AndroidTtsVoiceInfo> _voices = const [];

  GoogleAndroidTtsService({GoogleAndroidTtsBackend? backend})
      : _backend = backend ?? MethodChannelGoogleAndroidTtsBackend();

  bool get isInitialized => _initialized;
  String get activeEngine => _activeEngine;
  bool get isGoogleEngine => _isGoogleEngine;
  List<AndroidTtsEngineInfo> get engines => List.unmodifiable(_engines);
  List<AndroidTtsVoiceInfo> get voices => List.unmodifiable(_voices);

  Future<bool> initialize({bool preferGoogle = true}) async {
    final initRes = await _backend.initEngine(preferGoogle: preferGoogle);
    _initialized = initRes.initialized;
    _activeEngine = initRes.engine;
    _isGoogleEngine = initRes.isGoogleEngine;
    if (_initialized) {
      await refreshInventory();
    }
    return _initialized;
  }

  Future<void> refreshInventory() async {
    if (!_initialized) return;
    _engines = await _backend.getEngines();
    _voices = await _backend.getVoices();
  }

  /// Returns ONLY voices strictly matching [languageId]'s permitted base codes.
  /// Never returns Hindi voices for Nepali or Nepali voices for Tamang!
  List<AndroidTtsVoiceInfo> voicesForLanguage(
    String languageId, {
    bool offlineOnly = false,
  }) {
    final allowedBases = allowedAndroidBaseLanguages[languageId];
    if (allowedBases == null || allowedBases.isEmpty) {
      return const [];
    }
    final filtered = _voices.where((v) {
      if (v.notInstalled) return false;
      if (offlineOnly && v.networkRequired) return false;
      final base = v.language.toLowerCase();
      final localeBase = v.locale.split(RegExp(r'[-_]')).first.toLowerCase();
      return allowedBases.contains(base) || allowedBases.contains(localeBase);
    }).toList();

    filtered.sort((a, b) {
      // Offline voices first when quality is comparable, then higher quality
      if (a.isOfflineReady != b.isOfflineReady) {
        return a.isOfflineReady ? -1 : 1;
      }
      if (a.quality != b.quality) {
        return b.quality.compareTo(a.quality);
      }
      if (a.isGoogleVoice != b.isGoogleVoice) {
        return a.isGoogleVoice ? -1 : 1;
      }
      return a.latency.compareTo(b.latency);
    });
    return filtered;
  }

  /// Selects the best validated voice for [languageId] and [preferredLocale],
  /// honoring an explicit [preferredVoiceName] only if it strictly belongs to
  /// [languageId].
  AndroidTtsVoiceInfo? selectBestVoice({
    required String languageId,
    required String preferredLocale,
    String? preferredVoiceName,
    bool preferOffline = true,
  }) {
    final candidates = voicesForLanguage(
      languageId,
      offlineOnly: preferOffline,
    );
    final pool = candidates.isNotEmpty
        ? candidates
        : (preferOffline
            ? const <AndroidTtsVoiceInfo>[]
            : voicesForLanguage(languageId, offlineOnly: false));

    if (pool.isEmpty) return null;

    if (preferredVoiceName != null && preferredVoiceName.isNotEmpty) {
      for (final v in pool) {
        if (v.name == preferredVoiceName) return v;
      }
    }

    final normLocale = preferredLocale.replaceAll('_', '-').toLowerCase();
    final exactRegion = pool
        .where((v) => v.locale.replaceAll('_', '-').toLowerCase() == normLocale)
        .toList();
    if (exactRegion.isNotEmpty) return exactRegion.first;
    return pool.first;
  }

  /// Checks whether [locale] is officially supported and installed on the active
  /// Android TTS engine for [languageId].
  Future<AndroidLanguageStatus> checkLanguageStatus({
    required String languageId,
    required String locale,
  }) async {
    final allowed = allowedAndroidBaseLanguages[languageId];
    final base = locale.split(RegExp(r'[-_]')).first.toLowerCase();
    if (allowed == null || !allowed.contains(base)) {
      return AndroidLanguageStatus(
        locale: locale,
        available: false,
        missingData: false,
        status: 'not_supported',
      );
    }
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) {
      return AndroidLanguageStatus(
        locale: locale,
        available: false,
        missingData: false,
        status: 'not_initialized',
      );
    }
    return _backend.checkLanguageAvailability(locale);
  }

  /// Speaks [text] strictly in [languageId] using Google-preferred Android TTS.
  /// Returns `played: false` if the language is unsupported or missing data.
  Future<AndroidTtsSpeakResult> speak({
    required String text,
    required String languageId,
    required String preferredLocale,
    String? preferredVoiceName,
    bool offlineOnly = false,
    double speechRate = 1.0,
  }) async {
    final allowed = allowedAndroidBaseLanguages[languageId];
    if (allowed == null || allowed.isEmpty) {
      return const AndroidTtsSpeakResult(
        played: false,
        status: 'unsupported_language',
      );
    }
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) {
        return const AndroidTtsSpeakResult(
          played: false,
          status: 'engine_unavailable',
        );
      }
    }

    final status = await checkLanguageStatus(
      languageId: languageId,
      locale: preferredLocale,
    );
    if (!status.available) {
      return AndroidTtsSpeakResult(
        played: false,
        status: status.missingData ? 'missing_data' : status.status,
      );
    }

    final chosenVoice = selectBestVoice(
      languageId: languageId,
      preferredLocale: preferredLocale,
      preferredVoiceName: preferredVoiceName,
      preferOffline: offlineOnly,
    );

    if (offlineOnly && _voices.isNotEmpty && chosenVoice == null) {
      return const AndroidTtsSpeakResult(
        played: false,
        status: 'offline_voice_not_installed',
      );
    }

    final res = await _backend.speak(
      text: text,
      locale: chosenVoice?.locale.isNotEmpty == true
          ? chosenVoice!.locale
          : preferredLocale,
      voiceName: chosenVoice?.name,
      speechRate: speechRate,
    );

    return AndroidTtsSpeakResult(
      played: res.played,
      status: res.status,
      voiceUsed: chosenVoice?.name ?? res.voiceUsed,
      engineUsed: _activeEngine,
    );
  }

  Future<void> stop() => _backend.stop();

  Future<bool> openInstallVoiceData() => _backend.openInstallVoiceData();

  Future<void> dispose() async {
    await _backend.dispose();
    _initialized = false;
  }

  @visibleForTesting
  void debugSetVoicesForTest(
    List<AndroidTtsVoiceInfo> voices, {
    String engine = googleTtsPackage,
  }) {
    _initialized = true;
    _activeEngine = engine;
    _isGoogleEngine = engine == googleTtsPackage;
    _voices = List.unmodifiable(voices);
  }
}
