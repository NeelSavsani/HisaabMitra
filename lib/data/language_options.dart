class LanguageOption {
  const LanguageOption({required this.fullName, required this.shortName});

  final String fullName;
  final String shortName;

  String get searchableText => '$fullName $shortName'.toLowerCase();
}

const languageOptions = <LanguageOption>[
  LanguageOption(fullName: 'English', shortName: 'en'),
  LanguageOption(fullName: 'Hindi', shortName: 'hi'),
  LanguageOption(fullName: 'Gujarati', shortName: 'gu'),
  LanguageOption(fullName: 'Bengali', shortName: 'bn'),
  LanguageOption(fullName: 'Marathi', shortName: 'mr'),
  LanguageOption(fullName: 'Tamil', shortName: 'ta'),
  LanguageOption(fullName: 'Telugu', shortName: 'te'),
  LanguageOption(fullName: 'Kannada', shortName: 'kn'),
  LanguageOption(fullName: 'Malayalam', shortName: 'ml'),
  LanguageOption(fullName: 'Punjabi', shortName: 'pa'),
  LanguageOption(fullName: 'Urdu', shortName: 'ur'),
  LanguageOption(fullName: 'Odia', shortName: 'or'),
  LanguageOption(fullName: 'Assamese', shortName: 'as'),
  LanguageOption(fullName: 'Sanskrit', shortName: 'sa'),
  LanguageOption(fullName: 'Nepali', shortName: 'ne'),
  LanguageOption(fullName: 'Sinhala', shortName: 'si'),
  LanguageOption(fullName: 'Spanish', shortName: 'es'),
  LanguageOption(fullName: 'French', shortName: 'fr'),
  LanguageOption(fullName: 'German', shortName: 'de'),
  LanguageOption(fullName: 'Chinese (Mandarin)', shortName: 'zh'),
  LanguageOption(fullName: 'Japanese', shortName: 'ja'),
  LanguageOption(fullName: 'Korean', shortName: 'ko'),
  LanguageOption(fullName: 'Arabic', shortName: 'ar'),
  LanguageOption(fullName: 'Russian', shortName: 'ru'),
  LanguageOption(fullName: 'Portuguese', shortName: 'pt'),
  LanguageOption(fullName: 'Italian', shortName: 'it'),
  LanguageOption(fullName: 'Dutch', shortName: 'nl'),
  LanguageOption(fullName: 'Turkish', shortName: 'tr'),
  LanguageOption(fullName: 'Vietnamese', shortName: 'vi'),
  LanguageOption(fullName: 'Thai', shortName: 'th'),
  LanguageOption(fullName: 'Indonesian', shortName: 'id'),
  LanguageOption(fullName: 'Malay', shortName: 'ms'),
  LanguageOption(fullName: 'Persian (Farsi)', shortName: 'fa'),
  LanguageOption(fullName: 'Polish', shortName: 'pl'),
  LanguageOption(fullName: 'Ukrainian', shortName: 'uk'),
  LanguageOption(fullName: 'Swedish', shortName: 'sv'),
  LanguageOption(fullName: 'Norwegian', shortName: 'no'),
  LanguageOption(fullName: 'Danish', shortName: 'da'),
  LanguageOption(fullName: 'Finnish', shortName: 'fi'),
  LanguageOption(fullName: 'Greek', shortName: 'el'),
  LanguageOption(fullName: 'Hebrew', shortName: 'he'),
  LanguageOption(fullName: 'Swahili', shortName: 'sw'),
];
