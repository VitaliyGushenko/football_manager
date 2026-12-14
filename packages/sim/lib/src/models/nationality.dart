class Nationality {
  const Nationality({
    required this.name,
    required this.nameRu,
    required this.iso3,
  });

  final String name;
  final String nameRu;
  final String iso3;

  String? get flagAsset => iso3.isEmpty ? null : 'assets/flags/$iso3.png';

  factory Nationality.fromJson(Map<String, dynamic> json) {
    final name = json['name'] as String? ?? '';
    return Nationality(
      name: name,
      nameRu: json['nameRu'] as String? ?? name,
      iso3: json['iso3'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'nameRu': nameRu,
        'iso3': iso3,
      };
}
