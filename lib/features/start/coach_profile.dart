import '../../l10n/arb_consts.dart';
class CoachNationality {
  const CoachNationality(this.nameRu, this.iso3);

  final String nameRu;
  final String iso3;
}

const List<CoachNationality> coachNationalities = [
  CoachNationality(ArbStrings.ui_561, 'RUS'),
  CoachNationality(ArbStrings.ui_102, 'GBR'),
  CoachNationality(ArbStrings.ui_103, 'ESP'),
  CoachNationality(ArbStrings.ui_104, 'DEU'),
  CoachNationality(ArbStrings.ui_105, 'FRA'),
  CoachNationality(ArbStrings.ui_106, 'ITA'),
  CoachNationality(ArbStrings.ui_562, 'BRA'),
  CoachNationality(ArbStrings.ui_563, 'ARG'),
  CoachNationality(ArbStrings.ui_107, 'PRT'),
  CoachNationality(ArbStrings.ui_108, 'NLD'),
  CoachNationality(ArbStrings.ui_109, 'BEL'),
  CoachNationality(ArbStrings.ui_564, 'HRV'),
  CoachNationality(ArbStrings.ui_565, 'SRB'),
  CoachNationality(ArbStrings.ui_110, 'TUR'),
  CoachNationality(ArbStrings.ui_566, 'USA'),
  CoachNationality(ArbStrings.ui_567, 'JPN'),
  CoachNationality(ArbStrings.ui_568, 'MAR'),
  CoachNationality(ArbStrings.ui_569, 'SEN'),
];

CoachNationality coachNationalityByName(String nameRu) {
  return coachNationalities.firstWhere(
    (item) => item.nameRu == nameRu,
    orElse: () => coachNationalities.first,
  );
}

class CoachProfile {
  const CoachProfile({
    required this.name,
    required this.nationalityName,
    required this.nationalityIso3,
    required this.age,
  });

  final String name;
  final String nationalityName;
  final String nationalityIso3;
  final int age;

  factory CoachProfile.fromJson(Map<String, dynamic> json) => CoachProfile(
        name: json['name'] as String? ?? ArbStrings.ui_570,
        nationalityName: json['nationalityName'] as String? ?? ArbStrings.ui_561,
        nationalityIso3: json['nationalityIso3'] as String? ?? 'RUS',
        age: (json['age'] as num?)?.toInt() ?? 35,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'nationalityName': nationalityName,
        'nationalityIso3': nationalityIso3,
        'age': age,
      };
}
