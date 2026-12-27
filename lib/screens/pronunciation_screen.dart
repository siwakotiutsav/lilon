import 'package:material_ui/material_ui.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_button.dart';

class _SoundItem {
  final String symbol;
  final String name;
  final String guide;
  final List<String> examples;

  const _SoundItem({
    required this.symbol,
    required this.name,
    required this.guide,
    required this.examples,
  });
}

class PronunciationScreen extends StatelessWidget {
  final AppState appState;

  const PronunciationScreen({super.key, required this.appState});

  static const List<_SoundItem> _vowels = [
    _SoundItem(
      symbol: 'A',
      name: 'a — "ah" (father)',
      guide: 'Always a crisp, open "ah". Never changes like English "cat" vs "cake".',
      examples: ['casa', 'agua', 'mañana'],
    ),
    _SoundItem(
      symbol: 'E',
      name: 'e — "eh" (met)',
      guide: 'Short, clean "eh" without gliding into "ay".',
      examples: ['leche', 'verde', 'café'],
    ),
    _SoundItem(
      symbol: 'I',
      name: 'i — "ee" (machine)',
      guide: 'Always pure "ee", crisp and short.',
      examples: ['sí', 'libro', 'amigo'],
    ),
    _SoundItem(
      symbol: 'O',
      name: 'o — "oh" (more)',
      guide: 'Round, pure "oh" without trailing "w" sound.',
      examples: ['hola', 'todo', 'ojo'],
    ),
    _SoundItem(
      symbol: 'U',
      name: 'u — "oo" (rule)',
      guide: 'Pure "oo". Silent in "gue/gui/que/qui" unless marked with ü (pingüino).',
      examples: ['luna', 'uno', 'pingüino'],
    ),
  ];

  static const List<_SoundItem> _trickyConsonants = [
    _SoundItem(
      symbol: 'Ñ',
      name: 'eñe — "ny" (canyon)',
      guide: 'A completely separate letter in the Spanish alphabet! Never drop the tilde: "año" (year) vs "ano".',
      examples: ['español', 'niño', 'mañana'],
    ),
    _SoundItem(
      symbol: 'RR',
      name: 'doble erre — trilled R',
      guide: 'Strong rolled tongue-tip trill. Also rolled when a single R starts a word (rojo) or follows l, n, s.',
      examples: ['perro', 'carro', 'rojo'],
    ),
    _SoundItem(
      symbol: 'R',
      name: 'ere — single tap R',
      guide: 'Quick single tap of the tongue against the ridge behind your upper teeth (like the "tt" in American "butter").',
      examples: ['pero', 'caro', 'hora'],
    ),
    _SoundItem(
      symbol: 'LL / Y',
      name: 'elle / ye — "y" or "zh/sh"',
      guide: 'Pronounced like English "y" in most of Latin America & Spain ("yo", "calle"), and "sh/zh" in Argentina & Uruguay.',
      examples: ['llave', 'pollo', 'playa'],
    ),
    _SoundItem(
      symbol: 'J',
      name: 'jota — strong "h"',
      guide: 'Raspy, breathy "h" from the back of the throat (stronger in Spain, softer in Mexico/Caribbean).',
      examples: ['jugo', 'reloj', 'trabajo'],
    ),
    _SoundItem(
      symbol: 'G',
      name: 'ge — soft "h" vs hard "g"',
      guide: 'Before E or I, sounds like Spanish J (gente, gigante). Before A, O, U, sounds like hard "g" (gato, gusto).',
      examples: ['gente', 'gato', 'guitarra'],
    ),
    _SoundItem(
      symbol: 'C / Z',
      name: 'ce / zeta — "s" (LatAm) or "th" (Spain)',
      guide: 'Before E/I, C and Z sound like "s" in Latin America (seseo), or soft "th" in central/northern Spain (distinción). Before A/O/U, C is hard "k".',
      examples: ['ciudad', 'zapato', 'gracias'],
    ),
    _SoundItem(
      symbol: 'H',
      name: 'hache — always silent!',
      guide: 'Completely silent in Spanish (unless paired with C as CH, like "chico").',
      examples: ['hola', 'hora', 'hermano'],
    ),
  ];

