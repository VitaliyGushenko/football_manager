const Map<String, String> squadRoleLabelsRu = {
  'prospect': 'Перспективный',
  'rotation': 'Ротация',
  'first_team': 'Основа',
  'key_player': 'Ключевой игрок',
};

/// Тип действия письма во «Входящих» для предложения по игроку.
const String transferOfferInboxAction = 'transferOffers';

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

class TransferInstallment {
  const TransferInstallment({
    required this.id,
    required this.playerId,
    required this.buyerClubId,
    required this.sellerClubId,
    required this.amountEur,
    required this.dueDate,
    this.sellOnBeneficiaryClubId,
    this.sellOnPercent = 0,
    this.loanFeeEur = 0,
  });

  final String id;
  final String playerId;
  final String buyerClubId;
  final String sellerClubId;
  final int amountEur;
  final String dueDate;
  final String? sellOnBeneficiaryClubId;
  final int sellOnPercent;
  final int loanFeeEur;

  factory TransferInstallment.fromJson(Map<String, dynamic> json) => TransferInstallment(
        id: json['id'] as String? ?? 'installment:0',
        playerId: json['playerId'] as String? ?? '',
        buyerClubId: json['buyerClubId'] as String? ?? '',
        sellerClubId: json['sellerClubId'] as String? ?? '',
        amountEur: (json['amountEur'] as num?)?.toInt() ?? 0,
        dueDate: json['dueDate'] as String? ?? '',
        sellOnBeneficiaryClubId: json['sellOnBeneficiaryClubId'] as String?,
        sellOnPercent: (json['sellOnPercent'] as num?)?.toInt() ?? 0,
        loanFeeEur: (json['loanFeeEur'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'playerId': playerId,
        'buyerClubId': buyerClubId,
        'sellerClubId': sellerClubId,
        'amountEur': amountEur,
        'dueDate': dueDate,
        if (sellOnBeneficiaryClubId != null) 'sellOnBeneficiaryClubId': sellOnBeneficiaryClubId,
        if (sellOnPercent > 0) 'sellOnPercent': sellOnPercent,
        if (loanFeeEur > 0) 'loanFeeEur': loanFeeEur,
      };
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
    this.installmentYears = 0,
    this.sellOnPercent = 0,
    this.signingBonusEur = 0,
    this.loanFeeEur = 0,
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

  /// Рассрочка: число платежей (0/1 — оплата сразу), селл-он в пользу
  /// продавца при следующей продаже (0–30%) и подписной бонус игроку.
  final int installmentYears;
  final int sellOnPercent;
  final int signingBonusEur;
  final int loanFeeEur;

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
        installmentYears: (json['installmentYears'] as num?)?.toInt() ?? 0,
        sellOnPercent: (json['sellOnPercent'] as num?)?.toInt() ?? 0,
        signingBonusEur: (json['signingBonusEur'] as num?)?.toInt() ?? 0,
        loanFeeEur: (json['loanFeeEur'] as num?)?.toInt() ?? 0,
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
        if (installmentYears > 0) 'installmentYears': installmentYears,
        if (sellOnPercent > 0) 'sellOnPercent': sellOnPercent,
        if (signingBonusEur > 0) 'signingBonusEur': signingBonusEur,
        if (loanFeeEur > 0) 'loanFeeEur': loanFeeEur,
      };
}

/// История попыток клуба ИИ купить/арендовать/обменять игрока пользователя.
/// Нужна, чтобы один и тот же клуб не повторял одинаковое предложение, а после
/// паузы мог улучшить условия и попробовать ещё раз (не более 3 раз за окно).
class TransferOfferAttempt {
  const TransferOfferAttempt({
    required this.id,
    required this.playerId,
    required this.clubId,
    required this.date,
    required this.feeEur,
    required this.isLoan,
    this.loanWageSharePct = 50,
    this.cashAdjustmentEur = 0,
    this.incomingPlayerId,
  });

  final String id;
  final String playerId;

  /// Клуб-покупатель (инициатор предложения).
  final String clubId;
  final String date;
  final int feeEur;
  final bool isLoan;
  final int loanWageSharePct;
  final int cashAdjustmentEur;
  final String? incomingPlayerId;

  bool get isSwap => incomingPlayerId != null;

  factory TransferOfferAttempt.fromJson(Map<String, dynamic> json) => TransferOfferAttempt(
        id: json['id'] as String? ?? 'offer:0',
        playerId: json['playerId'] as String? ?? '',
        clubId: json['clubId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        feeEur: (json['feeEur'] as num?)?.toInt() ?? 0,
        isLoan: json['isLoan'] as bool? ?? false,
        loanWageSharePct: (json['loanWageSharePct'] as num?)?.toInt() ?? 50,
        cashAdjustmentEur: (json['cashAdjustmentEur'] as num?)?.toInt() ?? 0,
        incomingPlayerId: json['incomingPlayerId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'playerId': playerId,
        'clubId': clubId,
        'date': date,
        'feeEur': feeEur,
        'isLoan': isLoan,
        if (loanWageSharePct != 50) 'loanWageSharePct': loanWageSharePct,
        if (cashAdjustmentEur != 0) 'cashAdjustmentEur': cashAdjustmentEur,
        if (incomingPlayerId != null) 'incomingPlayerId': incomingPlayerId,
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
    this.installmentYears = 0,
    this.sellOnPercent = 0,
    this.signingBonusEur = 0,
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
  final int installmentYears;
  final int sellOnPercent;
  final int signingBonusEur;

  bool get isSwap => incomingPlayerId != null;

  TransferOffer copyWith({
    int? feeEur,
    int? loanWageSharePct,
    int? cashAdjustmentEur,
  }) =>
      TransferOffer(
        id: id,
        playerId: playerId,
        fromClubId: fromClubId,
        toClubId: toClubId,
        feeEur: feeEur ?? this.feeEur,
        wageEur: wageEur,
        years: years,
        rolePromise: rolePromise,
        isLoan: isLoan,
        loanWageSharePct: loanWageSharePct ?? this.loanWageSharePct,
        createdDate: createdDate,
        expiresDate: expiresDate,
        incomingPlayerId: incomingPlayerId,
        cashAdjustmentEur: cashAdjustmentEur ?? this.cashAdjustmentEur,
        installmentYears: installmentYears,
        sellOnPercent: sellOnPercent,
        signingBonusEur: signingBonusEur,
      );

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
        installmentYears: (json['installmentYears'] as num?)?.toInt() ?? 0,
        sellOnPercent: (json['sellOnPercent'] as num?)?.toInt() ?? 0,
        signingBonusEur: (json['signingBonusEur'] as num?)?.toInt() ?? 0,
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
        if (installmentYears > 0) 'installmentYears': installmentYears,
        if (sellOnPercent > 0) 'sellOnPercent': sellOnPercent,
        if (signingBonusEur > 0) 'signingBonusEur': signingBonusEur,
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
    this.nextLoanWageSharePct,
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
  final int? nextLoanWageSharePct;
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
