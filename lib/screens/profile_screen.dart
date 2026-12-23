import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/tactile_button.dart';

class ProfileScreen extends StatelessWidget {
  final AppState appState;

  const ProfileScreen({super.key, required this.appState});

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
          title: const Text('Export Progress Backup (JSON)'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Save your complete offline progress (XP, streaks, lessons, SRS intervals, and settings) as a JSON file or copy it to clipboard.',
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
          title: const Text('Import Progress Backup (JSON)'),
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
        // Hero Profile Header
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const MascotWidget(mood: MascotMood.happy, size: 78),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Spanish Learner',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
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
                    appState.audio.speak('¡Hola! Bienvenido a SpanishLingo.');
                  },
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
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Offline JSON Backup Card
        const Text(
          'OFFLINE BACKUP (JSON)',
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
                    Icon(Icons.upload_file_rounded, color: Colors.white, size: 20),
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
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            onPressed: () => _confirmReset(context),
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.coral),
            label: const Text(
              'Reset Local Progress',
              style: TextStyle(color: AppColors.coral),
            ),
          ),
        ),
      ],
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

        Color fill = Theme.of(context).colorScheme.outline.withValues(alpha: 0.25);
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
