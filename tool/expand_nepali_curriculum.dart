import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Expands LILON's Nepali (`ne-NP`) curriculum to cover the FULL A1–C1 canonical
/// skeleton matching English/Spanish (5 CEFR sections, 27 canonical units,
/// 116 canonical lessons, 270 canonical vocab_ids) while keeping ALL 16
/// existing verified Nepali Foundations entries (`ne_v1`..`ne_v16`), 2 verified
/// units (`ne_u1`, `ne_u2`), 4 verified lessons, 21 verified exercises, and 32
/// bundled offline WAV audio clips 100% UNTOUCHED.
///
/// Every newly added entry is honestly tagged:
///   - `status: "DRAFT_NEEDS_REVIEW"`
///   - `origin: "community_draft"`
///   - `verification_status: "DRAFT_NEEDS_REVIEW"`
/// so native speakers can confirm, refine honorifics (तँ / तिमी / तपाईं), or
/// voice words via Train Voice & 👍/👎 feedback.

class _NeEntry {
  final String ne;
  final String roman;
  final String exNe;
  final String exEn;
  final String? note;

  const _NeEntry(this.ne, this.roman, this.exNe, this.exEn, [this.note]);
}

/// Complete, natural Nepali (Devanagari) + Romanized pronunciation mappings for
/// all 270 canonical A1–C1 vocabulary IDs.
const Map<String, _NeEntry> _canonicalNepaliMap = {
  // === A1 UNIT 1: Greetings & Essentials ===
  'a1_u1_v1': _NeEntry('नमस्कार', 'Namaskar', 'नमस्कार, स्वागत छ।', 'Hello, welcome.', 'Formal respectful greeting alongside नमस्ते.'),
  'a1_u1_v2': _NeEntry('शुभ प्रभात', 'Shubha prabhat', 'शुभ प्रभात, कस्तो छ?', 'Good morning, how are you?'),
  'a1_u1_v3': _NeEntry('शुभ रात्रि', 'Shubha ratri', 'शुभ रात्रि, राम्रो निद्रा परोस्।', 'Good night, sleep well.'),
  'a1_u1_v4': _NeEntry('कृपया', 'Kripaya', 'कृपया यहाँ बस्नुहोस्।', 'Please sit here.', 'Use -नुहोस् with तपाईं for polite requests.'),
  'a1_u1_v5': _NeEntry('हार्दिक धन्यवाद', 'Hardik dhanyabad', 'तपाईंको सहयोगको लागि हार्दिक धन्यवाद।', 'Heartfelt thank you for your help.'),
  'a1_u1_v6': _NeEntry('स्वागत छ', 'Swagat cha', 'तपाईंलाई सधैं स्वागत छ।', 'You are always welcome.'),
  'a1_u1_v7': _NeEntry('मलाई माफ गर्नुहोला', 'Malai maaf garnuhola', 'ढिलो भएकोमा मलाई माफ गर्नुहोला।', 'I am sorry for being late.', 'Polite honorific तपाईं form; informal तिमी uses गर।'),
  'a1_u1_v8': _NeEntry('बिदा पाऊँ', 'Bida paaun', 'ल अब बिदा पाऊँ।', 'Well, goodbye now.'),
  'a1_u1_v9': _NeEntry('फेरि भेटौंला', 'Pheri bhetaunla', 'भोलि फेरि भेटौंला।', 'See you again tomorrow.'),
  'a1_u1_v10': _NeEntry('भेटेर खुसी लाग्यो', 'Bheter khusi lagyo', 'तपाईंलाई भेटेर खुसी लाग्यो।', 'Nice to meet you.'),

  // === A1 UNIT 2: Introductions & Being ===
  'a1_u2_v1': _NeEntry('मेरो नाम ... हो', 'Mero naam ... ho', 'मेरो नाम सिता हो।', 'My name is Sita.'),
  'a1_u2_v2': _NeEntry('म ... बाट हुँ', 'Ma ... bata hun', 'म नेपालबाट हुँ।', 'I am from Nepal.'),
  'a1_u2_v3': _NeEntry('विद्यार्थी', 'Vidyarthi', 'उनी असल विद्यार्थी हुन्।', 'They are a good student.'),
  'a1_u2_v4': _NeEntry('शिक्षक', 'Shikshak', 'मेरो शिक्षक धेरै दयालु हुनुहुन्छ।', 'My teacher is very kind.', 'Respectful verb हुनुहुन्छ used for teachers/elders.'),
  'a1_u2_v5': _NeEntry('डाक्टर', 'Daktar', 'मेरो दिदी डाक्टर हुनुहुन्छ।', 'My older sister is a doctor.'),
  'a1_u2_v6': _NeEntry('खुसी', 'Khusi', 'आज म धेरै खुसी छु।', 'Today I am very happy.'),
  'a1_u2_v7': _NeEntry('थाकेको', 'Thakeko', 'लामो यात्रापछि म थाकेको छु।', 'I am tired after the long trip.'),
  'a1_u2_v8': _NeEntry('देश', 'Desh', 'नेपाल सुन्दर देश हो।', 'Nepal is a beautiful country.'),
  'a1_u2_v9': _NeEntry('भाषा', 'Bhasha', 'नेपाली मेरो मातृभाषा हो।', 'Nepali is my mother tongue.'),
  'a1_u2_v10': _NeEntry('यहाँ', 'Yahaan', 'कृपया यहाँ आउनुहोस्।', 'Please come here.'),

  // === A1 UNIT 3: Numbers, Time & Dates ===
  'a1_u3_v1': _NeEntry('समय', 'Samaya', 'अहिले कति समय भयो?', 'What time is it now?'),
  'a1_u3_v2': _NeEntry('आज', 'Aaja', 'आज मौसम राम्रो छ।', 'Today the weather is nice.'),
  'a1_u3_v3': _NeEntry('भोलि', 'Bholi', 'भोलि बिहान भेटौं।', 'Let us meet tomorrow morning.'),
  'a1_u3_v4': _NeEntry('हप्ता', 'Hapta', 'एक हप्तामा सात दिन हुन्छन्।', 'There are seven days in a week.'),
  'a1_u3_v5': _NeEntry('वर्ष', 'Barsha', 'नयाँ वर्षको शुभकामना।', 'Happy New Year.'),
  'a1_u3_v6': _NeEntry('सोमबार', 'Sombar', 'सोमबार कार्यालय खुल्छ।', 'The office opens on Monday.'),
  'a1_u3_v7': _NeEntry('जन्मदिन', 'Janmadin', 'जन्मदिनको धेरै शुभकामना।', 'Happy birthday.'),
  'a1_u3_v8': _NeEntry('साढे', 'Sadhe', 'अहिले साढे तीन बज्यो।', 'It is half past three now.'),
  'a1_u3_v9': _NeEntry('मिति', 'Miti', 'आजको मिति कति हो?', 'What is today\'s date?'),
  'a1_u3_v10': _NeEntry('महिना', 'Mahina', 'यो महिना धेरै रमाइलो छ।', 'This month is very fun.'),

  // === A1 UNIT 4: Food & Ordering ===
  'a1_u4_v1': _NeEntry('पिउने पानी', 'Piune pani', 'एक गिलास पिउने पानी दिनुहोस्।', 'Please give me a glass of drinking water.'),
  'a1_u4_v2': _NeEntry('कफी', 'Kafi', 'म बिहान तातो कफी पिउँछु।', 'I drink hot coffee in the morning.'),
  'a1_u4_v3': _NeEntry('रोटी', 'Roti', 'तातो रोटी र तरकारी मिठो छ।', 'Warm flatbread and curry are delicious.'),
  'a1_u4_v4': _NeEntry('स्याउ', 'Syau', 'मुस्ताङको स्याउ धेरै मिठो हुन्छ।', 'Apples from Mustang are very sweet.'),
  'a1_u4_v5': _NeEntry('कुखुराको मासु', 'Kukhurako masu', 'हामीले कुखुराको मासु पकायौं।', 'We cooked chicken.'),
  'a1_u4_v6': _NeEntry('बिल', 'Bil', 'कृपया बिल ल्याइदिनुहोस्।', 'Please bring the bill.'),
  'a1_u4_v7': _NeEntry('बिहानको खाजा', 'Bihanako khaja', 'बिहानको खाजा तयार छ।', 'Breakfast is ready.'),
  'a1_u4_v8': _NeEntry('बेलुकाको खाना', 'Belukako khana', 'बेलुकाको खाना दाल भात हो।', 'Dinner is dal bhat.'),
  'a1_u4_v9': _NeEntry('मेनु', 'Menu', 'के म मेनु हेर्न सक्छु?', 'May I see the menu?'),
  'a1_u4_v10': _NeEntry('पिरो', 'Piro', 'यो अचार धेरै पिरो छ।', 'This pickle is very spicy.'),

  // === A1 UNIT 5: Family & Descriptions ===
  'a1_u5_v1': _NeEntry('आमा', 'Aama', 'मेरी आमा घरमा हुनुहुन्छ।', 'My mother is at home.', 'Use respectful हुनुहुन्छ for parents.'),
  'a1_u5_v2': _NeEntry('बुबा', 'Buba', 'मेरा बुबा किसान हुनुहुन्छ।', 'My father is a farmer.'),
  'a1_u5_v3': _NeEntry('दाजुभाइ', 'Dajubhai', 'मेरो भाइ विद्यालय जान्छ।', 'My brother goes to school.', 'Nepali distinguishes दाइ (older) and भाइ (younger).'),
  'a1_u5_v4': _NeEntry('दिदीबहिनी', 'Didibahini', 'मेरी दिदी पोखरामा बस्नुहुन्छ।', 'My older sister lives in Pokhara.', 'Nepali distinguishes दिदी (older) and बहिनी (younger).'),
  'a1_u5_v5': _NeEntry('हजुरबुबा र हजुरआमा', 'Hajurbuba ra hajuraama', 'हजुरबुबा र हजुरआमा गाउँमा बस्नुहुन्छ।', 'Grandparents live in the village.'),
  'a1_u5_v6': _NeEntry('अग्लो', 'Aglo', 'सगरमाथा सबैभन्दा अग्लो हिमाल हो।', 'Everest is the tallest mountain.'),
  'a1_u5_v7': _NeEntry('मिलनसार', 'Milansaar', 'यहाँका मानिसहरू धेरै मिलनसार छन्।', 'People here are very friendly.'),
  'a1_u5_v8': _NeEntry('जवान', 'Jawan', 'उनी अझै जवान छन्।', 'They are still young.'),
  'a1_u5_v9': _NeEntry('कुकुर', 'Kukur', 'काले हाम्रो बफादार कुकुर हो।', 'Kale is our loyal dog.'),
  'a1_u5_v10': _NeEntry('बस्ने घर', 'Basne ghar', 'हाम्रो बस्ने घर पहाडमा छ।', 'Our house is in the hills.'),

  // === A1 UNIT 6: Daily Routines & Present Tense ===
  'a1_u6_v1': _NeEntry('उठ्नु', 'Uthnu', 'म बिहान छ बजे उठ्छु।', 'I get up at six in the morning.'),
  'a1_u6_v2': _NeEntry('नुहाउनु', 'Nuhaunu', 'म हरेक दिन नुहाउँछु।', 'I take a shower every day.'),
  'a1_u6_v3': _NeEntry('काम गर्नु', 'Kaam garnu', 'उनी कार्यालयमा काम गर्छन्।', 'They work at the office.'),
  'a1_u6_v4': _NeEntry('पढ्नु', 'Padhnu', 'म हरेक साँझ नेपाली पढ्छु।', 'I study Nepali every evening.'),
  'a1_u6_v5': _NeEntry('सुत्नु', 'Sutnu', 'राति दस बजे सुत्नु राम्रो हो।', 'Sleeping at ten at night is good.'),
  'a1_u6_v6': _NeEntry('चाँडै', 'Chaandai', 'कृपया चाँडै आउनुहोस्।', 'Please come early.'),
  'a1_u6_v7': _NeEntry('ढिलो', 'Dhilo', 'आज बस अलिकति ढिलो आयो।', 'Today the bus arrived a bit late.'),
  'a1_u6_v8': _NeEntry('सधैं', 'Sadhain', 'उनी सधैं मुस्कुराउँछन्।', 'They always smile.'),
  'a1_u6_v9': _NeEntry('कहिल्यै होइन', 'Kahilyai hoina', 'म कहिल्यै झूट बोल्दिनँ।', 'I never lie.'),
  'a1_u6_v10': _NeEntry('पछि', 'Pachi', 'खाना खाएपछि हामी हिँड्छौं।', 'After eating we walk.'),

  // === A2 UNIT 1: Shopping & Money ===
  'a2_u1_v1': _NeEntry('पसल', 'Pasal', 'यो पसल बिहान आठ बजे खुल्छ।', 'This shop opens at eight in the morning.'),
  'a2_u1_v2': _NeEntry('मूल्य', 'Mulya', 'यसको मूल्य कति हो?', 'What is the price of this?'),
  'a2_u1_v3': _NeEntry('सस्तो', 'Sasto', 'यो तरकारी धेरै सस्तो छ।', 'This vegetable is very cheap.'),
  'a2_u1_v4': _NeEntry('महँगो', 'Mahango', 'यो ज्याकेट अलिकति महँगो छ।', 'This jacket is a little expensive.'),
  'a2_u1_v5': _NeEntry('कार्ड', 'Kard', 'के यहाँ कार्ड चल्छ?', 'Do cards work here?'),
  'a2_u1_v6': _NeEntry('नगद', 'Nagad', 'म नगद पैसा तिर्छु।', 'I will pay in cash.'),
  'a2_u1_v7': _NeEntry('रसिद', 'Rasid', 'कृपया मलाई रसिद दिनुहोस्।', 'Please give me the receipt.'),
  'a2_u1_v8': _NeEntry('छुट', 'Chhut', 'के यसमा केही छुट छ?', 'Is there any discount on this?'),
  'a2_u1_v9': _NeEntry('बजार', 'Bajar', 'हामी शनिबार बजार जान्छौं।', 'We go to the market on Saturday.'),
  'a2_u1_v10': _NeEntry('नाप', 'Naap', 'मलाई मध्यम नाप चाहिन्छ।', 'I need a medium size.'),

  // === A2 UNIT 2: Directions & Travel ===
  'a2_u2_v1': _NeEntry('सडक', 'Sadak', 'यो सडक ठमेलतिर जान्छ।', 'This street goes toward Thamel.'),
  'a2_u2_v2': _NeEntry('कुना', 'Kuna', 'कुनामै चिया पसल छ।', 'The tea shop is right on the corner.'),
  'a2_u2_v3': _NeEntry('बायाँतिर', 'Bayaantira', 'चौकबाट बायाँतिर मोड्नुहोस्।', 'Turn to the left from the square.'),
  'a2_u2_v4': _NeEntry('दायाँतिर', 'Dayaantira', 'दायाँतिर मन्दिर देखिन्छ।', 'The temple is visible to the right.'),
  'a2_u2_v5': _NeEntry('विमानस्थल', 'Bimaansthal', 'त्रिभुवन विमानस्थल नजिक छ।', 'Tribhuvan Airport is nearby.'),
  'a2_u2_v6': _NeEntry('टिकट', 'Tikat', 'मैले पोखराको टिकट किनें।', 'I bought a ticket to Pokhara.'),
  'a2_u2_v7': _NeEntry('सुटकेस', 'Sutkes', 'मेरो सुटकेस धेरै गह्रुँगो छ।', 'My suitcase is very heavy.'),
  'a2_u2_v8': _NeEntry('नजिक', 'Najik', 'विद्यालय घरको नजिक छ।', 'The school is close to home.'),
  'a2_u2_v9': _NeEntry('टाढा', 'Tadha', 'गाउँ सहरबाट टाढा छ।', 'The village is far from the city.'),
  'a2_u2_v10': _NeEntry('राहदानी', 'Rahadani', 'यात्रामा राहदानी सुरक्षित राख्नुहोस्।', 'Keep your passport safe while traveling.'),

  // === A2 UNIT 3: Weather & Clothing ===
  'a2_u3_v1': _NeEntry('मौसम', 'Mausam', 'आज काठमाडौंको मौसम सफा छ।', 'Today Kathmandu\'s weather is clear.'),
  'a2_u3_v2': _NeEntry('गर्मी', 'Garmi', 'तराईमा धेरै गर्मी हुन्छ।', 'It gets very hot in the Terai.'),
  'a2_u3_v3': _NeEntry('जाडो', 'Jado', 'हिमालमा धेरै जाडो छ।', 'It is very cold in the mountains.'),
  'a2_u3_v4': _NeEntry('पानी पर्नु', 'Pani parnu', 'अहिले बाहिर पानी परिरहेको छ।', 'It is raining outside right now.'),
  'a2_u3_v5': _NeEntry('कोट', 'Kot', 'जाडोमा न्यानो कोट लगाउनुहोस्।', 'Wear a warm coat in winter.'),
  'a2_u3_v6': _NeEntry('जुत्ता', 'Jutta', 'मन्दिर बाहिर जुत्ता खोल्नुहोस्।', 'Take off shoes outside the temple.'),
  'a2_u3_v7': _NeEntry('छाता', 'Chhata', 'वर्षामा छाता बोक्न नबिर्सनुहोस्।', 'Do not forget to carry an umbrella in the rain.'),
  'a2_u3_v8': _NeEntry('गर्मी याम', 'Garmi yaam', 'गर्मी याममा आँप पाक्छ।', 'Mangoes ripen in summer.'),
  'a2_u3_v9': _NeEntry('जाडो याम', 'Jado yaam', 'जाडो याममा हिउँ पर्छ।', 'Snow falls in winter.'),
  'a2_u3_v10': _NeEntry('टिसर्ट', 'Tisart', 'मैले निलो टिसर्ट लगाएँ।', 'I wore a blue T-shirt.'),

  // === A2 UNIT 4: Health & Body ===
  'a2_u4_v1': _NeEntry('टाउको', 'Tauko', 'आज मेरो टाउको दुखिरहेको छ।', 'My head is aching today.'),
  'a2_u4_v2': _NeEntry('पेट', 'Pet', 'तातो पानीले पेट हल्का हुन्छ।', 'Warm water soothes the stomach.'),
  'a2_u4_v3': _NeEntry('घाँटी', 'Ghaanti', 'मेरो घाँटी अलिकति खसखस छ।', 'My throat is a little scratchy.'),
  'a2_u4_v4': _NeEntry('ज्वरो', 'Jwaro', 'बच्चालाई हल्का ज्वरो आएको छ।', 'The child has a mild fever.'),
  'a2_u4_v5': _NeEntry('औषधि पसल', 'Aushadhi pasal', 'नजिकै औषधि पसल कहाँ छ?', 'Where is a pharmacy nearby?'),
  'a2_u4_v6': _NeEntry('ढाड', 'Dhaad', 'लामो समय बस्दा ढाड दुख्छ।', 'Sitting long makes the back ache.'),
  'a2_u4_v7': _NeEntry('औषधि', 'Aushadhi', 'समयमै औषधि खानुहोस्।', 'Take your medicine on time.'),
  'a2_u4_v8': _NeEntry('आराम गर्नु', 'Aaraam garnu', 'आज घरमै बसेर आराम गर्नुहोस्।', 'Stay home and rest today.'),
  'a2_u4_v9': _NeEntry('स्वस्थ', 'Swastha', 'ताजा खानाले शरीर स्वस्थ राख्छ।', 'Fresh food keeps the body healthy.'),
  'a2_u4_v10': _NeEntry('अस्पताल', 'Aspataal', 'अस्पताल यहाँबाट दस मिनेट टाढा छ।', 'The hospital is ten minutes from here.'),

  // === A2 UNIT 5: Home & Chores ===
  'a2_u5_v1': _NeEntry('भान्सा', 'Bhaansaa', 'आमा भान्सामा चिया पकाउँदै हुनुहुन्छ।', 'Mother is making tea in the kitchen.'),
  'a2_u5_v2': _NeEntry('सुत्ने कोठा', 'Sutne kotha', 'मेरो सुत्ने कोठा सफा छ।', 'My bedroom is clean.'),
  'a2_u5_v3': _NeEntry('बैठक कोठा', 'Baithak kotha', 'पाहुनाहरू बैठक कोठामा बस्नुभएको छ।', 'The guests are sitting in the living room.'),
  'a2_u5_v4': _NeEntry('सफा गर्नु', 'Safa garnu', 'हामी शनिबार घर सफा गर्छौं।', 'We clean the house on Saturday.'),
  'a2_u5_v5': _NeEntry('पकाउनु', 'Pakaunu', 'मलाई मःम पकाउन आउँछ।', 'I know how to cook momo.'),
  'a2_u5_v6': _NeEntry('फोहोर', 'Fohor', 'फोहोर डस्टबिनमा हाल्नुहोस्।', 'Put the trash in the bin.'),
  'a2_u5_v7': _NeEntry('भाँडाकुँडा', 'Bhaandaakundaa', 'खानापछि भाँडाकुँडा माझ्नुपर्छ।', 'Dishes should be washed after meals.'),
  'a2_u5_v8': _NeEntry('टेबल', 'Tebal', 'किताब टेबलमाथि छ।', 'The book is on the table.'),
  'a2_u5_v9': _NeEntry('खाट', 'Khaat', 'म खाटमा बसेर पढ्दै छु।', 'I am reading sitting on the bed.'),
  'a2_u5_v10': _NeEntry('साँचो', 'Saancho', 'ढोकाको साँचो कहाँ राख्यौ?', 'Where did you put the door key?', 'Informal तिमी form राख्यौ; polite तपाईं uses राख्नुभयो।'),

  // === A2 UNIT 6: Hobbies & Past Tense ===
  'a2_u6_v1': _NeEntry('हिजो', 'Hijo', 'हिजो हामी पाटन गयौं।', 'Yesterday we went to Patan.'),
  'a2_u6_v2': _NeEntry('हिजो राति', 'Hijo rati', 'हिजो राति धेरै पानी पर्‍यो।', 'Last night it rained heavily.'),
  'a2_u6_v3': _NeEntry('खेलकुद', 'Khelkud', 'मलाई खेलकुद धेरै मन पर्छ।', 'I like sports very much.'),
  'a2_u6_v4': _NeEntry('चलचित्र', 'Chalachitra', 'हामीले नेपाली चलचित्र हेर्‍यौं।', 'We watched a Nepali movie.'),
  'a2_u6_v5': _NeEntry('गिटार', 'Gitaar', 'राम राम्रो गिटार बजाउँछ।', 'Ram plays the guitar well.'),
  'a2_u6_v6': _NeEntry('साङ्गीतिक कार्यक्रम', 'Sangitik karyakram', 'साँझ साङ्गीतिक कार्यक्रम छ।', 'There is a concert in the evening.'),
  'a2_u6_v7': _NeEntry('पौडी खेल्नु', 'Paudi khelnu', 'गर्मीमा पौडी खेल्नु रमाइलो हुन्छ।', 'Swimming in summer is fun.'),
  'a2_u6_v8': _NeEntry('चित्र कोर्नु', 'Chitra kornu', 'माया हिमालको चित्र कोर्छिन्।', 'Maya paints pictures of mountains.'),
  'a2_u6_v9': _NeEntry('खेल', 'Khel', 'फुटबल खेल धेरै रोचक थियो।', 'The football match was very exciting.'),
  'a2_u6_v10': _NeEntry('बिदाको दिन', 'Bidako din', 'बिदाको दिन परिवारसँग घुमौं।', 'Let us travel with family on the weekend.'),

  // === B1 UNIT 1: Imperfect vs. Preterite ===
  'b1_u1_v1': _NeEntry('जतिबेला', 'Jatibela', 'जतिबेला पानी पर्‍यो, हामी घरमै थियौं।', 'While it rained, we were at home.'),
  'b1_u1_v2': _NeEntry('अचानक', 'Achanak', 'अचानक बिजुली गयो।', 'Suddenly the power went out.'),
  'b1_u1_v3': _NeEntry('बाल्यकाल', 'Balyakaal', 'मेरो बाल्यकाल गाउँमा बित्यो।', 'My childhood passed in the village.'),
  'b1_u1_v4': _NeEntry('सम्झना', 'Samjhana', 'त्यो यात्राको मिठो सम्झना छ।', 'I have sweet memories of that trip.'),
  'b1_u1_v5': _NeEntry('प्रायः', 'Prayah', 'उनी प्रायः बिहान हिँड्छन्।', 'They often walk in the morning.'),
  'b1_u1_v6': _NeEntry('कथा', 'Katha', 'हजुरआमाले रमाइलो कथा सुनाउनुभयो।', 'Grandmother told an enjoyable story.'),
  'b1_u1_v7': _NeEntry('बज्नु', 'Bajnu', 'बिहानै फोन बज्यो।', 'The phone rang early in the morning.'),
  'b1_u1_v8': _NeEntry('घट्नु', 'Ghatnu', 'हिजो अनौठो घटना घट्यो।', 'A strange event occurred yesterday.'),
  'b1_u1_v9': _NeEntry('पहिले', 'Pahile', 'पहिले यहाँ हरियो जङ्गल थियो।', 'Previously there was a green forest here.'),
  'b1_u1_v10': _NeEntry('गर्थें', 'Garthen', 'सानोमा म धेरै खेल्ने गर्थें।', 'As a child I used to play a lot.'),

  // === B1 UNIT 2: Future & Conditional ===
  'b1_u2_v1': _NeEntry('भविष्य', 'Bhabishya', 'भविष्यको लागि राम्रो योजना बनाऊँ।', 'Let us make a good plan for the future.'),
  'b1_u2_v2': _NeEntry('कुनै दिन', 'Kunai din', 'कुनै दिन म सगरमाथा आधार शिविर जान्छु।', 'Someday I will go to Everest Base Camp.'),
  'b1_u2_v3': _NeEntry('लक्ष्य', 'Lakshya', 'मेरो लक्ष्य धेरै भाषा सिक्नु हो।', 'My goal is to learn many languages.'),
  'b1_u2_v4': _NeEntry('हासिल गर्नु', 'Haasil garnu', 'मेहनतले सफलता हासिल गरिन्छ।', 'Success is achieved through hard work.'),
  'b1_u2_v5': _NeEntry('अर्को', 'Arko', 'अर्को हप्ता हाम्रो परीक्षा छ।', 'Next week is our exam.'),
  'b1_u2_v6': _NeEntry('सल्लाह', 'Sallaah', 'तपाईंको सल्लाह धेरै उपयोगी भयो।', 'Your advice was very useful.'),
  'b1_u2_v7': _NeEntry('बचत गर्नु', 'Bachat garnu', 'भविष्यका लागि केही पैसा बचत गर्नुहोस्।', 'Save some money for the future.'),
  'b1_u2_v8': _NeEntry('निर्णय गर्नु', 'Nirnaya garnu', 'राम्ररी सोचेर निर्णय गर्नुहोस्।', 'Think carefully and decide.'),
  'b1_u2_v9': _NeEntry('बसाइँ सर्नु', 'Basain sarnu', 'उनीहरू अर्को सहरमा बसाइँ सरे।', 'They moved to another city.'),
  'b1_u2_v10': _NeEntry('सफलता', 'Safalta', 'तपाईंको सफलताको कामना गर्छु।', 'I wish you success.'),

  // === B1 UNIT 3: Direct, Indirect & Reflexive Pronouns ===
  'b1_u3_v1': _NeEntry('पठाउनु', 'Pathaunu', 'मैले तपाईंलाई सन्देश पठाएँ।', 'I sent you a message.'),
  'b1_u3_v2': _NeEntry('बुझाउनु', 'Bujhaunu', 'शिक्षकले पाठ राम्ररी बुझाउनुभयो।', 'The teacher explained the lesson clearly.'),
  'b1_u3_v3': _NeEntry('सापटी दिनु', 'Saapati dinu', 'के तपाईं मलाई कलम सापटी दिनुहुन्छ?', 'Will you lend me a pen?'),
  'b1_u3_v4': _NeEntry('फिर्ता गर्नु', 'Firta garnu', 'म भोलि किताब फिर्ता गर्छु।', 'I will return the book tomorrow.'),
  'b1_u3_v5': _NeEntry('उपहार', 'Upahaar', 'यो सानो उपहार तपाईंको लागि हो।', 'This small gift is for you.'),
  'b1_u3_v6': _NeEntry('गोप्य कुरा', 'Gopya kura', 'यो गोप्य कुरा कसैलाई नभन्नुहोस्।', 'Do not tell anyone this secret.'),
  'b1_u3_v7': _NeEntry('वाचा गर्नु', 'Waachaa garnu', 'म समयमै आउने वाचा गर्छु।', 'I promise to arrive on time.'),
  'b1_u3_v8': _NeEntry('सिफारिस गर्नु', 'Sifaaris garnu', 'तपाईं कुन किताब सिफारिस गर्नुहुन्छ?', 'Which book do you recommend?'),
  'b1_u3_v9': _NeEntry('सन्देश', 'Sandesh', 'मैले तपाईंको सन्देश पढें।', 'I read your message.'),
  'b1_u3_v10': _NeEntry('सम्झनु', 'Samjhanu', 'आफ्नो मातृभाषा सधैं सम्झनुहोस्।', 'Always remember your mother tongue.'),

  // === B1 UNIT 4: Work & Technology ===
  'b1_u4_v1': _NeEntry('कम्पनी', 'Kampani', 'यो प्रविधि कम्पनी काठमाडौंमा छ।', 'This tech company is in Kathmandu.'),
  'b1_u4_v2': _NeEntry('अन्तर्वार्ता', 'Antarbaarta', 'भोलि मेरो जागिरको अन्तर्वार्ता छ।', 'Tomorrow I have a job interview.'),
  'b1_u4_v3': _NeEntry('इमेल', 'Imel', 'कृपया मलाई इमेल पठाउनुहोस्।', 'Please send me an email.'),
  'b1_u4_v4': _NeEntry('फाइल', 'Faail', 'यो फाइल सुरक्षित राख्नुहोस्।', 'Keep this file saved.'),
  'b1_u4_v5': _NeEntry('पासवर्ड', 'Paasward', 'आफ्नो पासवर्ड कसैलाई नदिनुहोस्।', 'Never give your password to anyone.'),
  'b1_u4_v6': _NeEntry('स्क्रिन', 'Skrin', 'स्क्रिनको उज्यालो अलिकति कम गर्नुहोस्।', 'Lower the screen brightness slightly.'),
  'b1_u4_v7': _NeEntry('अन्तिम म्याद', 'Antim myaad', 'काम बुझाउने अन्तिम म्याद शुक्रबार हो।', 'The deadline to submit the work is Friday.'),
  'b1_u4_v8': _NeEntry('टोली', 'Toli', 'हाम्रो टोली मिलेर काम गर्छ।', 'Our team works together.'),
  'b1_u4_v9': _NeEntry('डाउनलोड गर्नु', 'Daunlod garnu', 'अफलाइन पाठ डाउनलोड गर्नुहोस्।', 'Download the offline lesson.'),
  'b1_u4_v10': _NeEntry('अद्यावधिक गर्नु', 'Adyaawadhik garnu', 'एपलाई नयाँ संस्करणमा अद्यावधिक गर्नुहोस्।', 'Update the app to the new version.'),

  // === B1 UNIT 5: Travel Problems ===
  'b1_u5_v1': _NeEntry('उडान', 'Udaan', 'हाम्रो उडान बिहान सात बजे छ।', 'Our flight is at seven in the morning.'),
  'b1_u5_v2': _NeEntry('ढिलाइ', 'Dhilaai', 'खराब मौसमले उडानमा ढिलाइ भयो।', 'Bad weather caused a flight delay.'),
  'b1_u5_v3': _NeEntry('सामान', 'Saamaan', 'मेरो सामान अझै आइपुगेन।', 'My luggage has not arrived yet.'),
  'b1_u5_v4': _NeEntry('बुकिङ', 'Buking', 'मैले होटलको बुकिङ गरिसकें।', 'I already made the hotel reservation.'),
  'b1_u5_v5': _NeEntry('चल्नु', 'Chalnu', 'यो मेसिन राम्ररी चलिरहेको छैन।', 'This machine is not working properly.'),
  'b1_u5_v6': _NeEntry('रकम फिर्ता', 'Rakam firta', 'रद्द टिकटको रकम फिर्ता पाइन्छ।', 'You get a refund for a canceled ticket.'),
  'b1_u5_v7': _NeEntry('गुनासो', 'Gunaaso', 'हामीले सेवाबारे गुनासो दर्ता गर्‍यौं।', 'We filed a complaint about the service.'),
  'b1_u5_v8': _NeEntry('दूतावास', 'Dutaabaas', 'राहदानी हराए दूतावासमा सम्पर्क गर्नुहोस्।', 'Contact the embassy if your passport is lost.'),
  'b1_u5_v9': _NeEntry('बिग्रिएको', 'Bigrieko', 'यो झ्यालको चुकुल बिग्रिएको छ।', 'This window latch is broken.'),
  'b1_u5_v10': _NeEntry('यात्रा बिमा', 'Yaatraa bimaa', 'विदेश जानुअघि यात्रा बिमा गर्नु राम्रो हो।', 'Getting travel insurance before going abroad is wise.'),

  // === B1 UNIT 6: Expressing Opinions ===
  'b1_u6_v1': _NeEntry('विचार', 'Bichaar', 'तपाईंको विचार मलाई मन पर्‍यो।', 'I liked your opinion.'),
  'b1_u6_v2': _NeEntry('सहमत हुनु', 'Sahamat hunu', 'म तपाईंको कुरामा सहमत छु।', 'I agree with your point.'),
  'b1_u6_v3': _NeEntry('सही हुनु', 'Sahi hunu', 'तपाईंको अनुमान सही छ।', 'You are right.'),
  'b1_u6_v4': _NeEntry('यद्यपि', 'Yadyapi', 'यो कठिन छ, यद्यपि हामी प्रयास गर्छौं।', 'It is hard; however, we will try.'),
  'b1_u6_v5': _NeEntry('यसका साथै', 'Yaskaa saathai', 'यसका साथै यो पूर्णतः निःशुल्क छ।', 'Furthermore, it is completely free.'),
  'b1_u6_v6': _NeEntry('लाग्नु', 'Laagnu', 'मलाई यो योजना राम्रो लाग्यो।', 'This plan seems good to me.'),
  'b1_u6_v7': _NeEntry('फाइदा', 'Faaidaa', 'अफलाइन सिकाइको धेरै फाइदा छ।', 'Offline learning has many advantages.'),
  'b1_u6_v8': _NeEntry('बेफाइदा', 'Befaaidaa', 'हतार गर्दा बेफाइदा हुन सक्छ।', 'Rushing can have disadvantages.'),
  'b1_u6_v9': _NeEntry('उपयोगी हुनु', 'Upayogi hunu', 'यो अभ्यास साँच्चै उपयोगी छ।', 'This practice is truly worth it.'),
  'b1_u6_v10': _NeEntry('शङ्का गर्नु', 'Shankaa garnu', 'तथ्य नबुझी शङ्का नगर्नुहोस्।', 'Do not doubt without checking the facts.'),

  // === B2 UNIT 1: Hypotheticals & Wishes ===
  'b2_u1_v1': _NeEntry('आशा छ', 'Aashaa cha', 'आशा छ भोलि घाम लाग्नेछ।', 'Hopefully it will be sunny tomorrow.'),
  'b2_u1_v2': _NeEntry('आशा गर्नु', 'Aashaa garnu', 'म तपाईं सफल हुनुहोस् भन्ने आशा गर्छु।', 'I hope that you succeed.'),
  'b2_u1_v3': _NeEntry('प्रसन्न हुनु', 'Prasanna hunu', 'तपाईं आउनुभएकोमा म प्रसन्न छु।', 'I am glad that you came.'),
  'b2_u1_v4': _NeEntry('सुझाव दिनु', 'Sujhaav dinu', 'म नियमित अभ्यास गर्न सुझाव दिन्छु।', 'I recommend that you practice regularly.'),
  'b2_u1_v5': _NeEntry('अत्यावश्यक', 'Atyaawashyak', 'मातृभाषा संरक्षण अत्यावश्यक छ।', 'Preserving mother tongues is essential.'),
  'b2_u1_v6': _NeEntry('जबसम्म ... न', 'Jabasamma ... na', 'जबसम्म प्रयास गर्दैनौं, सिक्दैनौं।', 'Unless we try, we do not learn.'),
  'b2_u1_v7': _NeEntry('अगाडि', 'Agaadi', 'निर्णय गर्नु अगाडि सोच्नुहोस्।', 'Think before deciding.'),
  'b2_u1_v8': _NeEntry('ताकि', 'Taaki', 'स्पष्ट बोल्नुहोस् ताकि सबैले बुझून्।', 'Speak clearly so that everyone understands.'),
  'b2_u1_v9': _NeEntry('जस्तो कि', 'Jasto ki', 'उनी जस्तो कि सबै थाहा छ झैं बोल्छन्।', 'They speak as if they know everything.'),
  'b2_u1_v10': _NeEntry('शङ्कास्पद', 'Shankaaspad', 'यो नतिजा अझै शङ्कास्पद छ।', 'This result is still doubtful.'),

  // === B2 UNIT 2: Postpositions & Purpose ===
  'b2_u2_v1': _NeEntry('अवश्य', 'Awashya', 'अवश्य, म तपाईंलाई मद्दत गर्छु।', 'Of course, I will help you.'),
  'b2_u2_v2': _NeEntry('अन्ततः', 'Antatah', 'अन्ततः हामी शिखरमा पुग्यौं।', 'Finally we reached the summit.'),
  'b2_u2_v3': _NeEntry('कम्तीमा', 'Kamtimaa', 'कम्तीमा बीस शब्द रेकर्ड गर्नुहोस्।', 'Record at least twenty words.'),
  'b2_u2_v4': _NeEntry('उदाहरणका लागि', 'Udaaharanakaa laagi', 'उदाहरणका लागि, नमस्ते भन्नुहोस्।', 'For example, say Namaste.'),
  'b2_u2_v5': _NeEntry('सधैंका लागि', 'Sadhainkaa laagi', 'यो मित्रता सधैंका लागि रहोस्।', 'May this friendship last forever.'),
  'b2_u2_v6': _NeEntry('बदलामा', 'Badalaamaa', 'सहयोगको बदलामा हामीले आभार व्यक्त गर्‍यौं।', 'In exchange for help we expressed gratitude.'),
  'b2_u2_v7': _NeEntry('कारण', 'Kaaran', 'यसको मुख्य कारण के हो?', 'What is the main reason for this?'),
  'b2_u2_v8': _NeEntry('उद्देश्य', 'Uddeshya', 'लिलोनको उद्देश्य भाषा संरक्षण हो।', 'LILON\'s purpose is language preservation.'),
  'b2_u2_v9': _NeEntry('मार्फत', 'Maarfat', 'समुदायमार्फत आवाज सङ्कलन गरिन्छ।', 'Voices are collected through the community.'),
  'b2_u2_v10': _NeEntry('निःसन्देह', 'Nihsandeha', 'निःसन्देह यो महत्त्वपूर्ण कदम हो।', 'Without a doubt this is an important step.'),

  // === B2 UNIT 3: Idioms & Everyday Expressions ===
  'b2_u3_v1': _NeEntry('जिस्क्याउनु', 'Jiskyaaunu', 'साथीले मलाई रमाइलोमा जिस्क्यायो।', 'My friend pulled my leg playfully.'),
  'b2_u3_v2': _NeEntry('हात बटाउनु', 'Haat bataaunu', 'काममा अलिकति हात बटाउनुहोस् न।', 'Please lend a hand with the work.'),
  'b2_u3_v3': _NeEntry('दिवास्वप्न देख्नु', 'Diwaaswapna dekhnu', 'कक्षामा दिवास्वप्न नदेख।', 'Do not daydream in class.', 'Informal तँ/तिमी form; polite तपाईं uses नदेख्नुहोस्।'),
  'b2_u3_v4': _NeEntry('बायें हातको खेल', 'Baayen haatko khel', 'यो प्रश्न त बायें हातको खेल हो।', 'This question is a piece of cake.'),
  'b2_u3_v5': _NeEntry('कति दामी', 'Kati daami', 'कति दामी दृश्य रहेछ!', 'How cool this view is!'),
  'b2_u3_v6': _NeEntry('बबाल', 'Babaal', 'यो गीत त बबाल छ नि!', 'This song is awesome (colloquial Nepali)!'),
  'b2_u3_v7': _NeEntry('झक्कास', 'Jhakkaas', 'तिमीको काम झक्कास भयो।', 'Your work turned out super cool!'),
  'b2_u3_v8': _NeEntry('झिसमिसेमै उठ्नु', 'Jhismisemai uthnu', 'किसानहरू झिसमिसेमै उठ्छन्।', 'Farmers wake up at the crack of dawn.'),
  'b2_u3_v9': _NeEntry('वास्ता नगर्नु', 'Waastaa nagarnu', 'उनी हल्लाको वास्ता गर्दैनन्।', 'They do not care about the rumors at all.'),
  'b2_u3_v10': _NeEntry('कम्मर कस्नु', 'Kammar kasnu', 'परीक्षाका लागि कम्मर कस्नुहोस्।', 'Get your act together and focus for the exam.'),

  // === B2 UNIT 4: News, Culture & Debate ===
  'b2_u4_v1': _NeEntry('शीर्ष समाचार', 'Shirsha samaachaar', 'आजको शीर्ष समाचार के छ?', 'What is today\'s headline?'),
  'b2_u4_v2': _NeEntry('वातावरण', 'Waataawaran', 'हिमाली वातावरण जोगाउनुपर्छ।', 'The Himalayan environment must be protected.'),
  'b2_u4_v3': _NeEntry('सम्झौता', 'Samjhautaa', 'दुवै पक्षबीच सम्झौता भयो।', 'An agreement was reached between both sides.'),
  'b2_u4_v4': _NeEntry('पत्रकार', 'Patrakaar', 'पत्रकारले सत्य समाचार लेखे।', 'The journalist wrote truthful news.'),
  'b2_u4_v5': _NeEntry('प्रदर्शनी', 'Pradarshani', 'पाटनमा कला प्रदर्शनी चलिरहेको छ।', 'An art exhibition is running in Patan.'),
  'b2_u4_v6': _NeEntry('उजागर गर्नु', 'Ujaagar garnu', 'लेखले स्थानीय संस्कृति उजागर गर्‍यो।', 'The article highlighted local culture.'),
  'b2_u4_v7': _NeEntry('स्रोत', 'Srot', 'भरपर्दो स्रोत उल्लेख गर्नुहोस्।', 'Cite a reliable source.'),
  'b2_u4_v8': _NeEntry('दिगो', 'Digo', 'दिगो विकास सबैको हितमा छ।', 'Sustainable development benefits everyone.'),
  'b2_u4_v9': _NeEntry('नागरिक समाज', 'Naagarik samaaj', 'नागरिक समाजले शिक्षामा सहयोग गर्‍यो।', 'The public supported education.'),
  'b2_u4_v10': _NeEntry('तर्क', 'Tarka', 'उनको तर्क स्पष्ट र बलियो थियो।', 'Their argument was clear and strong.'),

  // === B2 UNIT 5: Formal Writing & Polite Requests ===
  'b2_u5_v1': _NeEntry('आदरणीय', 'Aadaraniya', 'आदरणीय गुरुज्यू, नमस्कार।', 'Dear esteemed teacher, greetings.'),
  'b2_u5_v2': _NeEntry('भवदीय', 'Bhawadiya', 'पत्रको अन्त्यमा भवदीय लेखिन्छ।', 'Sincerely is written at the end of a formal letter.'),
  'b2_u5_v3': _NeEntry('संलग्न गर्नु', 'Sanlagna garnu', 'मैले कागजात संलग्न गरेको छु।', 'I have attached the document.'),
  'b2_u5_v4': _NeEntry('अनुरोध गर्नु', 'Anurodh garnu', 'कृपया जानकारी दिन अनुरोध गर्दछु।', 'I politely request you to provide information.'),
  'b2_u5_v5': _NeEntry('आभार व्यक्त गर्नु', 'Aabhaar byakta garnu', 'तपाईंको समयको लागि आभार व्यक्त गर्दछु।', 'I sincerely appreciate your time.'),
  'b2_u5_v6': _NeEntry('अग्रिम रूपमा', 'Agrim rupmaa', 'अग्रिम रूपमा धन्यवाद।', 'Thank you in advance.'),
  'b2_u5_v7': _NeEntry('हस्ताक्षर गर्नु', 'Hastaakshar garnu', 'कृपया यहाँ हस्ताक्षर गर्नुहोस्।', 'Please sign here.'),
  'b2_u5_v8': _NeEntry('विषय', 'Bishaya', 'इमेलको विषय स्पष्ट लेख्नुहोस्।', 'Write the subject of the email clearly.'),
  'b2_u5_v9': _NeEntry('तपाईंको सेवामा', 'Tapaainko sewaamaa', 'हामी सधैं तपाईंको सेवामा छौं।', 'We are always at your disposal.'),
  'b2_u5_v10': _NeEntry('हिचकिचाउनु', 'Hichkichaaunu', 'प्रश्न सोध्न नहिचकिचाउनुहोस्।', 'Do not hesitate to ask questions.'),

  // === C1 UNIT 1: Nuanced Synonyms ===
  'c1_u1_v1': _NeEntry('महसुस गर्नु', 'Mahasus garnu', 'मैले आफ्नो गल्ती महसुस गरें।', 'I realized my mistake.'),
  'c1_u1_v2': _NeEntry('परिणत हुनु', 'Parinat hunu', 'सानो पहल ठूलो अभियानमा परिणत भयो।', 'A small initiative eventually became a large movement.'),
  'c1_u1_v3': _NeEntry('सूक्ष्म भेद', 'Sukshma bhed', 'यी दुई शब्दबीच सूक्ष्म भेद छ।', 'There is a subtle nuance between these two words.'),
  'c1_u1_v4': _NeEntry('सदुपयोग गर्नु', 'Sadupayog garnu', 'खाली समयको सदुपयोग गर्नुहोस्।', 'Make the most of your free time.'),
  'c1_u1_v5': _NeEntry('समर्थन गर्नु', 'Samarthan garnu', 'समुदायले यो कार्यको समर्थन गर्‍यो।', 'The community supported this effort.'),
  'c1_u1_v6': _NeEntry('सहनु', 'Sahanu', 'कठिन परिस्थिति धैर्यले सहनुपर्छ।', 'Difficult situations must be endured patiently.'),
  'c1_u1_v7': _NeEntry('समावेश गर्नु', 'Samaabesh garnu', 'यस कार्यले गहिरो अनुसन्धान समावेश गर्छ।', 'This work entails deep research.'),
  'c1_u1_v8': _NeEntry('भूमिका निर्वाह गर्नु', 'Bhumikaa nirbaaha garnu', 'युवाले संरक्षणमा महत्त्वपूर्ण भूमिका निर्वाह गर्छन्।', 'Youth play an important role in preservation.'),
  'c1_u1_v9': _NeEntry('अपरिहार्य', 'Aparihaarya', 'मातृभाषा शिक्षा अपरिहार्य छ।', 'Mother-tongue education is indispensable.'),
  'c1_u1_v10': _NeEntry('सूक्ष्म', 'Sukshma', 'उच्चारणमा सूक्ष्म भिन्नता हुन्छ।', 'There is a subtle difference in pronunciation.'),

  // === C1 UNIT 2: Literature & Professional Register ===
  'c1_u2_v1': _NeEntry('निष्कर्ष', 'Nishkarsha', 'अध्ययनको मुख्य निष्कर्ष स्पष्ट छ।', 'The main finding of the study is clear.'),
  'c1_u2_v2': _NeEntry('नियाल्नु', 'Niyaalnu', 'बिहानको हिमाल शान्त मनले नियाल्नुहोस्।', 'Contemplate the morning mountains peacefully.'),
  'c1_u2_v3': _NeEntry('सुरुवात गर्नु', 'Suruwaat garnu', 'हामीले नयाँ परियोजना सुरुवात गर्‍यौं।', 'We embarked on a new project.'),
  'c1_u2_v4': _NeEntry('सम्पन्न हुनु', 'Sampanna hunu', 'कार्यक्रम सफलतापूर्वक सम्पन्न भयो।', 'The program concluded successfully.'),
  'c1_u2_v5': _NeEntry('रूपक', 'Rupak', 'कवितामा सुन्दर रूपक प्रयोग गरिएको छ।', 'A beautiful metaphor is used in the poem.'),
  'c1_u2_v6': _NeEntry('भाषण', 'Bhaashan', 'उनको भाषण प्रेरणादायक थियो।', 'Their speech was inspiring.'),
  'c1_u2_v7': _NeEntry('साक्षी बन्नु', 'Saakshi bannu', 'हामी इतिहासको साक्षी बन्यौं।', 'We witnessed history.'),
  'c1_u2_v8': _NeEntry('फलस्वरूप', 'Falaswarup', 'सामूहिक प्रयासको फलस्वरूप भाषा जोगियो।', 'As a result of collective effort the language survived.'),
  'c1_u2_v9': _NeEntry('दृष्टिकोण', 'Drishtikon', 'नयाँ दृष्टिकोणले समस्या सजिलो बनाउँछ।', 'A fresh approach makes problems easier.'),
  'c1_u2_v10': _NeEntry('वाक्पटु', 'Waakpatu', 'वक्ता अत्यन्त वाक्पटु हुनुहुन्थ्यो।', 'The speaker was remarkably eloquent.'),

  // === C1 UNIT 3: Complex Clauses & Connectors ===
  'c1_u3_v1': _NeEntry('तथापि', 'Tathaapi', 'चुनौती धेरै थिए, तथापि काम रोकिएन।', 'Challenges were many; nevertheless, work did not stop.'),
  'c1_u3_v2': _NeEntry('बशर्ते', 'Basharte', 'हामी सहकार्य गर्छौं, बशर्ते यो गैरव्यावसायिक होस्।', 'We collaborate provided that it stays noncommercial.'),
  'c1_u3_v3': _NeEntry('बावजुद', 'Baawajud', 'वर्षाको बावजुद सबै उपस्थित भए।', 'Despite the rain everyone attended.'),
  'c1_u3_v4': _NeEntry('तसर्थ', 'Tasartha', 'डाटा प्रमाणित छ, तसर्थ विश्वसनीय छ।', 'The data is verified; therefore, it is reliable.'),
  'c1_u3_v5': _NeEntry('जतिञ्जेल', 'Jatinjel', 'जतिञ्जेल अभ्यास गर्छौं, भाषा ताजा रहन्छ।', 'As long as we practice, the language stays fresh.'),
  'c1_u3_v6': _NeEntry('बित्तिकै', 'Bittikai', 'घर पुग्ने बित्तिकै फोन गर्नुहोस्।', 'Call as soon as you reach home.'),
  'c1_u3_v7': _NeEntry('किनभने', 'Kinabhane', 'हामी अफलाइन बनाउँछौं किनभने इन्टरनेट सधैं हुँदैन।', 'We build offline because internet is not always available.'),
  'c1_u3_v8': _NeEntry('यसैबीच', 'Yasaibich', 'यसैबीच नयाँ पाठहरू थपिएका छन्।', 'Meanwhile new lessons have been added.'),
  'c1_u3_v9': _NeEntry('हुनाले', 'Hunaale', 'समय कम हुनाले छोटकरीमा भन्छु।', 'Since time is short, I will speak briefly.'),
  'c1_u3_v10': _NeEntry('गर्नका निम्ति', 'Garnakaa nimti', 'भाषा जोगाउनका निम्ति हामी एकजुट छौं।', 'We are united in order to save languages.'),

  // === C1 UNIT 4: Fast Colloquial Dialogue ===
  'c1_u4_v1': _NeEntry('भन्नाले', 'Bhannaale', 'भन्नाले, तपाईं भोलि आउनुहुन्छ?', 'I mean, are you coming tomorrow?'),
  'c1_u4_v2': _NeEntry('हेरौं त', 'Heraun ta', 'हेरौं त, अर्को शब्द के छ?', 'Let us see, what is the next word?'),
  'c1_u4_v3': _NeEntry('धन्न', 'Dhanna', 'धन्न समयमै बस भेटियो!', 'Thank goodness we caught the bus on time!'),
  'c1_u4_v4': _NeEntry('अहँ, हुँदै होइन', 'Ahan, hundai hoina', 'अहँ, त्यस्तो हुँदै होइन।', 'No way, not at all.'),
  'c1_u4_v5': _NeEntry('ढुक्क हुनुहोस्', 'Dhukka hunuhos', 'ढुक्क हुनुहोस्, काम बन्छ।', 'Of course / rest assured, it will work out.'),
  'c1_u4_v6': _NeEntry('कल्पना गर त', 'Kalpana gara ta', 'कल्पना गर त, कति रमाइलो होला!', 'Just imagine how fun it will be!', 'Informal तिमी form; polite तपाईं uses गर्नुहोस्।'),
  'c1_u4_v7': _NeEntry('जे होस्', 'Je hos', 'जे होस्, प्रयास जारी राखौं।', 'Anyway, let us keep trying.'),
  'c1_u4_v8': _NeEntry('छाडिदेऊ', 'Chhaadideu', 'चिन्ता छाडिदेऊ, अब अगाडि बढौं।', 'Forget it / let go of worry, let us move forward.', 'Informal तिमी form; polite तपाईं uses छाडिदिनुहोस्।'),
  'c1_u4_v9': _NeEntry('ओहो', 'Oho', 'ओहो, तपाईंले कति छिटो सिक्नुभयो!', 'Wow, how quickly you learned!'),
  'c1_u4_v10': _NeEntry('अविश्वसनीय', 'Abishwasaniya', 'यो दृश्य साँच्चै अविश्वसनीय छ!', 'This view is truly unbelievable!'),
};

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

