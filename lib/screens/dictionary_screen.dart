import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../models/language_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/community_attribution_bar.dart';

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
  String? _selectedVocabId;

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

  Future<void> _speak(
    BuildContext context,
    String text, {
    bool slow = false,
    String? wordId,
    AudioClipMetadata? audioClip,
  }) async {
    widget.appState.hapticLight();
    final res = await widget.appState.speakTargetText(
      text,
      slow: slow,
      wordId: wordId,
      audioClip: audioClip,
      source: 'dictionary',
    );
    if (mounted) setState(() {});
    if (!res.played && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(res.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMasterDetail = constraints.maxWidth >= 880;
        final isTwoCol = !isMasterDetail && constraints.maxWidth >= 640;

        VocabItem? selectedItem;
        if (items.isNotEmpty) {
          selectedItem = items.firstWhere(
            (v) => v.id == _selectedVocabId,
            orElse: () => items.first,
          );
        }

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
                  : isMasterDetail
                      ? _buildMasterDetail(context, items, selectedItem!)
                      : isTwoCol
                          ? _buildTwoColumnGrid(context, items)
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: items.length,
                              itemBuilder: (context, idx) =>
                                  _buildVocabCard(context, items[idx]),
                            ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMasterDetail(
    BuildContext context,
    List<VocabItem> items,
    VocabItem selected,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Master List
          SizedBox(
            width: 360,
            child: ListView.builder(
              padding: const EdgeInsets.only(right: 12, bottom: 20),
              itemCount: items.length,
              itemBuilder: (context, idx) {
                final v = items[idx];
                final isSelected = v.id == selected.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: isSelected
                        ? AppColors.himalayanBlue.withValues(alpha: 0.12)
                        : (isDark ? AppColors.darkSurface : Colors.white),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _selectedVocabId = v.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.himalayanBlue
                                : (isDark
                                    ? AppColors.darkBorder
                                    : AppColors.lightBorder),
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.spanish,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                  Text(
                                    v.english,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Play sound',
                              onPressed: () => _speak(
                                context,
                                v.spanish,
                                wordId: v.id,
                                audioClip: v.audio,
                              ),
                              icon: const Icon(
                                Icons.volume_up_rounded,
                                color: AppColors.sky,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          // Detail Card
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: _buildVocabCard(context, selected, expandedDetail: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTwoColumnGrid(BuildContext context, List<VocabItem> items) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: (items.length / 2).ceil(),
      itemBuilder: (context, rowIdx) {
        final left = items[rowIdx * 2];
        final rightIdx = rowIdx * 2 + 1;
        final right = rightIdx < items.length ? items[rightIdx] : null;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildVocabCard(context, left)),
            const SizedBox(width: 12),
            Expanded(
              child: right != null
                  ? _buildVocabCard(context, right)
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }

  Widget _buildVocabCard(
    BuildContext context,
    VocabItem v, {
    bool expandedDetail = false,
  }) {
    final mastery = widget.appState.masteryLevelFor(v.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: EdgeInsets.all(expandedDetail ? 20 : 14),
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
                    color: AppColors.sky.withValues(alpha: 0.15),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v.spanish,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: expandedDetail ? 26 : 18,
                        ),
                      ),
                      Text(
                        v.english,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: expandedDetail ? 18 : 15,
                        ),
                      ),
                      if (v.pronunciation.isNotEmpty)
                        Text(
                          '/${v.pronunciation}/',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontSize: expandedDetail ? 14 : 12,
                              ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Play normal speed',
                  onPressed: () => _speak(
                    context,
                    v.spanish,
                    wordId: v.id,
                    audioClip: v.audio,
                  ),
                  icon: const Icon(
                    Icons.volume_up_rounded,
                    color: AppColors.sky,
                  ),
                ),
                IconButton(
                  tooltip: 'Play slow speed',
                  onPressed: () => _speak(
                    context,
                    v.spanish,
                    slow: true,
                    wordId: v.id,
                    audioClip: v.audio,
                  ),
                  icon: const Text(
                    '🐢',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            InlineVoiceRatingStrip(
              appState: widget.appState,
              vocabId: v.id,
              wordText: v.spanish,
              translationText: v.english,
            ),
            if (v.exampleEs.isNotEmpty) ...[
              const Divider(height: 16),
              InkWell(
                onTap: () => _speak(
                  context,
                  v.exampleEs,
                  audioClip: v.sentenceAudio,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.exampleEs,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: expandedDetail ? 15 : 13.5,
                      ),
                    ),
                    Text(
                      v.exampleEn,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontSize: expandedDetail ? 13.5 : 12.5,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
