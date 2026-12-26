import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Centralized cross-platform capability & initialization guards for LILON.
///
/// Ensures Windows, Linux, and macOS desktop builds compile cleanly, initialize
/// SQLite via `sqflite_common_ffi`, and never invoke Android-only native
/// bridges (`GoogleAndroidTtsService` / `ACTION_INSTALL_TTS_DATA` / APK intents).
class PlatformSupport {
  static bool? _testIsAndroid;
  static bool? _testIsWindows;
  static bool? _testIsLinux;
  static bool? _testIsMacOS;
  static bool _dbFactoryInitialized = false;

  @visibleForTesting
  static void overrideForTest({
    bool? isAndroid,
    bool? isWindows,
    bool? isLinux,
    bool? isMacOS,
  }) {
    _testIsAndroid = isAndroid;
    _testIsWindows = isWindows;
    _testIsLinux = isLinux;
    _testIsMacOS = isMacOS;
  }

  @visibleForTesting
  static void resetTestOverride() {
    _testIsAndroid = null;
    _testIsWindows = null;
    _testIsLinux = null;
    _testIsMacOS = null;
  }

  static bool get isAndroid =>
      _testIsAndroid ?? (!kIsWeb && Platform.isAndroid);

  static bool get isWindows =>
      _testIsWindows ?? (!kIsWeb && Platform.isWindows);

  static bool get isLinux => _testIsLinux ?? (!kIsWeb && Platform.isLinux);

  static bool get isMacOS => _testIsMacOS ?? (!kIsWeb && Platform.isMacOS);

  static bool get isDesktop => isWindows || isLinux || isMacOS;

  /// Only Android exposes `com.lilon.speech/android_tts` & `ACTION_INSTALL_TTS_DATA`.
  static bool get supportsAndroidNativeTts => isAndroid;

  /// Only Android can invoke the APK package installer directly.
  static bool get supportsApkDirectInstall => isAndroid;

  /// Desktop OSes ignore mobile haptic feedback channels.
  static bool get supportsHaptics => isAndroid || (!kIsWeb && Platform.isIOS);

  static String get platformDisplayName {
    if (isAndroid) return 'Android';
    if (isWindows) return 'Windows';
    if (isLinux) return 'Linux';
    if (isMacOS) return 'macOS';
    return 'Cross-Platform';
  }

  /// Initializes `sqflite_common_ffi` on Windows, Linux, and macOS so SQLite
  /// progress, SRS, streaks, and installed packs work identically on desktop.
  static void initializeDatabaseFactory() {
    if (_dbFactoryInitialized) return;
    if (isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    _dbFactoryInitialized = true;
  }
}
