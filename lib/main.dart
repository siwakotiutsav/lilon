import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'services/audio_service.dart';
import 'services/curriculum_repository.dart';
import 'services/database_service.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/mascot_avatar.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SpanishLingoApp());
}

class SpanishLingoApp extends StatefulWidget {
  const SpanishLingoApp({super.key});

  @override
  State<SpanishLingoApp> createState() => _SpanishLingoAppState();
}

class _SpanishLingoAppState extends State<SpanishLingoApp> {
  late final AppState _appState;

  @override
  void initState() {
    super.initState();
    _appState = AppState(
      db: DatabaseService(),
      curriculum: CurriculumRepository(),
      audio: AudioService(),
    );
    _appState.init();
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
          title: 'SpanishLingo Offline',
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
                  'Could not load offline curriculum',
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
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MascotAvatar(mood: MascotMood.happy, size: 118),
              SizedBox(height: 18),
              Text(
                'SpanishLingo',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 26,
                  color: AppColors.emerald,
                ),
              ),
              SizedBox(height: 8),
              Text('Loading A1–C1 offline curriculum...'),
            ],
          ),
        ),
      );
    }

    return HomeShell(appState: _appState);
  }
}
