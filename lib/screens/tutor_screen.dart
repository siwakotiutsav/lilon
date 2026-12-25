import 'package:material_ui/material_ui.dart';

import '../models/curriculum_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_avatar.dart';

class _TutorMessage {
  final bool isUser;
  final String text;
  final bool grounded;
  final List<String> citations;

  const _TutorMessage({
    required this.isUser,
    required this.text,
    this.grounded = true,
    this.citations = const [],
  });
}

/// Offline retrieval-grounded LILON Language Tutor.
/// Uses ONLY verified linguistic resources from the active installed language
/// pack and explicitly acknowledges uncertainty instead of guessing.
class TutorScreen extends StatefulWidget {
  final AppState appState;
  final CurriculumUnit? currentUnit;

  const TutorScreen({
    super.key,
    required this.appState,
    this.currentUnit,
  });

  @override
  State<TutorScreen> createState() => _TutorScreenState();
}

class _TutorScreenState extends State<TutorScreen> {
  final TextEditingController _input = TextEditingController();
  final List<_TutorMessage> _messages = [];

  AppState get appState => widget.appState;

  @override
  void initState() {
    super.initState();
    final course = appState.activeCourse;
    final dialect = appState.activeDialect;
    _messages.add(
      _TutorMessage(
        isUser: false,
        text:
            'Namaste! I am your offline LILON Language Tutor for ${course.name} (${dialect.name}). '
            'I answer strictly from verified vocabulary, grammar rules, cultural notes, and speech capability records — I will never invent translations or unverified facts.',
        citations: ['Verified Pack v${appState.curriculum.packVersion}'],
      ),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _sendQuery(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return;
    _input.clear();
    appState.hapticLight();

    final reply = appState.tutor.answerQuestion(
      query: q,
      course: appState.activeCourse,
      dialect: appState.activeDialect,
      explanationLanguageCode: appState.profile.interfaceLanguage,
      verifiedVocab: appState.curriculum.allVocab,
      verifiedUnits: appState.curriculum.allUnits,
      currentUnit: widget.currentUnit ??
          (appState.curriculum.allUnits.isNotEmpty
              ? appState.curriculum.allUnits.first
              : null),
    );

    setState(() {
      _messages.add(_TutorMessage(isUser: true, text: q));
      _messages.add(
        _TutorMessage(
          isUser: false,
          text: reply.answer,
          grounded: reply.groundedInVerifiedResource,
          citations: reply.citations,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final sampleWord = appState.curriculum.allVocab.isNotEmpty
        ? appState.curriculum.allVocab.first.spanish
        : 'greetings';

    return Scaffold(
      appBar: AppBar(
        title: Text(appState.strings.t('ai_tutor_title')),
      ),
      body: Column(
        children: [
          // Active Language & Verification Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: AppColors.emerald.withValues(alpha: 0.10),
            child: Row(
              children: [
                MascotAvatar.fromId(
                  avatarId: appState.profile.avatarId,
                  clothingPack: appState.activeClothingPack,
                  mood: MascotMood.speaking,
                  size: 44,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${appState.activeCourse.name} • ${appState.activeDialect.name}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        'Retrieval-grounded • ${appState.curriculum.allVocab.length} verified words loaded',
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
          ),

          // Starter suggestion chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(
              children: [
                ActionChip(
                  label: Text('Explain "$sampleWord"'),
                  onPressed: () => _sendQuery(sampleWord),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text('Grammar tips'),
                  onPressed: () => _sendQuery('grammar'),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text('Speech capabilities'),
                  onPressed: () => _sendQuery('voice audio capabilities'),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: const Text('Dialect & clothing'),
                  onPressed: () => _sendQuery('dialect cultural clothing'),
                ),
              ],
            ),
          ),

          // Chat list
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: _messages.length,
              itemBuilder: (ctx, idx) {
                final m = _messages[idx];
                return Align(
                  alignment:
                      m.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(13),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(ctx).size.width * 0.84,
                    ),
                    decoration: BoxDecoration(
                      color: m.isUser
                          ? AppColors.sky
                          : (m.grounded
                              ? Theme.of(ctx).cardTheme.color
                              : AppColors.gold.withValues(alpha: 0.16)),
                      borderRadius: BorderRadius.circular(16),
                      border: m.isUser
                          ? null
                          : Border.all(
                              color: m.grounded
                                  ? Theme.of(ctx).colorScheme.outline
                                  : AppColors.goldDark.withValues(alpha: 0.45),
                            ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.text,
                          style: TextStyle(
                            color: m.isUser ? Colors.white : null,
                            fontWeight:
                                m.isUser ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                        if (!m.isUser && m.citations.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Source: ${m.citations.join(' • ')}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.emeraldDark,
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

          // Input Bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      onSubmitted: _sendQuery,
                      decoration: InputDecoration(
                        hintText:
                            'Ask about ${appState.activeCourse.name} words or grammar...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => _sendQuery(_input.text),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
