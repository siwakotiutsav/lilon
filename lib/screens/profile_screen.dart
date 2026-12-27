import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/community_pronunciation_models.dart';
import '../models/language_models.dart';
import '../services/audio_pack_manager.dart';
import '../services/audio_service.dart';
import '../services/google_android_tts_service.dart';
import '../services/google_cloud_tts_service.dart';
import '../services/tts_model_manager.dart';
import '../services/update_service.dart';
import '../services/whisper_model_manager.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/community_voice_banner.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/pulsing_audio_button.dart';
import '../widgets/tactile_button.dart';
import '../widgets/voice_updates_panel.dart';
import 'community_welcome_screen.dart';
import 'language_catalog_screen.dart';

class ProfileScreen extends StatefulWidget {
  final AppState appState;
  final UpdateService? updateService;

  const ProfileScreen({
    super.key,
    required this.appState,
    this.updateService,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final UpdateService _updateService;

  String _installedVersion = '4.5.3';
  bool _checkingUpdates = false;
  UpdateCheckResult? _updateResult;
  bool _downloadingApk = false;
  double _downloadProgress = 0.0;
  String? _downloadStatusText;

  bool _whisperDownloading = false;
  double _whisperProgress = 0.0;
  String? _whisperStatusText;
  bool _whisperVerifying = false;

  String? _downloadingTtsModelId;
  double _ttsDownloadProgress = 0.0;
  String? _ttsStatusText;

  String? _downloadingAudioPackLangId;
  double _audioPackProgress = 0.0;
  String? _audioPackStatusText;

  String? _voiceTestStatus;
  bool _updatingVoices = false;
  String? _voiceUpdateStatus;
  final TextEditingController _cloudProxyController = TextEditingController();

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    _updateService = widget.updateService ?? UpdateService();
    _cloudProxyController.text = appState.audio.googleCloudTts.config.proxyBaseUrl;
    _loadInstalledVersion();
    appState.audio.refreshWhisperStatus();
    appState.audio.refreshTtsModelStatus();
  }

  @override
  void dispose() {
    _cloudProxyController.dispose();
    super.dispose();
  }

  Future<void> _testActiveVoice() async {
    appState.hapticLight();
    setState(() => _voiceTestStatus = 'Testing voice...');
    final res = await appState.testActiveVoice();
    if (!mounted) return;
    setState(() {
      _voiceTestStatus = res.played
          ? 'Played via: ${res.message}'
          : res.message;
    });
  }

  Future<void> _updateVoicesNow() async {
    appState.hapticLight();
    setState(() {
      _updatingVoices = true;
      _voiceUpdateStatus = 'Checking community voice catalog...';
    });
    final res = await appState.updateVoicesNow(
      onStatus: (msg) {
        if (mounted) setState(() => _voiceUpdateStatus = msg);
      },
    );
    if (!mounted) return;
    setState(() {
      _updatingVoices = false;
      _voiceUpdateStatus = res.message;
    });
  }

  Future<void> _openCloudTtsConfigDialog() async {
    final current = appState.audio.googleCloudTts.config;
    _cloudProxyController.text = current.proxyBaseUrl;
    bool enabled = current.enabled;
    final saved = await showDialog<CloudTtsConfig>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Optional Google Cloud TTS'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Disabled by default (\$0 cost). Uses your own secure HTTPS backend proxy — never embeds Google Cloud credentials in the app. Client budget cap: 5,000 chars/day (50,000/month) with local caching.',
                  style: TextStyle(fontSize: 12.5, height: 1.35),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Cloud TTS Proxy'),
                  value: enabled,
                  onChanged: (v) => setDialogState(() => enabled = v),
                ),
                TextField(
                  controller: _cloudProxyController,
                  decoration: const InputDecoration(
                    labelText: 'Secure Proxy Base URL (https://...)',
                    hintText: 'https://your-lilon-tts-proxy.run.app',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(
                current.copyWith(
                  enabled: enabled,
                  proxyBaseUrl: _cloudProxyController.text.trim(),
                ),
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != null && mounted) {
      appState.configureGoogleCloudTts(saved);
      setState(() {
        _voiceTestStatus = saved.isConfiguredAndEnabled
            ? 'Optional Google Cloud TTS proxy enabled (daily cap: ${saved.dailyCharLimit} chars).'
            : 'Google Cloud TTS disabled (offline/device voices active).';
      });
    }
  }

  Future<void> _downloadAudioPack(AudioPackSpec spec) async {
    appState.hapticMedium();
    setState(() {
      _downloadingAudioPackLangId = spec.languageId;
      _audioPackProgress = 0.0;
      _audioPackStatusText =
          'Downloading ${spec.languageName} audio pack (${spec.sizeLabel})...';
    });
    try {
      await appState.installAudioPack(
        spec,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _audioPackProgress = p.progress;
            _audioPackStatusText = p.statusText;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloadingAudioPackLangId = null;
        _audioPackStatusText =
            '${spec.languageName} audio pack v${spec.version} SHA-256 verified offline!';
      });
    } on AudioPackDownloadCancelledException {
      if (!mounted) return;
      setState(() {
        _downloadingAudioPackLangId = null;
        _audioPackStatusText = 'Audio pack download cancelled.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadingAudioPackLangId = null;
        _audioPackStatusText = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _removeAudioPack(AudioPackSpec spec) async {
    appState.hapticLight();
    await appState.removeAudioPack(spec.languageId);
    if (!mounted) return;
    setState(() {
      _audioPackStatusText =
          '${spec.languageName} audio pack removed (${spec.sizeLabel} freed; lesson progress preserved).';
    });
  }

  Future<void> _downloadTtsVoice(TtsVoiceModelSpec spec) async {
    appState.hapticMedium();
    setState(() {
      _downloadingTtsModelId = spec.modelId;
      _ttsDownloadProgress = 0.0;
      _ttsStatusText = 'Downloading ${spec.displayName} (${spec.sizeLabel})...';
    });
    try {
      await appState.audio.downloadTtsModel(
        spec,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _ttsDownloadProgress = p.progress;
            _ttsStatusText = p.statusText;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloadingTtsModelId = null;
        _ttsStatusText = '${spec.displayName} installed & ready offline!';
      });
    } on TtsDownloadCancelledException {
      if (!mounted) return;
      setState(() {
        _downloadingTtsModelId = null;
        _ttsStatusText = 'Voice download cancelled.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadingTtsModelId = null;
        _ttsStatusText = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _deleteTtsVoice(TtsVoiceModelSpec spec) async {
    appState.hapticLight();
    await appState.audio.deleteTtsModel(spec);
    if (!mounted) return;
    setState(() {
      _ttsStatusText =
          '${spec.displayName} removed (${spec.sizeLabel} freed; progress preserved).';
    });
  }

  Future<void> _downloadWhisperModel(WhisperModelTier tier) async {
    appState.hapticMedium();
    setState(() {
      _whisperDownloading = true;
      _whisperProgress = 0.0;
      _whisperStatusText =
          'Downloading ${tier.displayName} (${tier.sizeLabel})...';
    });
    try {
      await appState.audio.downloadWhisperModel(
        tier: tier,
        warmLanguageCode:
            appState.activeSpeechCapabilities.asrLanguageCode ?? 'es',
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _whisperProgress = p.progress;
            _whisperStatusText = p.statusText;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _whisperDownloading = false;
        _whisperStatusText =
            '${tier.displayName} installed & SHA-256 verified offline!';
      });
    } on WhisperDownloadCancelledException {
      if (!mounted) return;
      setState(() {
        _whisperDownloading = false;
        _whisperStatusText = 'Download cancelled.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _whisperDownloading = false;
        _whisperStatusText = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _verifyWhisperIntegrity(WhisperModelTier tier) async {
    appState.hapticLight();
    setState(() {
      _whisperVerifying = true;
      _whisperStatusText = 'Verifying SHA-256 checksums for ${tier.displayName}...';
    });
    final ok = await appState.audio.whisperModels.verifyIntegrity(tier: tier);
    if (!mounted) return;
    setState(() {
      _whisperVerifying = false;
      _whisperStatusText = ok
          ? 'Integrity check passed! All 3 ONNX files for ${tier.displayName} verified.'
          : 'Integrity mismatch detected. Please re-download ${tier.displayName}.';
    });
  }

  Future<void> _deleteWhisperModel(WhisperModelTier tier) async {
    appState.hapticLight();
    await appState.audio.deleteWhisperModel(tier: tier);
    if (!mounted) return;
    setState(() {
      _whisperStatusText = '${tier.displayName} removed to free ${tier.sizeLabel}.';
    });
  }

  Future<void> _loadInstalledVersion() async {
    final ver = await _updateService.getInstalledVersion();
    if (mounted) {
      setState(() => _installedVersion = ver);
    }
  }

  Future<void> _checkForUpdatesManually() async {
    appState.hapticLight();
    setState(() {
      _checkingUpdates = true;
      _downloadStatusText = null;
    });
    final res = await _updateService.checkForUpdates();
    if (mounted) {
      setState(() {
        _checkingUpdates = false;
        _updateResult = res;
      });
    }
  }

  Future<void> _downloadAndInstall(ReleaseInfo release) async {
    appState.hapticMedium();
    setState(() {
      _downloadingApk = true;
      _downloadProgress = 0.0;
      _downloadStatusText = 'Downloading ${release.apkFileName}...';
    });

    try {
      final path = await _updateService.downloadApk(
        release: release,
        onProgress: (ratio, received, total) {
          if (!mounted) return;
          final mbDone = (received / (1024 * 1024)).toStringAsFixed(1);
          final mbTotal =
              total > 0 ? (total / (1024 * 1024)).toStringAsFixed(1) : '?';
          setState(() {
            _downloadProgress = ratio;
            _downloadStatusText = 'Downloading: $mbDone MB / $mbTotal MB';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloadingApk = false;
        _downloadStatusText = 'Download complete! Opening Android installer...';
      });
      final openRes = await _updateService.installApk(path);
      if (!mounted) return;
      if (openRes.message != 'done' && openRes.message.isNotEmpty) {
        setState(() {
          _downloadStatusText =
              'Saved APK to $path (${openRes.message}). Tap it in Files to install.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadingApk = false;
        _downloadStatusText = 'Download failed: $e';
      });
    }
  }

  void _showDailyGoalSheet(BuildContext context) {
    final goals = [
      (20, 'Casual', '1 lesson / day'),
      (50, 'Regular', '2–3 lessons / day'),
      (100, 'Serious', '4–5 lessons / day'),
      (150, 'Intense', 'Immersion pace'),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose Daily XP Goal',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                ...goals.map((g) {
                  final selected = appState.profile.dailyGoalXp == g.$1;
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    selected: selected,
                    leading: Icon(
                      Icons.flag_rounded,
                      color: selected ? AppColors.emerald : AppColors.sky,
                    ),
                    title: Text(
                      '${g.$2} — ${g.$1} XP/day',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(g.$3),
                    trailing: selected
                        ? const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.emerald,
                          )
                        : null,
                    onTap: () {
                      appState.setDailyGoal(g.$1);
                      Navigator.pop(ctx);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showExportDialog(BuildContext context) async {
    final jsonStr = await appState.exportBackupJson();
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Export Progress Backup (.json)'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Save your complete offline progress (XP, streaks, streak freezes, lessons, mid-lesson checkpoints, SRS intervals, and settings) as a JSON file or copy it to clipboard.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 160,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      jsonStr,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final path = await appState.saveBackupFile();
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Saved backup file: $path')),
                );
              },
              child: const Text('Save File'),
            ),
            FilledButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: jsonStr));
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Backup JSON copied to clipboard!'),
                  ),
                );
              },
              child: const Text('Copy JSON'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showImportDialog(BuildContext context) async {
    final controller = TextEditingController();
    final savedFiles = await appState.listBackupFiles();
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Import Progress Backup (.json)'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (savedFiles.isNotEmpty) ...[
                    const Text(
                      'Restore from saved local backup:',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...savedFiles.take(3).map((file) {
                      final name = file.path.split(RegExp(r'[/\\]')).last;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.description_outlined),
                        title: Text(name, style: const TextStyle(fontSize: 12)),
                        onTap: () async {
                          final raw = await file.readAsString();
                          await appState.importBackupJson(raw);
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Progress restored from file!'),
                            ),
                          );
                        },
                      );
                    }),
                    const Divider(),
                  ],
                  const Text(
                    'Or paste exported JSON below:',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText: '{"app": "spanish_lingo_offline", ...}',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await appState.importBackupJson(controller.text);
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Backup imported successfully!'),
                    ),
                  );
                } catch (e) {
                  if (!ctx.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Invalid backup JSON: $e')),
                  );
                }
              },
              child: const Text('Restore'),
            ),
          ],
        );
      },
    );
    controller.dispose();
  }

  void _confirmReset(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All Progress?'),
        content: const Text(
          'This clears local XP, streaks, completed lessons, and SRS memory. Consider exporting a JSON backup first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
            onPressed: () async {
              await appState.resetAllProgress();
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
            },
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = appState.profile;
    final totalLessons = appState.curriculum.allLessons.length;
    final doneLessons = appState.totalCompletedLessons;
    final level = (profile.totalXp ~/ 250) + 1;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        // Hero Profile Header with chosen Avatar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                MascotAvatar.fromId(
                  avatarId: profile.avatarId,
                  clothingPack: appState.activeClothingPack,
                  mood: MascotMood.neutral,
                  size: 84,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'LILON Learner',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${appState.activeCourse.name} (${appState.activeDialect.name}) • ${CharacterType.fromId(profile.avatarId).name}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: CharacterType.fromId(profile.avatarId)
                              .accentColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Level $level • 100% Offline • Unlimited Practice',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: (profile.totalXp % 250) / 250.0,
                          minHeight: 8,
                          valueColor: const AlwaysStoppedAnimation(
                            AppColors.emerald,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${250 - (profile.totalXp % 250)} XP to Level ${level + 1}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Daily Goal Progress Card
        Card(
          child: InkWell(
            onTap: () => _showDailyGoalSheet(context),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  SizedBox(
                    width: 62,
                    height: 62,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: appState.dailyGoalProgress,
                          strokeWidth: 7,
                          backgroundColor: Colors.grey.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation(
                            appState.dailyGoalProgress >= 1
                                ? AppColors.emerald
                                : AppColors.sky,
                          ),
                          strokeCap: StrokeCap.round,
                        ),
                        Text(
                          '${(appState.dailyGoalProgress * 100).round()}%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Daily XP Goal',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${appState.todayXp} / ${profile.dailyGoalXp} XP earned today',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  const Text(
                    'EDIT',
                    style: TextStyle(
                      color: AppColors.sky,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Key Stats Grid
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.75,
          children: [
            _StatTile(
              icon: Icons.bolt_rounded,
              color: AppColors.gold,
              value: '${profile.totalXp}',
              label: 'Total XP',
            ),
            _StatTile(
              icon: Icons.local_fire_department_rounded,
              color: AppColors.streakOrange,
              value: '${profile.currentStreak}d (Best ${profile.longestStreak}d)',
              label: 'Current Streak',
            ),
            _StatTile(
              icon: Icons.track_changes_rounded,
              color: AppColors.emerald,
              value: '${profile.accuracyPercent.round()}%',
              label: 'Accuracy',
            ),
            _StatTile(
              icon: Icons.school_rounded,
              color: AppColors.purple,
              value: '${appState.masteredVocabCount} / ${appState.curriculum.allVocab.length}',
              label: 'Words Mastered',
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Gentle Streak Freeze Protection Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.sky.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.ac_unit_rounded,
                    color: AppColors.sky,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Streak Freeze Protection: ${profile.streakFreezes} / 2 ready',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Automatically saves your streak if you miss 1 day. Refills every 7-day streak!',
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
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: AppColors.emerald),
                const SizedBox(width: 10),
                Text(
                  'Lessons Completed: $doneLessons / $totalLessons (A1–C1)',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 35-Day Streak Calendar Heatmap
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '35-Day Streak Calendar',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                const SizedBox(height: 12),
                _StreakCalendarGrid(appState: appState),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Profile Avatar Picker
        const Text(
          'PROFILE AVATAR',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.emerald,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose Your Learning Companion',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'Shown on your profile and lesson celebrations.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: CharacterType.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (ctx, idx) {
                      final c = CharacterType.values[idx];
                      final selected = profile.avatarId == c.id;
                      return GestureDetector(
                        key: ValueKey('avatar_pick_${c.id}'),
                        onTap: () => appState.setProfileAvatar(c.id),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 84,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? c.accentColor.withValues(alpha: 0.16)
                                : Theme.of(ctx)
                                    .colorScheme
                                    .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? c.accentColor
                                  : Theme.of(ctx).colorScheme.outline,
                              width: selected ? 2.5 : 1.5,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              MascotAvatar(
                                character: c,
                                clothingPack: appState.activeClothingPack,
                                mood: selected
                                    ? MascotMood.happy
                                    : MascotMood.neutral,
                                size: 54,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  color: selected ? c.accentColor : null,
                                ),
                              ),
                              Text(
                                c.tagline.split(' ').last,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(ctx)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // LANGUAGES & PACKS (Multilingual LILON Selector)
        Text(
          appState.strings.t('languages_and_packs'),
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.emerald,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                key: const ValueKey('profile_open_language_catalog'),
                leading: const Icon(
                  Icons.translate_rounded,
                  color: AppColors.emerald,
                ),
                title: Text(
                  'Learning: ${appState.activeCourse.name} (${appState.activeDialect.name})',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${appState.enrolledLanguages.length} enrolled • Manage offline packs, dialects & cultural attire',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LanguageCatalogScreen(appState: appState),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.language_rounded),
                title: const Text(
                  'Interface Language',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  LilonLanguageCatalog.interfaceLanguages
                      .firstWhere(
                        (l) => l.code == profile.interfaceLanguage,
                        orElse: () =>
                            LilonLanguageCatalog.interfaceLanguages.first,
                      )
                      .nativeName,
                ),
                trailing: DropdownButton<String>(
                  value: profile.interfaceLanguage,
                  underline: const SizedBox.shrink(),
                  items: LilonLanguageCatalog.interfaceLanguages
                      .map(
                        (l) => DropdownMenuItem(
                          value: l.code,
                          child: Text(l.nativeName),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) appState.setInterfaceLanguage(val);
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Settings Card
        const Text(
          'SETTINGS & AUDIO',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.sky,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.dark_mode_rounded),
                title: const Text(
                  'Dark Mode',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Switch between crisp light and dark UI'),
                value: profile.darkMode,
                onChanged: appState.toggleDarkMode,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.record_voice_over_rounded),
                title: const Text(
                  'Spanish TTS Dialect',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  profile.ttsLocale == 'es-MX'
                      ? 'Latin America (es-MX)'
                      : 'Spain (es-ES)',
                ),
                trailing: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'es-MX', label: Text('MX')),
                    ButtonSegment(value: 'es-ES', label: Text('ES')),
                  ],
                  selected: {profile.ttsLocale},
                  onSelectionChanged: (s) {
                    appState.setTtsLocale(s.first);
                    appState.audio.speak('¡Hola! Bienvenido a LILON.');
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.speed_rounded),
                title: const Text(
                  'Pronunciation Playback Speed',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: ValueListenableBuilder<double>(
                    valueListenable: appState.audio.playbackSpeedNotifier,
                    builder: (_, spd, __) => PlaybackSpeedBar(
                      currentSpeed: spd,
                      onChanged: appState.setPlaybackSpeed,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.vibration_rounded),
                title: const Text(
                  'Tactile Haptic Feedback',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                value: profile.hapticsEnabled,
                onChanged: appState.toggleHaptics,
              ),
              const Divider(height: 1),
              _buildVoiceEngineSettingsSection(context),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // OFFLINE AUDIO PACKS (Pre-Generated Word & Sentence Clips)
        const Text(
          'OFFLINE AUDIO PACKS (PRONUNCIATION CLIPS)',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.emerald,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Download SHA-256 verified offline word & sentence audio packs per language. Removing an audio pack frees storage without deleting your learning progress.',
                  style: TextStyle(fontSize: 12.5, height: 1.35),
                ),
                if (_downloadingAudioPackLangId != null) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: _audioPackProgress,
                    valueColor:
                        const AlwaysStoppedAnimation(AppColors.emerald),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _audioPackStatusText ?? 'Installing audio pack...',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: appState.audioPacks.cancelDownload,
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ] else if (_audioPackStatusText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _audioPackStatusText!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.emeraldDark,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ...AudioPackManager.catalog.map((spec) {
                  final installed =
                      appState.isAudioPackInstalled(spec.languageId);
                  final busy = _downloadingAudioPackLangId != null;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${spec.languageName} • ${spec.dialectName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                '${spec.coverageLabel} • ${spec.sizeLabel} • v${spec.version}\n${spec.license} • ${spec.verificationStatus}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (installed)
                          OutlinedButton(
                            key: ValueKey('remove_ap_${spec.languageId}'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.coral,
                            ),
                            onPressed: busy ? null : () => _removeAudioPack(spec),
                            child: const Text('Remove'),
                          )
                        else
                          FilledButton(
                            key: ValueKey('download_ap_${spec.languageId}'),
                            onPressed:
                                busy ? null : () => _downloadAudioPack(spec),
                            child: Text(spec.sizeLabel),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // OFFLINE VOICE PACKS (sherpa-onnx Neural TTS — Nepali & Core Languages)
        const Text(
          'OFFLINE VOICE PACKS (SHERPA-ONNX NEURAL TTS)',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.sky,
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<Set<String>>(
          valueListenable: appState.audio.installedTtsModelIdsNotifier,
          builder: (ctx, installedIds, _) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Download optional offline neural voices (no login or API token required). Removing a voice frees storage without touching your progress.',
                      style: TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                    if (_downloadingTtsModelId != null) ...[
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: _ttsDownloadProgress,
                        valueColor:
                            const AlwaysStoppedAnimation(AppColors.sky),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _ttsStatusText ?? 'Downloading...',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: appState.audio.cancelTtsDownload,
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                    ] else if (_ttsStatusText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _ttsStatusText!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.emeraldDark,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    ...TtsModelManager.catalog.map((spec) {
                      final installed = installedIds.contains(spec.modelId);
                      final busy = _downloadingTtsModelId != null;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    spec.displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '${spec.dialectId} • ${spec.sizeLabel} • ${spec.license} • ${spec.statusLabel}',
                                    style: Theme.of(ctx)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (installed)
                              OutlinedButton(
                                key: ValueKey('remove_tts_${spec.modelId}'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.coral,
                                ),
                                onPressed: busy
                                    ? null
                                    : () => _deleteTtsVoice(spec),
                                child: const Text('Remove'),
                              )
                            else
                              FilledButton(
                                key: ValueKey('download_tts_${spec.modelId}'),
                                onPressed: busy
                                    ? null
                                    : () => _downloadTtsVoice(spec),
                                child: Text(spec.sizeLabel),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),

        // SPEAKING ENGINE (Optional On-Demand Multilingual Whisper Model Manager)
        const Text(
          'SPEAKING ENGINE (MULTILINGUAL WHISPER)',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.emerald,
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<Set<WhisperModelTier>>(
          valueListenable: appState.audio.installedTiersNotifier,
          builder: (ctx, installedTiers, _) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const MascotAvatar(
                          character: CharacterType.parrot,
                          mood: MascotMood.speaking,
                          size: 46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Offline Multilingual Whisper (sherpa-onnx)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Supports Spanish & English (verified) and Nepali, Hindi & Mandarin (experimental). Indigenous Nepal languages stay disabled until dedicated models exist.',
                                style: Theme.of(ctx)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_whisperDownloading) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: _whisperProgress > 0 ? _whisperProgress : null,
                          minHeight: 10,
                          valueColor:
                              const AlwaysStoppedAnimation(AppColors.emerald),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: appState.audio.cancelWhisperDownload,
                          child: const Text(
                            'Cancel Download',
                            style: TextStyle(color: AppColors.coral),
                          ),
                        ),
                      ),
                    ],
                    if (_whisperStatusText != null) ...[
                      Text(
                        _whisperStatusText!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _whisperStatusText!.contains('failed') ||
                                  _whisperStatusText!.contains('No internet') ||
                                  _whisperStatusText!.contains('mismatch') ||
                                  _whisperStatusText!.contains('cancelled')
                              ? AppColors.coral
                              : AppColors.emeraldDark,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    ...WhisperModelTier.values.map((tier) {
                      final isInstalled = installedTiers.contains(tier);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${tier.displayName} (${tier.sizeLabel})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                if (isInstalled)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.emerald,
                                    size: 18,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${tier.summary} • v${tier.version} • ${tier.license}',
                              style: Theme.of(ctx)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(fontSize: 11.5),
                            ),
                            const SizedBox(height: 8),
                            if (!isInstalled)
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  key: ValueKey(
                                    'settings_download_whisper_${tier.name}',
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        tier == WhisperModelTier.tiny
                                            ? AppColors.emerald
                                            : AppColors.sky,
                                  ),
                                  onPressed: _whisperDownloading
                                      ? null
                                      : () => _downloadWhisperModel(tier),
                                  icon: const Icon(
                                    Icons.download_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Download ${tier.name.toUpperCase()} (${tier.sizeLabel})',
                                  ),
                                ),
                              )
                            else
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: _whisperVerifying
                                          ? null
                                          : () => _verifyWhisperIntegrity(tier),
                                      icon: const Icon(
                                        Icons.verified_user_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Verify SHA-256'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.coral,
                                    ),
                                    onPressed: () => _deleteWhisperModel(tier),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Remove'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),

        // APP UPDATES (Zero-Token Public Releases-Only Updater — Strictly Manual)
        const Text(
          'APP UPDATES',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.purple,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.system_update_rounded,
                      color: AppColors.purple,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Installed Version: v$_installedVersion',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'Manual check • Zero tokens • Public ${UpdateService.publicReleasesRepo}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  key: const ValueKey('profile_community_contributors_btn'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CommunityWelcomeScreen(appState: appState),
                    ),
                  ),
                  icon: const Icon(Icons.groups_rounded),
                  label: const Text('Community Contributors & Attribution'),
                ),
                const SizedBox(height: 12),
                TactileButton(
                  color: AppColors.purple,
                  onPressed: (_checkingUpdates || _downloadingApk)
                      ? null
                      : _checkForUpdatesManually,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_checkingUpdates)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      else
                        const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      const SizedBox(width: 8),
                      Text(
                        _checkingUpdates
                            ? 'CHECKING GITHUB RELEASES...'
                            : 'CHECK FOR UPDATES',
                      ),
                    ],
                  ),
                ),
                if (_updateResult != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_updateResult!.status ==
                                  UpdateCheckStatus.updateAvailable
                              ? AppColors.emerald
                              : _updateResult!.status ==
                                      UpdateCheckStatus.upToDate
                                  ? AppColors.sky
                                  : AppColors.streakOrange)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _updateResult!.message,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        if (_updateResult!.release != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _updateResult!.release!.releaseNotes,
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                          const SizedBox(height: 12),
                          if (_downloadingApk) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: _downloadProgress > 0
                                    ? _downloadProgress
                                    : null,
                                minHeight: 10,
                                valueColor: const AlwaysStoppedAnimation(
                                  AppColors.emerald,
                                ),
                              ),
                            ),
                            if (_downloadStatusText != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  _downloadStatusText!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ] else
                            TactileButton(
                              color: AppColors.emerald,
                              onPressed: () =>
                                  _downloadAndInstall(_updateResult!.release!),
                              child: Text(
                                'DOWNLOAD & INSTALL ${_updateResult!.release!.tagName}',
                              ),
                            ),
                        ],
                        if (!_downloadingApk && _downloadStatusText != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              _downloadStatusText!,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Offline JSON Backup Card
        const Text(
          'OFFLINE DATA BACKUP (.JSON)',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.emerald,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TactileButton(
                color: AppColors.emerald,
                onPressed: () => _showExportDialog(context),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.upload_file_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    SizedBox(width: 6),
                    Text('EXPORT JSON'),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TactileButton(
                color: AppColors.sky,
                onPressed: () => _showImportDialog(context),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.download_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 6),
                    Text('IMPORT JSON'),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // ABOUT LILON
        Text(
          appState.strings.t('about_lilon'),
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 12,
            letterSpacing: 0.8,
            color: AppColors.teal,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'LILON — Learn Indigenous Languages of Nepal',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                const SizedBox(height: 2),
                const Text(
                  '"Speak Your Roots."',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: AppColors.emerald,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Noncommercial offline-first multilingual hobby platform preserving the verified Spanish learning engine while building community-verified courses for Nepal\'s indigenous and regional languages. Working brand name pending final trademark clearance. '
                  'Audited sources tracked: ${LilonLanguageCatalog.linguisticSources.length}.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            onPressed: () => _confirmReset(context),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.coral,
            ),
            label: const Text(
              'Reset Local Progress',
              style: TextStyle(color: AppColors.coral),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceEngineSettingsSection(BuildContext context) {
    final activeLang = appState.profile.activeLanguageId;
    final activeCourseName = appState.activeCourse.name;
    final androidSupported =
        GoogleAndroidTtsService.allowedAndroidBaseLanguages.containsKey(activeLang);
    final cloudSupported = GoogleCloudTtsCatalog.isLanguageSupported(activeLang);
    final androidVoices = appState.audio.availableAndroidVoicesFor(activeLang);
    final selectedAndroidVoice = appState.audio.selectedAndroidVoiceFor(activeLang);
    final cloudConfig = appState.audio.googleCloudTts.config;
    final isGoogleEngine = appState.audio.googleAndroidTts.isGoogleEngine;

    final allowedPrefs = [
      SpeechProviderPreference.automatic,
      SpeechProviderPreference.offlinePreferred,
      if (cloudSupported) SpeechProviderPreference.cloudPreferred,
      SpeechProviderPreference.openSourceOffline,
    ];
    final currentPref = allowedPrefs.contains(appState.audio.providerPreference)
        ? appState.audio.providerPreference
        : SpeechProviderPreference.automatic;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.spatial_audio_off_rounded, color: AppColors.sky, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Voice Settings ($activeCourseName)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
              if (androidSupported)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isGoogleEngine ? AppColors.emerald : AppColors.sky)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isGoogleEngine ? 'Google Android TTS' : 'Android TTS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: isGoogleEngine ? AppColors.emerald : AppColors.sky,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            androidSupported
                ? 'Priority: Native Recording -> Google Android TTS -> Optional Cloud -> Offline Pack.'
                : 'Google Android/Cloud TTS does not support $activeCourseName yet. LILON uses verified recordings or local packs only — never a wrong language.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<SpeechProviderPreference>(
            key: const ValueKey('voice_provider_dropdown'),
            initialValue: currentPref,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Voice Mode',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: allowedPrefs
                .map(
                  (p) => DropdownMenuItem(
                    value: p,
                    child: Text(p.label, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) {
                appState.setSpeechProviderPreference(val);
              }
            },
          ),
          if (androidVoices.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const ValueKey('android_voice_picker_dropdown'),
              initialValue: selectedAndroidVoice != null &&
                      androidVoices.any((v) => v.name == selectedAndroidVoice)
                  ? selectedAndroidVoice
                  : '',
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Available Device Voice',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Automatic (Best available)'),
                ),
                ...androidVoices.map(
                  (v) => DropdownMenuItem(
                    value: v.name,
                    child: Text(v.displayName, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (val) {
                appState.setPreferredAndroidVoice(
                  activeLang,
                  (val == null || val.isEmpty) ? null : val,
                );
              },
            ),
          ],
          const SizedBox(height: 10),
          DropdownButtonFormField<CommunityVoiceMode>(
            key: const ValueKey('community_voice_mode_dropdown'),
            initialValue: appState.communityVoiceMode,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Community Human Voice Mode',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: CommunityVoiceMode.values
                .map(
                  (m) => DropdownMenuItem(
                    value: m,
                    child: Text(m.label, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) {
                appState.setCommunityVoiceMode(val);
              }
            },
          ),
          const SizedBox(height: 10),
          CommunityVoiceBanner(
            appState: appState,
            margin: const EdgeInsets.only(bottom: 10),
          ),
          SwitchListTile(
            key: const ValueKey('profile_prefer_community_voice_switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              'Default to Best Community Voice',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            subtitle: const Text(
              'Automatically plays highest-rated human recordings when available before device TTS.',
              style: TextStyle(fontSize: 11.5),
            ),
            value: appState.preferCommunityVoice,
            onChanged: (v) {
              appState.setPreferCommunityVoice(v);
              setState(() {});
            },
          ),
          const SizedBox(height: 6),
          VoiceUpdatesPanel(appState: appState),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('update_voices_now_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.prayerTeal,
                ),
                onPressed: _updatingVoices ? null : _updateVoicesNow,
                icon: _updatingVoices
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(_updatingVoices ? 'Updating...' : 'Update Voices'),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('voice_settings_test_btn'),
                onPressed: _testActiveVoice,
                icon: const Icon(Icons.volume_up_rounded, size: 18),
                label: const Text('Test Voice'),
              ),
              if (androidSupported)
                OutlinedButton.icon(
                  key: const ValueKey('voice_settings_install_android_btn'),
                  onPressed: () async {
                    final opened = await appState.openAndroidVoiceDataSettings();
                    if (!mounted) return;
                    setState(() {
                      _voiceTestStatus = opened
                          ? 'Opened Android Speech Settings -> Install voice data.'
                          : 'Open Android Settings -> Text-to-speech -> Install voice data.';
                    });
                  },
                  icon: const Icon(Icons.download_for_offline_outlined, size: 18),
                  label: const Text('Install Voice Data'),
                ),
              if (cloudSupported)
                OutlinedButton.icon(
                  key: const ValueKey('voice_settings_cloud_btn'),
                  onPressed: _openCloudTtsConfigDialog,
                  icon: Icon(
                    cloudConfig.isConfiguredAndEnabled
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_off_rounded,
                    size: 18,
                  ),
                  label: Text(
                    cloudConfig.isConfiguredAndEnabled
                        ? 'Cloud TTS: On'
                        : 'Cloud TTS: Off',
                  ),
                ),
            ],
          ),
          if (_voiceUpdateStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              _voiceUpdateStatus!,
              key: const ValueKey('voice_update_status_text'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.prayerTeal,
                  ),
            ),
          ],
          if (_voiceTestStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              _voiceTestStatus!,
              key: const ValueKey('voice_test_status_text'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.emerald,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _StatTile({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakCalendarGrid extends StatelessWidget {
  final AppState appState;

  const _StreakCalendarGrid({required this.appState});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = List.generate(35, (i) {
      return now.subtract(Duration(days: 34 - i));
    });

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: days.length,
      itemBuilder: (context, idx) {
        final dt = days[idx];
        final key =
            '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        final activity = appState.dailyActivities[key];
        final xp = activity?.xp ?? 0;
        final metGoal = xp >= appState.profile.dailyGoalXp;
        final isToday = idx == 34;

        Color fill =
            Theme.of(context).colorScheme.outline.withValues(alpha: 0.25);
        if (metGoal) {
          fill = AppColors.streakOrange;
        } else if (xp > 0) {
          fill = AppColors.gold.withValues(alpha: 0.7);
        }

        return Tooltip(
          message: '$key: $xp XP',
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(8),
              border: isToday
                  ? Border.all(color: AppColors.emerald, width: 2)
                  : null,
            ),
            child: Text(
              '${dt.day}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: xp > 0 ? Colors.white : null,
              ),
            ),
          ),
        );
      },
    );
  }
}
