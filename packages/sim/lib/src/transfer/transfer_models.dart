const Map<String, String> squadRoleLabelsRu = {
  'prospect': 'Перспективный',
  'rotation': 'Ротация',
  'first_team': 'Основа',
  'key_player': 'Ключевой игрок',
};

class TransferInterest {
  const TransferInterest({
    required this.score,
    required this.level,
    required this.headline,
    required this.reasons,
  });

  /// Оценка желания перейти: 0 — категорически против, 100 — очень хочет.
  final int score;

  /// `want` | `doubt` | `refuse`
  final String level;
  final String headline;
  final List<String> reasons;

  bool get wantsMove => level == 'want';
  bool get refuses => level == 'refuse';
}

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
    this.swapPlayerId,
    this.dealId,
  });

  final String id;
  final String date;
  final String playerId;
  final String? fromClubId;
  final String toClubId;

  /// Для обычного трансфера — сумма сделки. Для обмена — денежная доплата:
  /// положительная означает платёж от [toClubId] к [fromClubId],
  /// отрицательная — от [fromClubId] к [toClubId].
  final int feeEur;
  final int wageEur;
  final int years;
  final bool isLoan;
  final int loanWageSharePct;

  /// Второй игрок в обмене и общий идентификатор сделки.
  final String? swapPlayerId;
  final String? dealId;

  bool get isSwap => swapPlayerId != null;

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
        swapPlayerId: json['swapPlayerId'] as String?,
        dealId: json['dealId'] as String?,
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
        if (swapPlayerId != null) 'swapPlayerId': swapPlayerId,
        if (dealId != null) 'dealId': dealId,
      };
}

/// Предложение клуба ИИ по игроку пользователя (продажа, аренда или обмен).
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
    this.incomingPlayerId,
    this.cashAdjustmentEur = 0,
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

  /// Обмен: игрок из клуба ИИ, который предлагается пользователю.
  final String? incomingPlayerId;

  /// Обмен: доплата со стороны ИИ пользователю (положительная — ИИ платит,
  /// отрицательная — пользователь доплачивает ИИ).
  final int cashAdjustmentEur;

  bool get isSwap => incomingPlayerId != null;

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
        incomingPlayerId: json['incomingPlayerId'] as String?,
        cashAdjustmentEur: (json['cashAdjustmentEur'] as num?)?.toInt() ?? 0,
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
        if (incomingPlayerId != null) 'incomingPlayerId': incomingPlayerId,
        if (cashAdjustmentEur != 0) 'cashAdjustmentEur': cashAdjustmentEur,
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
    this.nextCashAdjustmentEur,
    this.record,
  });

  final bool accepted;
  final bool countered;
  final String message;
  final int? askingPriceEur;
  final int? demandWageEur;
  final int? nextFeeEur;
  final int? nextWageEur;
  final int? nextCashAdjustmentEur;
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
