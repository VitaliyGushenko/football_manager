import 'attribute_defs.dart';
import 'nationality.dart';

class Player {
  Player({
    required this.id,
    required this.name,
    required this.shortName,
    required this.nationality,
    required this.age,
    required this.dateOfBirth,
    required this.heightCm,
    required this.weightKg,
    required this.preferredFoot,
    required this.positions,
    required this.primaryPosition,
    required this.overall,
    required this.potential,
    required this.attributes,
    required this.goalkeeping,
    required this.marketValueEur,
    required this.weeklyWageEur,
    required this.contractUntil,
    required this.morale,
    required this.fitness,
    required this.form,
    required this.isGenerated,
    required this.isLoanedIn,
    required this.squadNumber,
    required this.clubId,
    required this.sourceId,
  });

  final String id;
  final String? sourceId;
  final String name;
  final String shortName;
  final Nationality nationality;
  int age;
  final String? dateOfBirth;
  final int heightCm;
  final int weightKg;
  final String preferredFoot;
  final List<String> positions;
  final String primaryPosition;
  int overall;
  int potential;
  Map<String, int> attributes;
  Map<String, int> goalkeeping;
  final int marketValueEur;
  final int weeklyWageEur;
  final String contractUntil;
  final double morale;
  final double fitness;
  final double form;
  final bool isGenerated;
  final bool isLoanedIn;
  final int? squadNumber;
  final String? clubId;

  bool get isGoalkeeper => primaryPosition == 'GK';

  String get positionGroup {
    if (primaryPosition == 'GK') return 'GK';
    if (const {'CB', 'LB', 'RB'}.contains(primaryPosition)) return 'DEF';
    if (const {'DM', 'CM', 'AM'}.contains(primaryPosition)) return 'MID';
    return 'FWD';
  }

  List<AttributeDef> get displayAttributes => [
        ...outfieldAttributeDefs,
        if (isGoalkeeper) ...goalkeeperAttributeDefs,
      ];

  int? attributeValue(String key) => attributes[key] ?? goalkeeping[key];

  DateTime? get contractUntilDate => DateTime.tryParse(contractUntil);

  /// Глубокая копия для клонирования датасета под конкретную карьеру.
  Player copy() => Player(
        id: id,
        sourceId: sourceId,
        name: name,
        shortName: shortName,
        nationality: nationality,
        age: age,
        dateOfBirth: dateOfBirth,
        heightCm: heightCm,
        weightKg: weightKg,
        preferredFoot: preferredFoot,
        positions: List<String>.of(positions),
        primaryPosition: primaryPosition,
        overall: overall,
        potential: potential,
        attributes: Map<String, int>.of(attributes),
        goalkeeping: Map<String, int>.of(goalkeeping),
        marketValueEur: marketValueEur,
        weeklyWageEur: weeklyWageEur,
        contractUntil: contractUntil,
        morale: morale,
        fitness: fitness,
        form: form,
        isGenerated: isGenerated,
        isLoanedIn: isLoanedIn,
        squadNumber: squadNumber,
        clubId: clubId,
      );

  factory Player.fromJson(Map<String, dynamic> json) {
    return Player(
      id: json['id'] as String,
      sourceId: json['sourceId']?.toString(),
      name: json['name'] as String? ?? '',
      shortName: json['shortName'] as String? ?? json['name'] as String? ?? '',
      nationality: Nationality.fromJson(
        (json['nationality'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      age: (json['age'] as num?)?.toInt() ?? 0,
      dateOfBirth: json['dateOfBirth'] as String?,
      heightCm: (json['heightCm'] as num?)?.toInt() ?? 0,
      weightKg: (json['weightKg'] as num?)?.toInt() ?? 0,
      preferredFoot: json['preferredFoot'] as String? ?? 'right',
      positions: ((json['positions'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      primaryPosition: json['primaryPosition'] as String? ?? 'CM',
      overall: (json['overall'] as num?)?.toInt() ?? 0,
      potential: (json['potential'] as num?)?.toInt() ?? 0,
      attributes: _intMap(json['attributes']),
      goalkeeping: _intMap(json['goalkeeping']),
      marketValueEur: (json['marketValueEur'] as num?)?.toInt() ?? 0,
      weeklyWageEur: (json['weeklyWageEur'] as num?)?.toInt() ?? 0,
      contractUntil: json['contractUntil'] as String? ?? '',
      morale: (json['morale'] as num?)?.toDouble() ?? 65,
      fitness: (json['fitness'] as num?)?.toDouble() ?? 100,
      form: (json['form'] as num?)?.toDouble() ?? 0,
      isGenerated: json['isGenerated'] as bool? ?? false,
      isLoanedIn: json['isLoanedIn'] as bool? ?? false,
      squadNumber: (json['squadNumber'] as num?)?.toInt(),
      clubId: json['clubId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourceId': sourceId,
        'name': name,
        'shortName': shortName,
        'nationality': nationality.toJson(),
        'age': age,
        'dateOfBirth': dateOfBirth,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'preferredFoot': preferredFoot,
        'positions': positions,
        'primaryPosition': primaryPosition,
        'overall': overall,
        'potential': potential,
        'attributes': attributes,
        'goalkeeping': isGoalkeeper ? goalkeeping : <String, int>{},
        'marketValueEur': marketValueEur,
        'weeklyWageEur': weeklyWageEur,
        'contractUntil': contractUntil,
        'morale': morale,
        'fitness': fitness,
        'form': form,
        'isGenerated': isGenerated,
        'isLoanedIn': isLoanedIn,
        'squadNumber': squadNumber,
        'clubId': clubId,
      };

  static Map<String, int> _intMap(dynamic raw) {
    if (raw is! Map) return <String, int>{};
    final result = <String, int>{};
    raw.forEach((key, value) {
      if (value is num) {
        result[key.toString()] = value.toInt();
      }
    });
    return result;
  }
}
