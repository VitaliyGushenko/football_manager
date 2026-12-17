/// Сыгранность пары игроков: сколько минут они провели вместе на поле.
class PairCohesion {
  PairCohesion({
    required this.clubId,
    this.sharedMinutes = 0,
    this.sharedMatches = 0,
  });

  final String clubId;
  int sharedMinutes;
  int sharedMatches;

  Map<String, dynamic> toJson() => {
        'c': clubId,
        'm': sharedMinutes,
        if (sharedMatches != 0) 'g': sharedMatches,
      };

  factory PairCohesion.fromJson(Map<String, dynamic> json) => PairCohesion(
        clubId: json['c'] as String? ?? json['clubId'] as String? ?? '',
        sharedMinutes: (json['m'] as num?)?.toInt() ?? (json['sharedMinutes'] as num?)?.toInt() ?? 0,
        sharedMatches: (json['g'] as num?)?.toInt() ?? (json['sharedMatches'] as num?)?.toInt() ?? 0,
      );
}
