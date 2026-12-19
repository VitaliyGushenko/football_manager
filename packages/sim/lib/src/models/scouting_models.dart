/// Отчёт скаута по игроку: диапазоны рейтинга и потенциала скрывают точные
/// значения, а бюджет миссии определяет точность отчёта.
class ScoutRecommendation {
  const ScoutRecommendation({
    required this.playerId,
    required this.slot,
    required this.askingPriceEur,
    required this.wageDemandEur,
    required this.estimatedMin,
    required this.estimatedMax,
    required this.reason,
    this.potentialMin,
    this.potentialMax,
  });

  final String playerId;
  final String slot;
  final int askingPriceEur;
  final int wageDemandEur;

  /// Примерный диапазон текущего рейтинга игрока по оценке скаута.
  final int estimatedMin;
  final int estimatedMax;

  /// Примерный диапазон потенциала (может быть скрыт/приблизителен).
  final int? potentialMin;
  final int? potentialMax;

  final String reason;

  factory ScoutRecommendation.fromJson(Map<String, dynamic> json) => ScoutRecommendation(
        playerId: json['playerId'] as String? ?? '',
        slot: json['slot'] as String? ?? '',
        askingPriceEur: (json['askingPriceEur'] as num?)?.toInt() ?? 0,
        wageDemandEur: (json['wageDemandEur'] as num?)?.toInt() ?? 0,
        estimatedMin: (json['estimatedMin'] as num?)?.toInt() ?? 40,
        estimatedMax: (json['estimatedMax'] as num?)?.toInt() ?? 99,
        potentialMin: (json['potentialMin'] as num?)?.toInt(),
        potentialMax: (json['potentialMax'] as num?)?.toInt(),
        reason: json['reason'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'playerId': playerId,
        'slot': slot,
        'askingPriceEur': askingPriceEur,
        'wageDemandEur': wageDemandEur,
        'estimatedMin': estimatedMin,
        'estimatedMax': estimatedMax,
        if (potentialMin != null) 'potentialMin': potentialMin,
        if (potentialMax != null) 'potentialMax': potentialMax,
        'reason': reason,
      };
}

/// Скаутинговое задание: длится несколько дней, стоит денег и завершается
/// отчётом с приблизительными оценками.
class ScoutingMission {
  ScoutingMission({
    required this.id,
    required this.slot,
    required this.budgetEur,
    required this.startDate,
    required this.readyDate,
    this.status = active,
    List<ScoutRecommendation>? reports,
  }) : reports = reports ?? <ScoutRecommendation>[];

  static const String active = 'active';
  static const String completed = 'completed';

  final String id;
  final String slot;
  final int budgetEur;
  final String startDate;
  final String readyDate;
  String status;
  final List<ScoutRecommendation> reports;

  bool get isActive => status == active;
  bool get isCompleted => status == completed;

  int daysLeft(DateTime now) {
    final ready = DateTime.tryParse(readyDate);
    if (ready == null) return 0;
    final today = DateTime(now.year, now.month, now.day);
    final diff = ready.difference(today).inDays;
    return diff < 0 ? 0 : diff;
  }

  factory ScoutingMission.fromJson(Map<String, dynamic> json) => ScoutingMission(
        id: json['id'] as String? ?? '',
        slot: json['slot'] as String? ?? '',
        budgetEur: (json['budgetEur'] as num?)?.toInt() ?? 0,
        startDate: json['startDate'] as String? ?? '',
        readyDate: json['readyDate'] as String? ?? '',
        status: json['status'] as String? ?? active,
        reports: [
          for (final raw in (json['reports'] as List?) ?? const [])
            if (raw is Map) ScoutRecommendation.fromJson(raw.cast<String, dynamic>()),
        ],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'slot': slot,
        'budgetEur': budgetEur,
        'startDate': startDate,
        'readyDate': readyDate,
        'status': status,
        if (reports.isNotEmpty) 'reports': reports.map((r) => r.toJson()).toList(growable: false),
      };
}

class ScoutingMissionResult {
  const ScoutingMissionResult({required this.success, required this.message, this.mission});

  final bool success;
  final String message;
  final ScoutingMission? mission;
}
