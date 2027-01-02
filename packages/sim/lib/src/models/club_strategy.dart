import 'formations.dart';
import 'hash.dart';

/// Тренерская стратегия клуба ИИ: кто руководит командой, насколько он силён,
/// в каком стиле и по какой схеме играет клуб, а также его характер, репутация
/// и давление. Меняется при тренерских отставках и назначениях, сохраняется
/// в CareerState.
class ClubStrategy {
  ClubStrategy({
    required this.managerName,
    required this.managerQuality,
    required this.style,
    required this.formation,
    this.seasonsAtClub = 0,
    this.appointedDate,
    String? persona,
    this.reputation = 55,
    this.pressure = 15,
    this.trophies = 0,
  }) : persona = persona ?? personaOf('', managerName);

  /// Персоналии тренеров: как они ведут себя в медиа и в кризисах.
  static const List<String> personas = ['pragmatist', 'idealist', 'firefighter', 'showman', 'academic'];

  static String personaOf(String clubId, String managerName) {
    final index = stableHash('manager_persona|$clubId|$managerName') % personas.length;
    return personas[index < 0 ? index + personas.length : index];
  }

  static String personaLabel(String persona) => switch (persona) {
        'idealist' => 'Идеалист',
        'firefighter' => 'Пожарный',
        'showman' => 'Шоумен',
        'academic' => 'Академик',
        _ => 'Прагматик',
      };

  String get personaLabelRu => personaLabel(persona);

  String managerName;

  /// Скрытый рейтинг тренера (35..95).
  int managerQuality;
  String style;
  String formation;
  int seasonsAtClub;

  /// ISO-дата последнего назначения (для новостей и вопросов прессы).
  String? appointedDate;

  /// Характер тренера (см. [personas]).
  String persona;

  /// Репутация в медиа (0..100).
  int reputation;

  /// Давление после серии неудач (0..100).
  int pressure;

  /// Трофеи за карьеру в этом клубе (для новостей).
  int trophies;

  ClubStrategy copy() => ClubStrategy(
        managerName: managerName,
        managerQuality: managerQuality,
        style: style,
        formation: formation,
        seasonsAtClub: seasonsAtClub,
        appointedDate: appointedDate,
        persona: persona,
        reputation: reputation,
        pressure: pressure,
        trophies: trophies,
      );

  factory ClubStrategy.fromJson(Map<String, dynamic> json) {
    final name = json['managerName'] as String? ?? 'Главный тренер';
    return ClubStrategy(
      managerName: name,
      managerQuality: ((json['managerQuality'] as num?)?.toInt() ?? 60).clamp(35, 95),
      style: _validStyle(json['style'] as String?),
      formation: formationSlots.containsKey(json['formation']) ? json['formation'] as String : '4-3-3',
      seasonsAtClub: maxInt(0, (json['seasonsAtClub'] as num?)?.toInt() ?? 0),
      appointedDate: json['appointedDate'] as String?,
      persona: _validPersona(json['persona'] as String?, name),
      reputation: ((json['reputation'] as num?)?.toInt() ?? 55).clamp(0, 100),
      pressure: ((json['pressure'] as num?)?.toInt() ?? 15).clamp(0, 100),
      trophies: maxInt(0, (json['trophies'] as num?)?.toInt() ?? 0),
    );
  }

  Map<String, dynamic> toJson() => {
        'managerName': managerName,
        'managerQuality': managerQuality,
        'style': style,
        'formation': formation,
        if (seasonsAtClub != 0) 'seasonsAtClub': seasonsAtClub,
        if (appointedDate != null) 'appointedDate': appointedDate,
        'persona': persona,
        'reputation': reputation,
        'pressure': pressure,
        if (trophies != 0) 'trophies': trophies,
      };

  static String _validStyle(String? value) =>
      const {'balanced', 'possession', 'counter'}.contains(value) ? value! : 'balanced';

  static String _validPersona(String? value, String managerName) =>
      personas.contains(value) ? value! : personaOf('', managerName);

  static int maxInt(int a, int b) => a > b ? a : b;
}