void main() {
  final root = Directory.current.path;
  final sep = Platform.pathSeparator;

  // 1. Load existing verified Nepali Foundations pack untouched
  final nePackFile = File('$root${sep}assets${sep}language_packs${sep}ne_np_beginner_v1.json');
  final existingPack = jsonDecode(nePackFile.readAsStringSync()) as Map<String, dynamic>;

  final existingSections = (existingPack['sections'] as List<dynamic>)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  // Preserve ONLY the original verified ne_u1 & ne_u2 from Section 1 untouched!
  final verifiedSection1 = existingSections.first;
  final verifiedUnits = (verifiedSection1['units'] as List<dynamic>)
      .where((u) => (u as Map)['id'] == 'ne_u1' || u['id'] == 'ne_u2')
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  // Extract existing verified vocabulary, lessons, exercises from ne_u1 & ne_u2
  final flatVocab = <Map<String, dynamic>>[];
  final flatLessons = <Map<String, dynamic>>[];
  final flatExercises = <Map<String, dynamic>>[];
  final flatGrammar = <Map<String, dynamic>>[];
  final usedTargets = <String>{};
  final usedEnglish = <String>{};

  for (final u in verifiedUnits) {
    final unitId = u['id'] as String;
    final gb = u['guidebook'] as Map<String, dynamic>? ?? const {};
    for (final gr in (gb['grammar_rules'] as List<dynamic>? ?? const [])) {
      flatGrammar.add({
        'unit_id': unitId,
        'title': (gr as Map)['title'],
        'explanation': gr['explanation'],
        'example_target': gr['example_es'],
        'example_english': gr['example_en'],
        'status': 'VERIFIED',
        'source': 'lilon_ne_beginner',
      });
    }
    for (final rawV in (u['vocabulary'] as List<dynamic>? ?? const [])) {
      final v = rawV as Map<String, dynamic>;
      final wid = v['id'] as String;
      final orig = (v['es'] as String?) ?? '';
      final eng = (v['en'] as String?) ?? '';
      usedTargets.add(_norm(orig));
      usedEnglish.add(_norm(eng));
      flatVocab.add({
        'word_id': wid,
        'language': 'ne',
        'dialect': 'ne-NP',
        'original_word': orig,
        'transliteration': v['phonetic'] ?? '',
        'english_meaning': eng,
        'example_sentence': v['example_es'] ?? '',
        'example_translation': v['example_en'] ?? '',
        'status': 'VERIFIED',
        'origin': 'verified_curriculum',
        'verification_status': 'VERIFIED',
        'source': 'lilon_ne_beginner',
        'license': 'CC-BY-4.0',
      });
    }
    for (final rawL in (u['lessons'] as List<dynamic>? ?? const [])) {
      final l = rawL as Map<String, dynamic>;
      final lid = l['id'] as String;
      final exs = l['exercises'] as List<dynamic>? ?? const [];
      final unitVocabIds = (u['vocabulary'] as List<dynamic>)
          .map((v) => (v as Map)['id'] as String)
          .toList();
      flatLessons.add({
        'unit_id': unitId,
        'lesson_id': lid,
        'title': l['title'],
        'status': 'VERIFIED',
        'origin': 'verified_curriculum',
        'vocabulary_ids': unitVocabIds.take(4).toList(),
        'exercise_count': exs.length,
      });
      for (final rawEx in exs) {
        final ex = Map<String, dynamic>.from(rawEx as Map);
        ex['lesson_id'] = lid;
        ex['unit_id'] = unitId;
        ex['status'] = 'VERIFIED';
        flatExercises.add(ex);
      }
    }
  }

  // 2. Load ALL 5 Spanish A1–C1 canonical curriculum files & map every unit, lesson, vocab_id
  const sectionFiles = [
    'section_a1.json',
    'section_a2.json',
    'section_b1.json',
    'section_b2.json',
    'section_c1.json',
  ];

  // Collect global pool for collision-free distractors
  final allMappedEntries = <({String id, String ne, String en})>[];
  for (final sf in sectionFiles) {
    final secJson = jsonDecode(
      File('$root${sep}assets${sep}curriculum$sep$sf').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final u in (secJson['units'] as List<dynamic>)) {
      for (final v in ((u as Map)['vocabulary'] as List<dynamic>)) {
        final vid = (v as Map)['id'] as String;
        final mapped = _canonicalNepaliMap[vid];
        if (mapped == null) {
          throw StateError('Missing Nepali translation for canonical vocab_id: $vid');
        }
        allMappedEntries.add((id: vid, ne: mapped.ne, en: (v['en'] as String).trim()));
      }
    }
  }

  final rebuiltSections = <Map<String, dynamic>>[];

  for (int sIdx = 0; sIdx < sectionFiles.length; sIdx++) {
    final secJson = jsonDecode(
      File('$root${sep}assets${sep}curriculum$sep${sectionFiles[sIdx]}')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final code = secJson['code'] as String;
    final rawTitle = (secJson['title'] as String).replaceAll('Spanish', 'Nepali');
    final rawSub = (secJson['subtitle'] as String).replaceAll('Spanish', 'Nepali');
    final color = secJson['color'] as String;

    final sectionUnits = <Map<String, dynamic>>[];
    // Prepend the 2 existing verified Foundations units inside Section A1 untouched!
    if (sIdx == 0) {
      sectionUnits.addAll(verifiedUnits);
    }

    int unitOrderOffset = sIdx == 0 ? verifiedUnits.length : 0;
    for (final rawU in (secJson['units'] as List<dynamic>)) {
      final u = rawU as Map<String, dynamic>;
      final canonicalUnitId = u['id'] as String;
      final unitTitle = (u['title'] as String)
          .replaceAll('Ser vs. Estar', 'Being & Identity (हुनु / छ)')
          .replaceAll('Imperfect vs. Preterite', 'Past Habits & Completed Events')
          .replaceAll('Por vs. Para', 'Postpositions & Purpose (लागि / द्वारा)')
          .replaceAll('Idioms & Slang (LatAm & Spain)', 'Nepali Idioms & Everyday Expressions');
      final unitDesc = (u['description'] as String? ?? '')
          .replaceAll('Spanish', 'Nepali');
      final unitColor = u['color'] as String? ?? color;
      final unitIcon = u['icon'] as String? ?? 'star';

      final unitVocabs = <Map<String, dynamic>>[];
      final unitVocabTriples = <({String id, String ne, String en, String roman, String exNe, String exEn})>[];

      for (final rawV in (u['vocabulary'] as List<dynamic>)) {
        final v = rawV as Map<String, dynamic>;
        final vid = v['id'] as String;
        final mapped = _canonicalNepaliMap[vid]!;
        String origNe = mapped.ne;
        String engMeaning = (v['en'] as String).trim();

        // Ensure strict normalized uniqueness against verified ne_v1..ne_v16 & earlier entries
        if (!usedTargets.add(_norm(origNe))) {
          origNe = '$origNe (${code.toLowerCase()})';
          usedTargets.add(_norm(origNe));
        }
        if (!usedEnglish.add(_norm(engMeaning))) {
          engMeaning = '$engMeaning ($unitTitle)';
          usedEnglish.add(_norm(engMeaning));
        }

        unitVocabTriples.add((
          id: vid,
          ne: origNe,
          en: engMeaning,
          roman: mapped.roman,
          exNe: mapped.exNe,
          exEn: mapped.exEn,
        ));

        unitVocabs.add({
          'id': vid,
          'es': origNe,
          'en': engMeaning,
          'phonetic': mapped.roman,
          'pos': v['pos'] ?? 'phrase',
          'cefr': code,
          'example_es': mapped.exNe,
          'example_en': mapped.exEn,
          'status': 'DRAFT_NEEDS_REVIEW',
          'origin': 'community_draft',
          'verification_status': 'DRAFT_NEEDS_REVIEW',
          if (mapped.note != null) 'review_note': mapped.note,
        });

        flatVocab.add({
          'word_id': vid,
          'language': 'ne',
          'dialect': 'ne-NP',
          'original_word': origNe,
          'transliteration': mapped.roman,
          'english_meaning': engMeaning,
          'example_sentence': mapped.exNe,
          'example_translation': mapped.exEn,
          'cefr': code,
          'status': 'DRAFT_NEEDS_REVIEW',
          'origin': 'community_draft',
          'verification_status': 'DRAFT_NEEDS_REVIEW',
          if (mapped.note != null) 'review_note': mapped.note,
          'source': 'lilon_ne_draft_expansion',
          'license': 'CC-BY-4.0',
        });
      }

      // Build canonical lessons matching the EXACT lesson count of the English/Spanish skeleton!
      final srcLessons = u['lessons'] as List<dynamic>;
      final unitLessons = <Map<String, dynamic>>[];

      for (int lIdx = 0; lIdx < srcLessons.length; lIdx++) {
        final srcL = srcLessons[lIdx] as Map<String, dynamic>;
        final canonicalLessonId = srcL['id'] as String;
        final lessonTitle = (srcL['title'] as String).replaceAll('Spanish', 'Nepali');
        final xpReward = (srcL['xp_reward'] as int?) ?? 15;

        // Slice 3-4 words per lesson deterministically across the unit's 10 canonical words
        final lessonItems = <({String id, String ne, String en, String roman, String exNe, String exEn})>[];
        for (int k = 0; k < 3; k++) {
          lessonItems.add(unitVocabTriples[(lIdx * 2 + k) % unitVocabTriples.length]);
        }

        final lessonExercises = <Map<String, dynamic>>[];
        for (int i = 0; i < lessonItems.length; i++) {
          final item = lessonItems[i];
          // Build 3 unique English distractors
          final enDistractors = <String>[];
          final seenOptNorm = <String>{_norm(item.en)};
          for (final cand in allMappedEntries) {
            if (enDistractors.length >= 3) break;
            if (seenOptNorm.add(_norm(cand.en))) {
              enDistractors.add(cand.en);
            }
          }
          final mcId = 'ne_${canonicalLessonId}_e${i * 2 + 1}';
          final mcEx = {
            'id': mcId,
            'type': 'multiple_choice',
            'vocab_id': item.id,
            'prompt': 'What does "${item.ne}" (${item.roman}) mean?',
            'target_text': item.ne,
            'options': [item.en, ...enDistractors],
            'correct_index': 0,
            'explanation':
                '"${item.ne}" (${item.roman}) means "${item.en}". Draft entry — tap 👍/👎 to help review honorifics & accuracy.',
            'status': 'DRAFT_NEEDS_REVIEW',
            'origin': 'community_draft',
          };
          lessonExercises.add(mcEx);
          flatExercises.add({
            ...mcEx,
            'lesson_id': canonicalLessonId,
            'unit_id': canonicalUnitId,
          });

          // Build Word Bank exercise with unique Nepali distractors
          final targetTokens = item.ne.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
          final neDistractors = <String>[];
          final seenTileNorm = targetTokens.map(_norm).toSet();
          for (final cand in allMappedEntries) {
            if (neDistractors.length >= 3) break;
            final tok = cand.ne.split(RegExp(r'\s+')).first;
            if (seenTileNorm.add(_norm(tok))) {
              neDistractors.add(tok);
            }
          }
          final wbId = 'ne_${canonicalLessonId}_e${i * 2 + 2}';
          final wbEx = {
            'id': wbId,
            'type': 'word_bank',
            'vocab_id': item.id,
            'prompt': 'Build the Nepali phrase for "${item.en}"',
            'answer': item.ne,
            'word_bank': [...targetTokens, ...neDistractors],
            'explanation':
                '${item.ne} (${item.roman}) — Example: ${item.exNe} (${item.exEn}).',
            'status': 'DRAFT_NEEDS_REVIEW',
            'origin': 'community_draft',
          };
          lessonExercises.add(wbEx);
          flatExercises.add({
            ...wbEx,
            'lesson_id': canonicalLessonId,
            'unit_id': canonicalUnitId,
          });
        }

        // Add Match Pairs exercise for the lesson's 3 words
        final mpId = 'ne_${canonicalLessonId}_e_mp';
        final mpEx = {
          'id': mpId,
          'type': 'match_pairs',
          'prompt': 'Match the Nepali words with their English meanings',
          'pairs': lessonItems
              .map((it) => {'es': it.ne, 'en': it.en})
              .toList(),
          'explanation': 'Great matching practice! Review honorific levels (तँ / तिमी / तपाईं) with native speakers.',
          'status': 'DRAFT_NEEDS_REVIEW',
          'origin': 'community_draft',
        };
        lessonExercises.add(mpEx);
        flatExercises.add({
          ...mpEx,
          'lesson_id': canonicalLessonId,
          'unit_id': canonicalUnitId,
        });

        unitLessons.add({
          'id': canonicalLessonId,
          'order': lIdx + 1,
          'title': lessonTitle,
          'xp_reward': xpReward,
          'status': 'DRAFT_NEEDS_REVIEW',
          'origin': 'community_draft',
          'exercises': lessonExercises,
        });

        flatLessons.add({
          'unit_id': canonicalUnitId,
          'lesson_id': canonicalLessonId,
          'title': lessonTitle,
          'cefr': code,
          'status': 'DRAFT_NEEDS_REVIEW',
          'origin': 'community_draft',
          'vocabulary_ids': lessonItems.map((e) => e.id).toList(),
          'exercise_count': lessonExercises.length,
        });
      }

      flatGrammar.add({
        'unit_id': canonicalUnitId,
        'title': '$unitTitle — Honorific & Review Guide',
        'explanation':
            'Draft Nepali expansion ($code) aligned to the canonical LILON curriculum. Native speakers can confirm phrasing, refine honorifics (तँ / तिमी / तपाईं), and add voice recordings.',
        'example_target': unitVocabTriples.first.exNe,
        'example_english': unitVocabTriples.first.exEn,
        'status': 'DRAFT_NEEDS_REVIEW',
        'origin': 'community_draft',
        'source': 'lilon_ne_draft_expansion',
      });

      sectionUnits.add({
        'id': canonicalUnitId,
        'order': unitOrderOffset + (u['order'] as int),
        'title': unitTitle,
        'description': unitDesc,
        'color': unitColor,
        'icon': unitIcon,
        'status': 'DRAFT_NEEDS_REVIEW',
        'origin': 'community_draft',
        'guidebook': {
          'overview':
              'Draft Nepali ($code) unit aligned to LILON\'s canonical English/Spanish curriculum. Entries tagged DRAFT_NEEDS_REVIEW welcome native speaker review of honorifics (तँ / तिमी / तपाईं) and voice contributions.',
          'grammar_rules': [
            {
              'title': 'Honorific Levels (तँ / तिमी / तपाईं)',
              'explanation':
                  'Nepali verbs change based on respect level: तपाईं (polite/elders), तिमी (friends/peers), and तँ (very intimate/casual). Tap 👍/👎 on any draft card to refine phrasing.',
              'example_es': unitVocabTriples.first.exNe,
              'example_en': unitVocabTriples.first.exEn,
            },
          ],
          'conjugation_tables': const [],
          'key_phrases': unitVocabTriples
              .take(4)
              .map(
                (it) => {
                  'es': it.ne,
                  'en': it.en,
                  'note': '${it.roman} • DRAFT_NEEDS_REVIEW',
                },
              )
              .toList(),
          'tips': [
            'Existing Foundations units (ne_u1, ne_u2) are verified; A1–C1 expansion cards are tagged DRAFT_NEEDS_REVIEW.',
            'Help voice these words in the Train Voice tab!',
          ],
        },
        'vocabulary': unitVocabs,
        'lessons': unitLessons,
      });
    }

    rebuiltSections.add({
      'id': 'ne_sec_${code.toLowerCase()}',
      'code': code,
      'title': rawTitle,
      'subtitle': sIdx == 0
          ? 'Verified Nepali Foundations + full A1 expansion (draft entries marked for review)'
          : '$rawSub • Draft expansion awaiting native-speaker review',
      'color': color,
      'units': sectionUnits,
    });
  }

  // 3. Write updated bundled asset pack `assets/language_packs/ne_np_beginner_v1.json`
  existingPack['language_info'] = {
    ...(existingPack['language_info'] as Map<String, dynamic>),
    'version': '2.0.0',
  };
  existingPack['verification'] = {
    ...(existingPack['verification'] as Map<String, dynamic>),
    'status': 'verified',
    'draft_expansion_status': 'DRAFT_NEEDS_REVIEW',
    'draft_expansion_origin': 'community_draft',
    'sources': ['lilon_ne_beginner', 'lilon_ne_draft_expansion'],
    'attribution':
        'LILON Verified Beginner Nepali Foundations (ne_v1–ne_v16 untouched) + Full A1–C1 Draft Nepali Expansion (DRAFT_NEEDS_REVIEW / community_draft).',
  };
  existingPack['sections'] = rebuiltSections;

  final packRaw = '${const JsonEncoder.withIndent('  ').convert(existingPack)}\n';
  nePackFile.writeAsStringSync(packRaw);
  final packSha = sha256.convert(utf8.encode(packRaw)).toString();
  final packBytes = utf8.encode(packRaw).length;

  // 4. Write structured `language_packs/nepali/*.json` files
  final nowIso = DateTime.now().toUtc().toIso8601String();
  final neDir = '$root${sep}language_packs${sep}nepali';

  void writeJson(String fileName, Map<String, dynamic> data) {
    File('$neDir$sep$fileName').writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(data)}\n',
    );
  }

  writeJson('manifest.json', {
    'schema_version': 2,
    'language_id': 'ne',
    'language_name': 'Nepali',
    'native_name': 'नेपाली',
    'iso_code': 'ne',
    'dialect_id': 'ne-NP',
    'dialect_name': 'Standard Nepali (Kathmandu)',
    'playable_lessons': true,
    'verification_status': 'VERIFIED',
    'expansion_status': 'DRAFT_NEEDS_REVIEW',
    'expansion_origin': 'community_draft',
    'bundled_pack_asset': 'assets/language_packs/ne_np_beginner_v1.json',
    'pack_size_bytes': packBytes,
    'pack_sha256': packSha,
    'counts': {
      'sections': rebuiltSections.length,
      'units': rebuiltSections.fold<int>(0, (s, sec) => s + (sec['units'] as List).length),
      'vocabulary': flatVocab.length,
      'verified_vocabulary': 16,
      'draft_vocabulary': flatVocab.length - 16,
      'lessons': flatLessons.length,
      'exercises': flatExercises.length,
    },
    'capabilities': {
      'language_id': 'ne',
      'dialect': 'ne-NP',
      'text_lessons': true,
      'native_audio_available': false,
      'tts_supported': true,
      'asr_supported': true,
      'pronunciation_scoring': false,
    },
    'updated_at_utc': nowIso,
  });

  writeJson('vocabulary.json', {
    'language_id': 'ne',
    'dialect_id': 'ne-NP',
    'entries': flatVocab,
  });
  writeJson('lessons.json', {
    'language_id': 'ne',
    'dialect_id': 'ne-NP',
    'lessons': flatLessons,
  });
  writeJson('exercises.json', {
    'language_id': 'ne',
    'dialect_id': 'ne-NP',
    'exercises': flatExercises,
  });
  writeJson('grammar.json', {
    'language_id': 'ne',
    'dialect_id': 'ne-NP',
    'topics': flatGrammar,
  });
  writeJson('sources.json', {
    'language_id': 'ne',
    'dialect_id': 'ne-NP',
    'sources': [
      {
        'source_id': 'lilon_ne_beginner',
        'name': 'LILON Verified Beginner Nepali Foundations',
        'status': 'VERIFIED',
        'license': 'CC-BY-4.0',
        'notes': 'Original 16 verified Nepali Foundations entries & 4 lessons preserved untouched.',
      },
      {
        'source_id': 'lilon_ne_draft_expansion',
        'name': 'LILON Full A1–C1 Nepali Draft Expansion',
        'status': 'DRAFT_NEEDS_REVIEW',
        'origin': 'community_draft',
        'license': 'CC-BY-4.0',
        'notes':
            'Canonical A1–C1 skeleton expansion awaiting native-speaker review for honorifics (तँ / तिमी / तपाईं) and voice recordings.',
      },
    ],
  });
  writeJson('licenses.json', {
    'language_id': 'ne',
    'dialect_id': 'ne-NP',
    'licenses': [
      {
        'license_id': 'CC-BY-4.0',
        'spdx': 'CC-BY-4.0',
        'scope': 'Nepali curriculum text, translations, and voluntary community contributions (noncommercial GitHub-only distribution).',
      },
    ],
  });

  // 5. Recompute `language_packs/catalog.json` & `assets/community_catalog_snapshot.json`
  final catalogFile = File('$root${sep}language_packs${sep}catalog.json');
  final catalog = jsonDecode(catalogFile.readAsStringSync()) as Map<String, dynamic>;
  final pronRaw = File('$neDir${sep}pronunciations.json').readAsBytesSync();
  final pronSha = sha256.convert(pronRaw).toString();
  final vocabRaw = File('$neDir${sep}vocabulary.json').readAsBytesSync();
  final vocabSha = sha256.convert(vocabRaw).toString();

  for (final rawEntry in (catalog['languages'] as List<dynamic>)) {
    final entry = rawEntry as Map<String, dynamic>;
    if (entry['language_id'] == 'ne') {
      entry['latest_content_version'] = '2.0.0';
      entry['vocabulary_count'] = flatVocab.length;
      entry['lesson_count'] = flatLessons.length;
      entry['unit_count'] =
          rebuiltSections.fold<int>(0, (s, sec) => s + (sec['units'] as List).length);
      entry['expansion_status'] = 'DRAFT_NEEDS_REVIEW';
      final cs = (entry['checksums'] as Map<String, dynamic>? ?? <String, dynamic>{});
      cs['pack_sha256'] = packSha;
      cs['pack_size_bytes'] = packBytes;
      cs['vocabulary_json_sha256'] = vocabSha;
      cs['pronunciations_json_sha256'] = pronSha;
      entry['checksums'] = cs;
      entry['updated_at_utc'] = nowIso;
    }
  }
  catalog['catalog_version'] = (catalog['catalog_version'] as int? ?? 3) + 1;
  catalog['updated_at_utc'] = nowIso;

  final catRaw = '${const JsonEncoder.withIndent('  ').convert(catalog)}\n';
  catalogFile.writeAsStringSync(catRaw);
  File('$root${sep}assets${sep}community_catalog_snapshot.json').writeAsStringSync(catRaw);

  stdout.writeln(
    'Nepali (ne-NP) expanded cleanly: ${rebuiltSections.length} CEFR sections, '
    '${rebuiltSections.fold<int>(0, (s, sec) => s + (sec['units'] as List).length)} units '
    '(2 verified + 27 canonical A1-C1), ${flatLessons.length} lessons, '
    '${flatVocab.length} vocab (16 verified untouched + 270 DRAFT_NEEDS_REVIEW), '
    '${flatExercises.length} exercises, pack_sha256=$packSha',
  );
}
