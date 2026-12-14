const Map<String, String> squadRoleLabelsRu = {
  'prospect': 'Перспективный',
  'rotation': 'Ротация',
  'first_team': 'Основа',
  'key_player': 'Ключевой игрок',
};

class TransferRecord {
  const TransferRecord({
    required this.id,
    required this.date,
    required this.playerId,
    required this.fromClubId,
    required this.toClubId,
    required this.feeEur,
    required this.wageEur,
    required this.years,
    required this.isLoan,
    this.loanWageSharePct = 50,
  });

  final String id;
  final String date;
  final String playerId;
  final String? fromClubId;
  final String toClubId;
  final int feeEur;
  final int wageEur;
  final int years;
  final bool isLoan;
  final int loanWageSharePct;

  factory TransferRecord.fromJson(Map<String, dynamic> json) => TransferRecord(
        id: json['id'] as String? ?? 'transfer:0',
        date: json['date'] as String? ?? '',
        playerId: json['playerId'] as String? ?? '',
        fromClubId: json['fromClubId'] as String?,
        toClubId: json['toClubId'] as String? ?? '',
        feeEur: (json['feeEur'] as num?)?.toInt() ?? 0,
        wageEur: (json['wageEur'] as num?)?.toInt() ?? 0,
        years: (json['years'] as num?)?.toInt() ?? 0,
        isLoan: json['isLoan'] as bool? ?? false,
        loanWageSharePct: (json['loanWageSharePct'] as num?)?.toInt() ?? 50,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'playerId': playerId,
        'fromClubId': fromClubId,
        'toClubId': toClubId,
        'feeEur': feeEur,
        'wageEur': wageEur,
        'years': years,
        'isLoan': isLoan,
        'loanWageSharePct': loanWageSharePct,
      };
}

/// Предложение клуба ИИ по игроку пользователя (продажа или аренда).
class TransferOffer {
  const TransferOffer({
    required this.id,
    required this.playerId,
    required this.fromClubId,
    required this.toClubId,
    required this.feeEur,
    required this.wageEur,
    required this.years,
    required this.rolePromise,
    required this.isLoan,
    required this.loanWageSharePct,
    required this.createdDate,
    required this.expiresDate,
  });

  final String id;
  final String playerId;
  final String fromClubId;
  final String toClubId;
  final int feeEur;
  final int wageEur;
  final int years;
  final String rolePromise;
  final bool isLoan;
  final int loanWageSharePct;
  final String createdDate;
  final String expiresDate;

  factory TransferOffer.fromJson(Map<String, dynamic> json) => TransferOffer(
        id: json['id'] as String? ?? 'offer:0',
        playerId: json['playerId'] as String? ?? '',
        fromClubId: json['fromClubId'] as String? ?? '',
        toClubId: json['toClubId'] as String? ?? '',
        feeEur: (json['feeEur'] as num?)?.toInt() ?? 0,
        wageEur: (json['wageEur'] as num?)?.toInt() ?? 0,
        years: (json['years'] as num?)?.toInt() ?? 0,
        rolePromise: json['rolePromise'] as String? ?? 'rotation',
        isLoan: json['isLoan'] as bool? ?? false,
        loanWageSharePct: (json['loanWageSharePct'] as num?)?.toInt() ?? 50,
        createdDate: json['createdDate'] as String? ?? '',
        expiresDate: json['expiresDate'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'playerId': playerId,
        'fromClubId': fromClubId,
        'toClubId': toClubId,
        'feeEur': feeEur,
        'wageEur': wageEur,
        'years': years,
        'rolePromise': rolePromise,
        'isLoan': isLoan,
        'loanWageSharePct': loanWageSharePct,
        'createdDate': createdDate,
        'expiresDate': expiresDate,
      };
}

class TransferNegotiationResult {
  const TransferNegotiationResult({
    required this.accepted,
    required this.message,
    this.countered = false,
    this.askingPriceEur,
    this.demandWageEur,
    this.nextFeeEur,
    this.nextWageEur,
    this.record,
  });

  final bool accepted;
  final bool countered;
  final String message;
  final int? askingPriceEur;
  final int? demandWageEur;
  final int? nextFeeEur;
  final int? nextWageEur;
  final TransferRecord? record;
}

class TransferActionResult {
  const TransferActionResult({
    required this.success,
    required this.message,
    this.record,
  });

  final bool success;
  final String message;
  final TransferRecord? record;
}
