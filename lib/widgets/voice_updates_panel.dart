import 'package:material_ui/material_ui.dart';

import '../services/community_catalog_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Dedicated "Voice Packs & Updates" panel with strictly active-language sync
/// counts AND an inline "Browse / Test Downloaded Voices" cache auditioner.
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
  List<CachedVoiceAuditionItem> _cachedVoices = const [];
  bool _showCacheBrowser = false;
  String? _playingRecId;
  String? _auditionStatus;
  bool _updating = false;
  double _progress = 0.0;
  String? _statusText;

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    _loadSnapshot();
  }

  @override
  void didUpdateWidget(covariant VoiceUpdatesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appState.activeLanguageId != appState.activeLanguageId) {
      _loadSnapshot();
    }
  }

  Future<void> _loadSnapshot() async {
    try {
      final langId = appState.activeLanguageId;
      final snap = await appState.communityCatalog.getVoicePackSyncSnapshot(
        langId,
      );
      final cached = await appState.communityCatalog
          .listAuditionableCachedVoices(langId);
      if (mounted) {
        setState(() {
          _snapshot = snap;
          _cachedVoices = cached;
        });
      }
    } catch (_) {}
  }

  Future<void> _runUpdate() async {
    appState.hapticLight();
    final langId = appState.activeLanguageId;
    final langName = appState.activeCourse.name;
    setState(() {
      _updating = true;
      _progress = 0.08;
      _statusText = 'Checking $langName community voices...';
    });
    // Strictly isolate download to the active learning language ONLY!
    final res = await appState.communityCatalog.updateVoicesNow(
      languageIds: [langId],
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

  Future<void> _auditionClip(CachedVoiceAuditionItem item) async {
    appState.hapticLight();
    setState(() {
      _playingRecId = item.recording.recordingId;
      _auditionStatus =
          'Playing ${item.recording.wordId} (${item.durationSeconds.toStringAsFixed(2)}s, ${item.sampleRate}Hz)...';
    });
    try {
      await appState.audio.stopTtsOnly();
      // Uses the EXACT same unified playback helper as Lessons & Flashcards!
      final info = await appState.audio.playbackEngine.playVerifiedLocalWav(
        localPath: item.localPath,
        source: 'preview',
        vocabId: item.recording.wordId,
        speed: 1.0,
      );
      if (!mounted) return;
      setState(() {
        _auditionStatus =
            'Played ${item.recording.wordId} ("${item.recording.text}") • '
            '${(info.fileSizeBytes / 1024).toStringAsFixed(1)} KB, '
            '${info.sampleRate}Hz, ${info.durationSeconds.toStringAsFixed(2)}s';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _auditionStatus =
            'Playback failed for ${item.recording.wordId}: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _playingRecId = null);
      }
    }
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
    final totalVocab = snap?.totalLanguageVocabCount ?? 0;
    final langName = appState.activeCourse.name;
    final denom = totalVocab > 0 ? totalVocab : available;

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
                  key: const ValueKey('voice_panel_active_lang_count_chip'),
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '$installed / $denom $langName',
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
              'Active language: $langName ($installed voices installed • $available published) • Last checked: ${_formatTimestamp(snap?.lastCheckedAtUtc)}',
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
                subtitle: Text(
                  'Lightweight 24h ETag check for $langName only; zero downloads when OFF.',
                  style: const TextStyle(fontSize: 11.5),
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
            Row(
              children: [
                Expanded(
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
                      _updating
                          ? 'Syncing $langName...'
                          : 'Check & Update $langName Voices',
                    ),
                  ),
                ),
              ],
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
            const SizedBox(height: 8),
            // Browse / Test Downloaded Voices (strictly active language)
            OutlinedButton.icon(
              key: const ValueKey('voice_cache_audition_toggle_btn'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () async {
                if (!_showCacheBrowser) {
                  await _loadSnapshot();
                }
                if (mounted) {
                  setState(() => _showCacheBrowser = !_showCacheBrowser);
                }
              },
              icon: Icon(
                _showCacheBrowser
                    ? Icons.expand_less_rounded
                    : Icons.playlist_play_rounded,
                size: 18,
              ),
              label: Text(
                'Browse / Test Downloaded $langName Voices (${_cachedVoices.length})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (_showCacheBrowser) ...[
              const SizedBox(height: 8),
              if (_auditionStatus != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    _auditionStatus!,
                    key: const ValueKey('voice_audition_status_text'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.himalayanBlue,
                    ),
                  ),
                ),
              if (_cachedVoices.isEmpty)
                Text(
                  'No offline $langName community voice clips cached yet. Tap "Check & Update $langName Voices" above to download.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontSize: 12),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.separated(
                    key: const ValueKey('voice_cache_audition_list'),
                    shrinkWrap: true,
                    itemCount: _cachedVoices.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (ctx, idx) {
                      final item = _cachedVoices[idx];
                      final rec = item.recording;
                      final isPlaying = _playingRecId == rec.recordingId;
                      final kb = (item.fileSizeBytes / 1024).toStringAsFixed(1);
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${rec.text.isNotEmpty ? rec.text : rec.wordId}  (${rec.wordId})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        subtitle: Text(
                          item.validationError != null
                              ? 'Corrupt WAV: ${item.validationError}'
                              : '${rec.displayAttributionName} • $kb KB • ${item.sampleRate}Hz • ${item.durationSeconds.toStringAsFixed(2)}s',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: item.validationError != null
                                ? AppColors.coral
                                : null,
                          ),
                        ),
                        trailing: IconButton(
                          key: ValueKey('audition_play_${rec.recordingId}'),
                          tooltip: 'Play cached WAV directly from disk',
                          icon: Icon(
                            isPlaying
                                ? Icons.graphic_eq_rounded
                                : Icons.play_circle_fill_rounded,
                            color: item.isPlayable
                                ? AppColors.prayerTeal
                                : AppColors.coral,
                          ),
                          onPressed: item.isPlayable
                              ? () => _auditionClip(item)
                              : null,
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
