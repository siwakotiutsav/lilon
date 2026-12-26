import 'package:material_ui/material_ui.dart';

import '../services/community_catalog_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Dedicated, easy-to-find "Voice Packs & Updates" panel (v4.4.0 Section 4.2).
///
/// Displays installed vs. available clips on GitHub, last checked timestamp,
/// `"Auto-check for new voices daily"` toggle, and a one-tap `"Check & Update Voices"`
/// button with live progress bar (downloads only missing/updated SHA-256 clips
/// and refreshes playback immediately without restart).
class VoiceUpdatesPanel extends StatefulWidget {
  final AppState appState;
  final bool compact;

  const VoiceUpdatesPanel({
    super.key,
    required this.appState,
    this.compact = false,
  });

  @override
  State<VoiceUpdatesPanel> createState() => _VoiceUpdatesPanelState();
}

class _VoiceUpdatesPanelState extends State<VoiceUpdatesPanel> {
  VoicePackSyncSnapshot? _snapshot;
  bool _updating = false;
  double _progress = 0.0;
  String? _statusText;

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    _loadSnapshot();
  }

  Future<void> _loadSnapshot() async {
    try {
      final snap = await appState.communityCatalog.getVoicePackSyncSnapshot(
        appState.activeLanguageId,
      );
      if (mounted) setState(() => _snapshot = snap);
    } catch (_) {}
  }

  Future<void> _runUpdate() async {
    appState.hapticLight();
    setState(() {
      _updating = true;
      _progress = 0.08;
      _statusText = 'Checking community voice catalog...';
    });
    final res = await appState.communityCatalog.updateVoicesNow(
      languageIds: [
        appState.activeLanguageId,
        ...appState.enrolledLanguages.keys,
      ],
      onProgress: (p, msg) {
        if (mounted) {
          setState(() {
            _progress = p;
            _statusText = msg;
          });
        }
      },
    );
    await _loadSnapshot();
    if (!mounted) return;
    setState(() {
      _updating = false;
      _progress = 1.0;
      _statusText = res.message;
    });
  }

  String _formatTimestamp(DateTime? utc) {
    if (utc == null) return 'Never checked';
    final local = utc.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    final installed = snap?.installedClipsCount ?? 0;
    final available = snap?.availableOnGitHubCount ?? 0;

    return Card(
      key: const ValueKey('voice_packs_updates_panel'),
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.graphic_eq_rounded,
                  color: AppColors.prayerTeal,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Voice Packs & Updates',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '$installed / $available clips',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Active language: ${appState.activeCourse.name} • Last checked: ${_formatTimestamp(snap?.lastCheckedAtUtc)}',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontSize: 12),
            ),
            if (!widget.compact) ...[
              const SizedBox(height: 6),
              SwitchListTile(
                key: const ValueKey('auto_check_voices_daily_switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Auto-check for new voices daily',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                subtitle: const Text(
                  'Lightweight 24h ETag check; zero downloads when OFF.',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: appState.autoCheckVoicesDaily,
                onChanged: (v) async {
                  await appState.setAutoCheckVoicesDaily(v);
                  await _loadSnapshot();
                },
              ),
            ],
            if (_updating) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: _progress.clamp(0.0, 1.0),
                minHeight: 7,
                borderRadius: BorderRadius.circular(6),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('check_and_update_voices_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.prayerTeal,
                ),
                onPressed: _updating ? null : _runUpdate,
                icon: _updating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(
                  _updating ? 'Syncing Voices...' : 'Check & Update Voices',
                ),
              ),
            ),
            if (_statusText != null) ...[
              const SizedBox(height: 8),
              Text(
                _statusText!,
                key: const ValueKey('voice_panel_status_text'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.prayerTeal,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
