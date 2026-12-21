import 'formations.dart';

/// Тренерская стратегия клуба ИИ: кто руководит командой, насколько он силён,
/// в каком стиле и по какой схеме играет клуб. Меняется при тренерских
/// отставках и назначениях, сохраняется в CareerState.
class ClubStrategy {
  ClubStrategy({
    required this.managerName,
    required this.managerQuality,
    required this.style,
    required this.formation,
    this.seasonsAtClub = 0,
    this.appointedDate,
  });

  String managerName;
  int managerQuality;
  String style;
  String formation;
  int seasonsAtClub;

  /// ISO-дата последнего назначения (для новостей и вопросов прессы).
  String? appointedDate;

  ClubStrategy copy() => ClubStrategy(
        managerName: managerName,
        managerQuality: managerQuality,
        style: style,
        formation: formation,
        seasonsAtClub: seasonsAtClub,
        appointedDate: appointedDate,
      );

  factory ClubStrategy.fromJson(Map<String, dynamic> json) => ClubStrategy(
        managerName: json['managerName'] as String? ?? 'Главный тренер',
        managerQuality: ((json['managerQuality'] as num?)?.toInt() ?? 60).clamp(35, 95),
        style: _validStyle(json['style'] as String?),
        formation: formationSlots.containsKey(json['formation']) ? json['formation'] as String : '4-3-3',
        seasonsAtClub: maxInt(0, (json['seasonsAtClub'] as num?)?.toInt() ?? 0),
        appointedDate: json['appointedDate'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'managerName': managerName,
        'managerQuality': managerQuality,
        'style': style,
        'formation': formation,
        if (seasonsAtClub != 0) 'seasonsAtClub': seasonsAtClub,
        if (appointedDate != null && appointedDate!.isNotEmpty) 'appointedDate': appointedDate,
      };

  static String _validStyle(String? value) =>
      const {'balanced', 'possession', 'counter'}.contains(value) ? value! : 'balanced';

  static int maxInt(int a, int b) => a > b ? a : b;
}
