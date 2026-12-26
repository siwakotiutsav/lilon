import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

class DictionaryScreen extends StatefulWidget {
  final AppState appState;

  const DictionaryScreen({super.key, required this.appState});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCefr = 'All';
  bool _studiedOnly = false;

  static const _cefrLevels = ['All', 'A1', 'A2', 'B1', 'B2', 'C1'];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<VocabItem> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    return widget.appState.curriculum.allVocab.where((v) {
      if (_selectedCefr != 'All' && v.cefr != _selectedCefr) return false;
      if (_studiedOnly && widget.appState.masteryLevelFor(v.id) == 0) {
        return false;
      }
      if (query.isEmpty) return true;
      return v.spanish.toLowerCase().contains(query) ||
          v.english.toLowerCase().contains(query) ||
          v.exampleEs.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText:
                  'Search ${widget.appState.curriculum.allVocab.length} ${widget.appState.activeCourse.name} & English words...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
          ),
        ),
        // Filter Chips
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              ..._cefrLevels.map((lvl) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(lvl),
                    selected: _selectedCefr == lvl,
                    onSelected: (_) => setState(() => _selectedCefr = lvl),
                  ),
                );
              }),
              FilterChip(
                label: const Text('Studied'),
                selected: _studiedOnly,
                onSelected: (v) => setState(() => _studiedOnly = v),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
          child: Row(
            children: [
              Text(
                '${items.length} entries offline',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const Spacer(),
              Text(
                'Tap 🔊 normal • 🐢 slow',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    _studiedOnly
                        ? 'Complete lessons or flashcards to populate Studied words!'
                        : 'No matching words found.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: items.length,
                  itemBuilder: (context, idx) {
                    final v = items[idx];
                    final mastery = widget.appState.masteryLevelFor(v.id);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.sky.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    v.cefr,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.skyDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  v.partOfSpeech,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontSize: 12),
                                ),
                                const Spacer(),
                                // 5-dot mastery indicator
                                Row(
                                  children: List.generate(5, (i) {
                                    return Container(
                                      width: 8,
                                      height: 8,
                                      margin: const EdgeInsets.only(left: 3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: i < mastery
                                            ? AppColors.emerald
                                            : Theme.of(context)
                                                .colorScheme
                                                .outline
                                                .withValues(alpha: 0.45),
                                      ),
                                    );
                                  }),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        v.spanish,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 18,
                                        ),
                                      ),
                                      Text(
                                        v.english,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      if (v.pronunciation.isNotEmpty)
                                        Text(
                                          '/${v.pronunciation}/',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(fontSize: 12),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () async {
                                    widget.appState.hapticLight();
                                    final res =
                                        await widget.appState.speakTargetText(
                                      v.spanish,
                                      audioClip: v.audio,
                                    );
                                    if (!res.played && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(
                                          SnackBar(content: Text(res.message)),
                                        );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    color: AppColors.sky,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () async {
                                    widget.appState.hapticLight();
                                    final res =
                                        await widget.appState.speakTargetText(
                                      v.spanish,
                                      slow: true,
                                      audioClip: v.audio,
                                    );
                                    if (!res.played && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                        ..hideCurrentSnackBar()
                                        ..showSnackBar(
                                          SnackBar(content: Text(res.message)),
                                        );
                                    }
                                  },
                                  icon: const Text(
                                    '🐢',
                                    style: TextStyle(fontSize: 18),
                                  ),
                                ),
                              ],
                            ),
                            if (v.exampleEs.isNotEmpty) ...[
                              const Divider(height: 16),
                              InkWell(
                                onTap: () async {
                                  final res =
                                      await widget.appState.speakTargetText(
                                    v.exampleEs,
                                    audioClip: v.sentenceAudio,
                                  );
                                  if (!res.played && context.mounted) {
                                    ScaffoldMessenger.of(context)
                                      ..hideCurrentSnackBar()
                                      ..showSnackBar(
                                        SnackBar(content: Text(res.message)),
                                      );
                                  }
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      v.exampleEs,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      v.exampleEn,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