  static const List<Map<String, String>> _accentRules = [
    {
      'title': 'Rule 1: Ends in Vowel, N, or S → Second-to-last syllable',
      'desc': 'If a word ends in a, e, i, o, u, n, or s, naturally stress the penultimate (llana) syllable: CA-sa, a-MI-gos, HA-blan.',
      'example': 'casa, estudiante, hablan',
    },
    {
      'title': 'Rule 2: Ends in Other Consonant → Last syllable',
      'desc': 'Words ending in r, l, d, z, etc. naturally stress the final (aguda) syllable: ha-BLAR, ciu-DAD, fe-LIZ.',
      'example': 'hablar, ciudad, feliz',
    },
    {
      'title': 'Rule 3: Written Accent Mark (Tilde) Overrides!',
      'desc': 'Whenever a word breaks Rule 1 or 2—or stresses the third-to-last syllable (esdrújula)—it ALWAYS carries an accent mark: ca-FÉ, mú-si-ca, te-LÉ-fo-no.',
      'example': 'café, música, teléfono',
    },
    {
      'title': 'Rule 4: Tilde Diacrítica (Meaning Changers)',
      'desc': 'Accents also distinguish identical one-syllable pairs: tú (you) vs tu (your); sí (yes) vs si (if); él (he) vs el (the); té (tea) vs te (you).',
      'example': 'Sí, él quiere té.',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        // Intro Header
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.teal,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.record_voice_over_rounded,
                color: Colors.white,
                size: 42,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Spanish Sounds & Accents',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Spanish is remarkably phonetic! Tap any example pill to hear it in ${appState.profile.ttsLocale} (normal or 🐢 slow).',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Vowels Grid
        const _SectionLabel(title: 'THE 5 PURE VOWELS', color: AppColors.emerald),
        const SizedBox(height: 8),
        ..._vowels.map((v) => _SoundCard(item: v, color: AppColors.emerald, appState: appState)),

        const SizedBox(height: 18),
        const _SectionLabel(title: 'TRICKY CONSONANTS', color: AppColors.sky),
        const SizedBox(height: 8),
        ..._trickyConsonants
            .map((c) => _SoundCard(item: c, color: AppColors.sky, appState: appState)),

        const SizedBox(height: 18),
        const _SectionLabel(title: 'ACCENT & STRESS RULES', color: AppColors.streakOrange),
        const SizedBox(height: 8),
        ..._accentRules.map((r) {
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r['title']!,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    r['desc']!,
                    style: const TextStyle(fontSize: 13.5, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => appState.speakTargetText(
                      r['example']!,
                      source: 'pronunciation',
                    ),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.streakOrange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.volume_up_rounded,
                            color: AppColors.streakOrange,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            r['example']!,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.streakOrangeDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  final Color color;

  const _SectionLabel({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: 12,
        letterSpacing: 0.9,
        color: color,
      ),
    );
  }
}

class _SoundCard extends StatelessWidget {
  final _SoundItem item;
  final Color color;
  final AppState appState;

  const _SoundCard({
    required this.item,
    required this.color,
    required this.appState,
  });

  @override
  Widget build(BuildContext context) {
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
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    item.symbol,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.guide,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontSize: 12.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: item.examples.map((word) {
                return TactileTile(
                  onTap: () {
                    appState.hapticLight();
                    appState.speakTargetText(word, source: 'pronunciation');
                  },
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.volume_up_rounded, size: 16, color: color),
                      const SizedBox(width: 5),
                      Text(
                        word,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () {
                          appState.hapticLight();
                          appState.speakTargetText(
                            word,
                            slow: true,
                            source: 'pronunciation',
                          );
                        },
                        child: const Text('🐢', style: TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
