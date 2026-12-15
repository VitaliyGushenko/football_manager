/// Предложение возглавить клуб от совета директоров другой команды.
class JobOffer {
  const JobOffer({
    required this.id,
    required this.clubId,
    required this.season,
    required this.message,
  });

  final String id;
  final String clubId;
  final String season;
  final String message;

  factory JobOffer.fromJson(Map<String, dynamic> json) => JobOffer(
        id: json['id'] as String? ?? '',
        clubId: json['clubId'] as String? ?? '',
        season: json['season'] as String? ?? '',
        message: json['message'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'clubId': clubId,
        'season': season,
        'message': message,
      };
}
