import '../contract/player_talks.dart' show PlayerTalks, formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';

/// Информация об истекающем контракте игрока.
class ContractExpiryInfo {
  const ContractExpiryInfo({
    required this.playerId,
    required this.name,
    required this.contractUntil,
    required this.monthsLeft,
    required this.isLoan,
  });

  final String playerId;
  final String name;
  final String contractUntil;
  final int monthsLeft;
  final bool isLoan;
}

/// Статусы и ежемесячные напоминания по истекающим контрактам.
class ContractEngine {
  const ContractEngine._();

  /// За сколько месяцев до конца контракта игрок считается истекающим.
  static const int expiringWindowMonths = 12;

  static const String reminderPrefix = 'Помощник: истекают контракты';
  static const String playerRenewalPrefix = 'Игрок готов продлить контракт';

  /// Число полных месяцев до окончания контракта (может быть отрицательным).
  static int? monthsLeft(DateTime now, String contractUntil) {
    if (contractUntil.trim().isEmpty) return null;
    final end = DateTime.tryParse(contractUntil);
    if (end == null) return null;
    var months = (end.year - now.year) * 12 + (end.month - now.month);
    if (end.day < now.day) months -= 1;
    return months;
  }

  static bool isExpiring(
    DateTime now,
    String contractUntil, {
    int withinMonths = expiringWindowMonths,
  }) {
    final left = monthsLeft(now, contractUntil);
    return left != null && left >= 0 && left <= withinMonths;
  }

  static String formatDateRu(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year}';
  }

  /// Короткая подпись статуса контракта для интерфейса.
  static String statusLabel(DateTime now, String contractUntil, {int? months}) {
    final left = months ?? monthsLeft(now, contractUntil);
    if (left == null) return '—';
    if (left < 0) return 'контракт истёк';
    if (left == 0) return 'истекает в этом месяце';
    if (left == 1) return 'истекает через месяц';
    return 'истекает через $left мес.';
  }

  /// Все игроки клуба с истекающими контрактами (сначала самые срочные).
  static List<ContractExpiryInfo> expiringContracts(
    GameData data,
    CareerState state, {
    String? clubId,
    DateTime? onDate,
    int withinMonths = expiringWindowMonths,
  }) {
    final targetClub = clubId ?? state.clubId;
    if (targetClub.isEmpty) return const [];
    final now = onDate ?? state.date;
    final result = <ContractExpiryInfo>[];
    for (final entry in state.players.entries) {
      final ps = entry.value;
      if (ps.clubId != targetClub) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      final left = monthsLeft(now, ps.contractUntil);
      if (left == null || left < 0 || left > withinMonths) continue;
      result.add(
        ContractExpiryInfo(
          playerId: player.id,
          name: player.shortName,
          contractUntil: ps.contractUntil,
          monthsLeft: left,
          isLoan: ps.loanParentClubId != null,
        ),
      );
    }
    result.sort((a, b) {
      final byMonths = a.monthsLeft.compareTo(b.monthsLeft);
      if (byMonths != 0) return byMonths;
      return a.name.compareTo(b.name);
    });
    return result;
  }

  /// Раз в месяц отправляет одно напоминание помощника по истекающим
  /// контрактам клуба пользователя. Возвращает количество созданных писем.
  static int monthlyReminder(
    GameData data,
    CareerState state,
    DateTime date,
  ) {
    if (state.clubId.isEmpty) return 0;
    final items = expiringContracts(data, state, onDate: date);
    if (items.isEmpty) return 0;
    final monthKey = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    final already = state.inbox.any(
      (message) =>
          message.title.startsWith(reminderPrefix) &&
          message.date.startsWith(monthKey),
    );
    if (already) return 0;

    final shown = items.take(6).toList(growable: false);
    final lines = <String>[
      for (final item in shown)
        '• ${item.name} — до ${formatDateRu(item.contractUntil)} '
            '(${statusLabel(date, item.contractUntil, months: item.monthsLeft)})',
      if (items.length > shown.length) '• и ещё ${items.length - shown.length} игрок(ов)',
    ];
    final body = 'Помощник напоминает: у ${items.length} игрок(ов) вашего клуба истекают контракты.\n'
        '${lines.join('\n')}\n'
        'Откройте раздел «Состав», чтобы продлить контракты до окончания сезона.';
    state.addInboxMessage(
      category: 'contract',
      title: '$reminderPrefix (${items.length})',
      body: body,
      requiresAction: true,
      actionType: 'squad',
      relatedIds: [for (final item in items) item.playerId],
      date: date,
    );
    return 1;
  }

  /// Игроки, довольные клубом, сами инициируют продление истекающего
  /// контракта: приходит письмо с запросом, а тренер открывает переговоры
  /// в карточке игрока. Не больше двух инициатив в месяц.
  static int monthlyPlayerRenewalRequests(
    GameData data,
    CareerState state,
    DateTime date,
  ) {
    if (state.clubId.isEmpty) return 0;
    final clubState = state.clubState(state.clubId);
    final items = expiringContracts(data, state, onDate: date)
        .where((item) => !item.isLoan)
        .toList();
    if (items.isEmpty) return 0;
    final seasonStart = date.month >= 7
        ? DateTime(date.year, 7, 1)
        : DateTime(date.year - 1, 7, 1);
    final seasonStartIso = isoDate(seasonStart);
    final candidates = <ContractExpiryInfo>[];
    for (final item in items) {
      final player = data.playerById(item.playerId);
      final ps = state.playerState(item.playerId);
      if (player == null || ps == null) continue;
      if (player.age >= 36) continue;
      if (ps.morale < 65) continue;
      final playedEnough = ps.appearances >= 1 ||
          clubState == null ||
          clubState.matchesPlayed < 6;
      if (!playedEnough) continue;
      final alreadyAsked = state.inbox.any(
        (message) =>
            message.title.startsWith(playerRenewalPrefix) &&
            message.targetId == item.playerId &&
            message.date.compareTo(seasonStartIso) >= 0,
      );
      if (alreadyAsked) continue;
      candidates.add(item);
    }
    if (candidates.isEmpty) return 0;
    // Сначала самые сильные и лояльные игроки, но не более двух писем в месяц.
    candidates.sort((a, b) {
      final pa = data.playerById(a.playerId);
      final pb = data.playerById(b.playerId);
      return (pb?.overall ?? 0).compareTo(pa?.overall ?? 0);
    });
    var created = 0;
    for (final item in candidates.take(2)) {
      final player = data.playerById(item.playerId)!;
      final ps = state.playerState(item.playerId)!;
      final wage = PlayerTalks.contractDemandWage(data, state, item.playerId);
      final years = PlayerTalks.preferredContractYears(data, item.playerId);
      state.addInboxMessage(
        category: 'contract',
        title: '$playerRenewalPrefix: ${player.shortName}',
        body: '${player.shortName} доволен игрой за клуб и хочет остаться надолго. '
            'Контракт действует до ${formatDateRu(ps.contractUntil)}. '
            'Игрок готов обсудить продление на $years лет с зарплатой около '
            '${formatEuroShort(wage)}/нед. Откройте карточку игрока в разделе '
            '«Состав» → «Действия» → «Обсудить продление».',
        requiresAction: true,
        actionType: 'squad',
        targetId: item.playerId,
        relatedIds: [item.playerId],
        date: date,
      );
      created++;
    }
    return created;
  }
}
