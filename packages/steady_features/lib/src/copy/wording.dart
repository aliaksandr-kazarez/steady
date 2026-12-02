/// Words and phrases analysis text must never contain: instructions,
/// judgements, treatment, diagnosis and food advice. Matched without case
/// at the start of a word, so "treat" also catches "treatment".
const forbiddenWording = <String>[
  // Instructions.
  'should', 'must', 'need to', 'needs to', 'have to', 'ought', 'try to',
  'try ', 'avoid', 'recommend', 'advise', 'consider', 'make sure',
  'remember to', 'eat ', 'eating', 'cut ', 'reduce', 'lower your',
  'limit your', 'walk ', 'take a', 'exercise',
  // Judgements.
  'bad', 'good', 'great', 'better', 'worse', 'worst', 'best', 'poor',
  'excellent', 'perfect', 'healthy', 'unhealthy', 'normal', 'abnormal',
  'ideal', 'too high', 'too low', 'too much', 'too many', 'fail', 'well done',
  'congrat', 'hardest', 'problem', 'concern', 'worr', 'alarm',
  // Risk and urgency.
  'danger', 'risk', 'warning', 'urgent', 'emergency', 'safe', 'unsafe',
  'harm',
  // Treatment and diagnosis.
  'dose', 'dosing', 'dosage', 'insulin', 'medication', 'medicine', 'drug',
  'treat', 'cure', 'prevent', 'therapy', 'diagnos', 'prediabet', 'diabetic',
  'hypogly', 'hypergly', 'disease', 'condition', 'symptom', 'a1c',
  // Condition names: Steady is a lifestyle app (see CONTRIBUTING.md).
  'diabetes', 'type 1', 'type 2', 'patient',
  // Food advice.
  'carb', 'sugar', 'diet', 'calorie', 'fasting', 'because of', 'caused by',
  'lowers', 'raises',
];

/// Phrases that contain a forbidden word but are part of a required
/// disclaimer or citation. They are removed before scanning.
const allowedWording = <String>['It is not medical advice'];

/// The entries of [forbiddenWording] found in [text], empty when clean.
List<String> findForbiddenWording(String text) {
  var cleaned = text;
  for (final ok in allowedWording) {
    cleaned = cleaned.replaceAll(ok, '');
  }
  cleaned = cleaned.toLowerCase();
  return [
    for (final word in forbiddenWording)
      if (RegExp('\\b${RegExp.escape(word)}').hasMatch(cleaned)) word,
  ];
}
