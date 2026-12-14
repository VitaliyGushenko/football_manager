class CoachNationality {
  const CoachNationality(this.nameRu, this.iso3);

  final String nameRu;
  final String iso3;
}

const List<CoachNationality> coachNationalities = [
  CoachNationality('Россия', 'RUS'),
  CoachNationality('Англия', 'GBR'),
  CoachNationality('Испания', 'ESP'),
  CoachNationality('Германия', 'DEU'),
  CoachNationality('Франция', 'FRA'),
  CoachNationality('Италия', 'ITA'),
  CoachNationality('Бразилия', 'BRA'),
  CoachNationality('Аргентина', 'ARG'),
  CoachNationality('Португалия', 'PRT'),
  CoachNationality('Нидерланды', 'NLD'),
  CoachNationality('Бельгия', 'BEL'),
  CoachNationality('Хорватия', 'HRV'),
  CoachNationality('Сербия', 'SRB'),
  CoachNationality('Турция', 'TUR'),
  CoachNationality('США', 'USA'),
  CoachNationality('Япония', 'JPN'),
  CoachNationality('Марокко', 'MAR'),
  CoachNationality('Сенегал', 'SEN'),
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
        name: json['name'] as String? ?? 'Тренер',
        nationalityName: json['nationalityName'] as String? ?? 'Россия',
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
