import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/community_welcome_screen.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'services/audio_service.dart';
import 'services/curriculum_repository.dart';
import 'services/database_service.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'utils/platform_support.dart';
import 'widgets/mascot_avatar.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Global error guards so unexpected desktop audio/codec/plugin exceptions
  // log cleanly instead of silently terminating the desktop application.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('[LILON FlutterError] ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('[LILON PlatformError] $error\n$stack');
    return true;
  };

  PlatformSupport.initializeDatabaseFactory();
  runApp(const LilonApp());
}

/// Kept as an alias so any external entrypoints or tests remain compatible.
typedef SpanishLingoApp = LilonApp;

class LilonApp extends StatefulWidget {
  const LilonApp({super.key});

  @override
  State<LilonApp> createState() => _LilonAppState();
}

class _LilonAppState extends State<LilonApp> {
  static const String _welcomeSeenKey = 'lilon_welcome_seen_v4';
  late final AppState _appState;
  bool _welcomeChecked = false;
  bool _welcomeSeen = true;

  @override
  void initState() {
    super.initState();
    _appState = AppState(
      db: DatabaseService(),
      curriculum: CurriculumRepository(),
      audio: AudioService(),
    );
    _appState.init();
    _loadWelcomeFlag();
  }

  Future<void> _loadWelcomeFlag() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool(_welcomeSeenKey) ?? false;
      if (mounted) {
        setState(() {
          _welcomeSeen = seen;
          _welcomeChecked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _welcomeSeen = true;
          _welcomeChecked = true;
        });
      }
    }
  }

  Future<void> _dismissWelcome() async {
    setState(() => _welcomeSeen = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_welcomeSeenKey, true);
    } catch (_) {}
  }

  @override
  void dispose() {
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appState,
      builder: (context, _) {
        return MaterialApp(
          title: 'LILON — Learn Indigenous Languages of Nepal',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode:
              _appState.profile.darkMode ? ThemeMode.dark : ThemeMode.light,
          home: _buildHome(),
        );
      },
    );
  }

  Widget _buildHome() {
    if (_appState.loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MascotAvatar(mood: MascotMood.encouraging, size: 100),
                const SizedBox(height: 16),
                const Text(
                  'Could not load LILON offline resources',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 8),
                Text(_appState.loadError!, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      );
    }

    if (!_appState.isLoaded) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Image.asset(
                  'assets/branding/lilon_icon_192.png',
                  width: 116,
                  height: 116,
                  errorBuilder: (_, __, ___) => const MascotAvatar(
                    character: CharacterType.adultFemale,
                    mood: MascotMood.happy,
                    size: 116,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'LILON',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 30,
                  letterSpacing: 1.4,
                  color: AppColors.emerald,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Learn Indigenous Languages of Nepal',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 4),
              const Text(
                '"Speak Your Roots."',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppColors.sky,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!_appState.profile.onboardingCompleted) {
      if (_welcomeChecked && !_welcomeSeen) {
        return CommunityWelcomeScreen(
          appState: _appState,
          isFirstLaunch: true,
          onContinue: _dismissWelcome,
        );
      }
      return OnboardingScreen(appState: _appState);
    }

    return HomeShell(appState: _appState);
  }
}
