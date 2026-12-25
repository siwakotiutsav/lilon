/// Lightweight built-in UI localization for LILON.
/// Ships with full English ('en') and Nepali ('ne') built-in resources, plus
/// extensible core labels for Spanish ('es'), Hindi ('hi'), and Mandarin ('zh').
class LilonStrings {
  final String code;

  const LilonStrings(this.code);

  static const Map<String, Map<String, String>> _tables = {
    'en': {
      'app_name': 'LILON',
      'app_full_name': 'Learn Indigenous Languages of Nepal',
      'tagline': 'Speak Your Roots.',
      'tab_learn': 'Learn',
      'tab_practice': 'Practice',
      'tab_sounds': 'Sounds',
      'tab_vocab': 'Vocab',
      'tab_profile': 'Profile',
      'onboarding_q1': 'What language do you understand?',
      'onboarding_q1_sub':
          'Choose the language used for menus, instructions, and grammar notes.',
      'onboarding_q2': 'What language would you like to learn?',
      'onboarding_q2_sub':
          'Explore Nepal\'s indigenous and regional languages alongside Spanish. Only verified packs open lessons.',
      'continue_btn': 'CONTINUE',
      'start_learning': 'START LEARNING',
      'avail_available': 'Available',
      'avail_beginner': 'Beginner course available',
      'avail_dev': 'In development',
      'avail_community': 'Community contributions needed',
      'languages_and_packs': 'LANGUAGES & PACKS',
      'ai_tutor_title': 'LILON Language Tutor',
      'ai_tutor_sub':
          'Ask about verified vocabulary, grammar rules, or cultural notes',
      'about_lilon': 'ABOUT LILON',
    },
    'ne': {
      'app_name': 'LILON',
      'app_full_name': 'नेपालका आदिवासी तथा स्थानीय भाषा सिकाइ',
      'tagline': 'आफ्नो जरा बोल्नुहोस्।',
      'tab_learn': 'सिक्नुहोस्',
      'tab_practice': 'अभ्यास',
      'tab_sounds': 'उच्चारण',
      'tab_vocab': 'शब्दकोश',
      'tab_profile': 'प्रोफाइल',
      'onboarding_q1': 'तपाईं कुन भाषा बुझ्नुहुन्छ?',
      'onboarding_q1_sub':
          'मेनु, निर्देशन र व्याकरण व्याख्याका लागि भाषा छान्नुहोस्।',
      'onboarding_q2': 'तपाईं कुन भाषा सिक्न चाहनुहुन्छ?',
      'onboarding_q2_sub':
          'नेपालका आदिवासी तथा क्षेत्रीय भाषाहरू र स्पेनिस हेर्नुहोस्। प्रमाणित प्याक भएका भाषाका पाठहरू खुल्नेछन्।',
      'continue_btn': 'अगाडि बढ्नुहोस्',
      'start_learning': 'सिक्न सुरु गर्नुहोस्',
      'avail_available': 'उपलब्ध',
      'avail_beginner': 'सुरुवाती कोर्स उपलब्ध',
      'avail_dev': 'विकासक्रममा',
      'avail_community': 'समुदायको योगदान आवश्यक',
      'languages_and_packs': 'भाषा र प्याकहरू',
      'ai_tutor_title': 'LILON भाषा शिक्षक',
      'ai_tutor_sub': 'प्रमाणित शब्द, व्याकरण र सांस्कृतिक जानकारी सोध्नुहोस्',
      'about_lilon': 'LILON बारेमा',
    },
    'es': {
      'app_name': 'LILON',
      'app_full_name': 'Aprende Lenguas Indígenas de Nepal',
      'tagline': 'Habla tus raíces.',
      'tab_learn': 'Aprender',
      'tab_practice': 'Practicar',
      'tab_sounds': 'Sonidos',
      'tab_vocab': 'Vocab',
      'tab_profile': 'Perfil',
      'onboarding_q1': '¿Qué idioma entiendes?',
      'onboarding_q2': '¿Qué idioma te gustaría aprender?',
      'continue_btn': 'CONTINUAR',
      'start_learning': 'EMPEZAR A APRENDER',
      'avail_available': 'Disponible',
      'avail_beginner': 'Curso inicial disponible',
      'avail_dev': 'En desarrollo',
      'avail_community': 'Se necesitan aportes comunitarios',
      'languages_and_packs': 'IDIOMAS Y PAQUETES',
      'ai_tutor_title': 'Tutor de Idiomas LILON',
      'about_lilon': 'ACERCA DE LILON',
    },
    'hi': {
      'app_name': 'LILON',
      'app_full_name': 'नेपाल की स्वदेशी भाषाएँ सीखें',
      'tagline': 'अपनी जड़ों की भाषा बोलें।',
      'tab_learn': 'सीखें',
      'tab_practice': 'अभ्यास',
      'tab_sounds': 'ध्वनियाँ',
      'tab_vocab': 'शब्दकोश',
      'tab_profile': 'प्रोफ़ाइल',
      'onboarding_q1': 'आप कौन-सी भाषा समझते हैं?',
      'onboarding_q2': 'आप कौन-सी भाषा सीखना चाहते हैं?',
      'continue_btn': 'जारी रखें',
      'start_learning': 'सीखना शुरू करें',
      'avail_available': 'उपलब्ध',
      'avail_beginner': 'प्रारंभिक कोर्स उपलब्ध',
      'avail_dev': 'विकास में',
      'avail_community': 'सामुदायिक योगदान आवश्यक',
      'languages_and_packs': 'भाषाएँ और पैक',
      'ai_tutor_title': 'LILON भाषा शिक्षक',
      'about_lilon': 'LILON के बारे में',
    },
    'zh': {
      'app_name': 'LILON',
      'app_full_name': '学习尼泊尔原住民语言',
      'tagline': '说出你的根。',
      'tab_learn': '学习',
      'tab_practice': '练习',
      'tab_sounds': '发音',
      'tab_vocab': '词库',
      'tab_profile': '我的',
      'onboarding_q1': '您能理解哪种语言？',
      'onboarding_q2': '您想学习哪种语言？',
      'continue_btn': '继续',
      'start_learning': '开始学习',
      'avail_available': '可用',
      'avail_beginner': '初级课程可用',
      'avail_dev': '开发中',
      'avail_community': '需要社区贡献',
      'languages_and_packs': '语言与课程包',
      'ai_tutor_title': 'LILON 语言导师',
      'about_lilon': '关于 LILON',
    },
  };

  String t(String key) {
    final table = _tables[code] ?? _tables['en']!;
    return table[key] ?? _tables['en']![key] ?? key;
  }
}
