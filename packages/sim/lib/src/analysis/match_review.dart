import '../match/match_beat.dart';
import '../match/match_engine.dart';
import '../models/game_data.dart';
import 'assistant_engine.dart';
import 'metric_format.dart';
import 'pre_match_analysis.dart';

/// Тип записи в таймлайне разбора матча.
enum ReviewEntryKind { change, assistantAction, opponentChange, verdict }

/// Одна запись таймлайна послематчевого разбора.
class ReviewTimelineEntry {
  const ReviewTimelineEntry({
    required this.minute,
    required this.kind,
    required this.title,
    this.detail,
    this.verdict,
    this.problemKey,
    this.relatedActionTitle,
  });

  final int minute;
  final ReviewEntryKind kind;
  final String title;
  final String? detail;
  final AssistantVerdict? verdict;
  final String? problemKey;
  final String? relatedActionTitle;

  Map<String, dynamic> toJson() => {
        'minute': minute,
        'kind': kind.name,
        'title': title,
        if (detail != null) 'detail': detail,
        if (verdict != null) 'verdict': verdict!.name,
        if (problemKey != null) 'problemKey': problemKey,
        if (relatedActionTitle != null) 'relatedActionTitle': relatedActionTitle,
      };

  factory ReviewTimelineEntry.fromJson(Map<String, dynamic> json) {
    final kindName = json['kind'] as String? ?? '';
    final kind = ReviewEntryKind.values.firstWhere(
      (value) => value.name == kindName,
      orElse: () => ReviewEntryKind.change,
    );
    return ReviewTimelineEntry(
      minute: (json['minute'] as num?)?.toInt() ?? 0,
      kind: kind,
      title: json['title'] as String? ?? '',
      detail: json['detail'] as String?,
      verdict: _parseVerdict(json['verdict'] as String?),
      problemKey: json['problemKey'] as String?,
      relatedActionTitle: json['relatedActionTitle'] as String?,
    );
  }
}

AssistantVerdict? _parseVerdict(String? name) {
  if (name == null) return null;
  for (final value in AssistantVerdict.values) {
    if (value.name == name) return value;
  }
  return null;
}

/// Эпизод разбора: изменение → метрика до/после → вердикт.
class ReviewEpisode {
  const ReviewEpisode({
    required this.startMinute,
    required this.endMinute,
    required this.title,
    required this.detail,
    this.verdict,
    this.verdictTitle,
    this.verdictDetail,
    this.problemKey,
  });

  final int startMinute;
  final int endMinute;
  final String title;
  final String detail;
  final AssistantVerdict? verdict;
  final String? verdictTitle;
  final String? verdictDetail;
  final String? problemKey;

  Map<String, dynamic> toJson() => {
        'startMinute': startMinute,
        'endMinute': endMinute,
        'title': title,
        'detail': detail,
        if (verdict != null) 'verdict': verdict!.name,
        if (verdictTitle != null) 'verdictTitle': verdictTitle,
        if (verdictDetail != null) 'verdictDetail': verdictDetail,
        if (problemKey != null) 'problemKey': problemKey,
      };

  factory ReviewEpisode.fromJson(Map<String, dynamic> json) => ReviewEpisode(
        startMinute: (json['startMinute'] as num?)?.toInt() ?? 0,
        endMinute: (json['endMinute'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        detail: json['detail'] as String? ?? '',
        verdict: _parseVerdict(json['verdict'] as String?),
        verdictTitle: json['verdictTitle'] as String?,
        verdictDetail: json['verdictDetail'] as String?,
        problemKey: json['problemKey'] as String?,
      );
}

/// Послематчевый разбор: что менялось, что сказал помощник и чем это закончилось.
class MatchReview {
  const MatchReview({
    required this.userClubId,
    required this.userIsHome,
    required this.userXg,
    required this.opponentXg,
    required this.userShots,
    required this.opponentShots,
    required this.userPossession,
    required this.opponentPossession,
    required this.changesCount,
    required this.assistantAppliedCount,
    required this.verdictsCount,
    required this.workedCount,
    required this.failedCount,
    required this.timeline,
    required this.findings,
    this.insufficientCount = 0,
    this.episodes = const [],
    this.expectation,
    this.lessons = const [],
  });

  final String userClubId;
  final bool userIsHome;
  final double userXg;
  final double opponentXg;
  final int userShots;
  final int opponentShots;
  final int userPossession;
  final int opponentPossession;

  final int changesCount;
  final int assistantAppliedCount;
  final int verdictsCount;
  final int workedCount;
  final int failedCount;
  final int insufficientCount;
  final List<ReviewTimelineEntry> timeline;
  final List<String> findings;

  /// Сгруппированные эпизоды «изменение → метрика → вердикт».
  final List<ReviewEpisode> episodes;

  /// Предматчевый прогноз для сравнения с фактом.
  final PreMatchExpectation? expectation;

  /// Короткие уроки для экрана подготовки следующего матча.
  final List<String> lessons;

  Map<String, dynamic> toJson() => {
        'userClubId': userClubId,
        'userIsHome': userIsHome,
        'userXg': userXg,
        'opponentXg': opponentXg,
        'userShots': userShots,
        'opponentShots': opponentShots,
        'userPossession': userPossession,
        'opponentPossession': opponentPossession,
        'changesCount': changesCount,
        'assistantAppliedCount': assistantAppliedCount,
        'verdictsCount': verdictsCount,
        'workedCount': workedCount,
        'failedCount': failedCount,
        'insufficientCount': insufficientCount,
        'timeline': timeline.map((entry) => entry.toJson()).toList(growable: false),
        'findings': findings,
        'episodes': episodes.map((episode) => episode.toJson()).toList(growable: false),
        'expectation': expectation?.toJson(),
        'lessons': lessons,
      };

  factory MatchReview.fromJson(Map<String, dynamic> json) => MatchReview(
        userClubId: json['userClubId'] as String? ?? '',
        userIsHome: json['userIsHome'] == true,
        userXg: (json['userXg'] as num?)?.toDouble() ?? 0,
        opponentXg: (json['opponentXg'] as num?)?.toDouble() ?? 0,
        userShots: (json['userShots'] as num?)?.toInt() ?? 0,
        opponentShots: (json['opponentShots'] as num?)?.toInt() ?? 0,
        userPossession: (json['userPossession'] as num?)?.toInt() ?? 0,
        opponentPossession: (json['opponentPossession'] as num?)?.toInt() ?? 0,
        changesCount: (json['changesCount'] as num?)?.toInt() ?? 0,
        assistantAppliedCount: (json['assistantAppliedCount'] as num?)?.toInt() ?? 0,
        verdictsCount: (json['verdictsCount'] as num?)?.toInt() ?? 0,
        workedCount: (json['workedCount'] as num?)?.toInt() ?? 0,
        failedCount: (json['failedCount'] as num?)?.toInt() ?? 0,
        insufficientCount: (json['insufficientCount'] as num?)?.toInt() ?? 0,
        timeline: [
          for (final raw in (json['timeline'] as List?) ?? const [])
            if (raw is Map) ReviewTimelineEntry.fromJson(raw.cast<String, dynamic>()),
        ],
        findings: ((json['findings'] as List?) ?? const []).map((e) => e.toString()).toList(),
        episodes: [
          for (final raw in (json['episodes'] as List?) ?? const [])
            if (raw is Map) ReviewEpisode.fromJson(raw.cast<String, dynamic>()),
        ],
        expectation: json['expectation'] is Map
            ? PreMatchExpectation.fromJson((json['expectation'] as Map).cast<String, dynamic>())
            : null,
        lessons: ((json['lessons'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );
}

/// Собирает послематчевый разбор из фактических событий и сообщений помощника.
class MatchReviewBuilder {
  const MatchReviewBuilder._();

  static MatchReview build({
    required GameData data,
    required String userClubId,
    required bool userIsHome,
    required MatchStats stats,
    required List<MatchChangeRecord> userChanges,
    required List<MatchChangeRecord> opponentChanges,
    required List<AssistantMessage> assistantMessages,
    String? motmPlayerName,
    TeamLiveMetrics? homeMetrics,
    TeamLiveMetrics? awayMetrics,
    PreMatchExpectation? expectation,
    List<MatchEvent> reportEvents = const [],
    double? userEndEnergy,
  }) {
    final entries = <ReviewTimelineEntry>[];
    var assistantApplied = 0;

    String namesOfSubstitutions(MatchChangeRecord record) {
      final parts = <String>[];
      for (final sub in record.substitutions) {
        final outName = data.playerById(sub.outPlayerId)?.shortName ?? sub.outPlayerId;
        final inName = data.playerById(sub.inPlayerId)?.shortName ?? sub.inPlayerId;
        parts.add('$outName → $inName');
      }
      return parts.join(', ');
    }

    List<String> describeRecord(MatchChangeRecord record) {
      final parts = <String>[];
      if (record.changes.isNotEmpty) parts.addAll(record.changes);
      if (record.substitutions.isNotEmpty) parts.add('замены: ${namesOfSubstitutions(record)}');
      return parts;
    }

    final verdictMessages = assistantMessages.where((m) => m.kind == AssistantMessageKind.verdict).toList();
    final sortedUserChanges = [...userChanges]..sort((a, b) => a.minute.compareTo(b.minute));

    for (final change in sortedUserChanges) {
      final parts = describeRecord(change);
      if (parts.isEmpty) continue;
      final isAssistant = change.note.startsWith('assistant:');
      final assistantTitle = isAssistant ? change.note.substring('assistant:'.length) : null;
      if (isAssistant) assistantApplied++;
      entries.add(ReviewTimelineEntry(
        minute: change.minute,
        kind: isAssistant ? ReviewEntryKind.assistantAction : ReviewEntryKind.change,
        title: assistantTitle != null && assistantTitle.isNotEmpty ? assistantTitle : 'Изменение тактики',
        detail: parts.join('; '),
      ));
    }

    for (final change in opponentChanges) {
      final parts = describeRecord(change);
      if (parts.isEmpty) continue;
      entries.add(ReviewTimelineEntry(
        minute: change.minute,
        kind: ReviewEntryKind.opponentChange,
        title: 'Соперник перестроился',
        detail: parts.join('; '),
      ));
    }

    for (final message in assistantMessages) {
      if (message.kind != AssistantMessageKind.verdict) continue;
      entries.add(ReviewTimelineEntry(
        minute: message.minute,
        kind: ReviewEntryKind.verdict,
        title: message.title,
        detail: message.body,
        verdict: message.verdict,
        problemKey: message.problemKey,
        relatedActionTitle: message.relatedActionTitle,
      ));
    }

    entries.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.kind.index.compareTo(b.kind.index);
    });

    // Группируем записи в эпизоды: изменение → метрика (в тексте вердикта) → вердикт.
    final episodes = <ReviewEpisode>[];
    final matchedVerdicts = <int>{};
    for (var i = 0; i < sortedUserChanges.length; i++) {
      final change = sortedUserChanges[i];
      final parts = describeRecord(change);
      if (parts.isEmpty) continue;
      final isAssistant = change.note.startsWith('assistant:');
      final assistantTitle = isAssistant ? change.note.substring('assistant:'.length) : null;
      final nextChangeMinute = i + 1 < sortedUserChanges.length ? sortedUserChanges[i + 1].minute : 999;
      AssistantMessage? matched;
      for (final message in verdictMessages) {
        if (message.minute < change.minute) continue;
        if (message.minute > nextChangeMinute && message.minute > change.minute + 20) continue;
        if (assistantTitle != null && message.relatedActionTitle != null) {
          if (message.relatedActionTitle != assistantTitle) continue;
        }
        matched = message;
        break;
      }
      if (matched != null) matchedVerdicts.add(matched.id);
      // Ручное изменение без вердикта помощника тоже остаётся эпизодом.
      episodes.add(ReviewEpisode(
        startMinute: change.minute,
        endMinute: matched?.minute ?? change.minute,
        title: assistantTitle != null && assistantTitle.isNotEmpty ? assistantTitle : 'Изменение тактики',
        detail: parts.join('; '),
        verdict: matched?.verdict,
        verdictTitle: matched?.title,
        verdictDetail: matched?.body,
        problemKey: matched?.problemKey,
      ));
    }
    for (final change in opponentChanges) {
      final parts = describeRecord(change);
      if (parts.isEmpty) continue;
      episodes.add(ReviewEpisode(
        startMinute: change.minute,
        endMinute: change.minute,
        title: 'Соперник перестроился',
        detail: parts.join('; '),
      ));
    }
    // Вердикты без привязанного изменения (например, reset при смене условий)
    // тоже попадают в эпизоды, чтобы таймлайн не терял записи.
    for (final message in verdictMessages) {
      if (matchedVerdicts.contains(message.id)) continue;
      episodes.add(ReviewEpisode(
        startMinute: message.minute,
        endMinute: message.minute,
        title: message.title,
        detail: message.body,
        verdict: message.verdict,
        verdictTitle: message.title,
        problemKey: message.problemKey,
      ));
    }
    episodes.sort((a, b) => a.startMinute.compareTo(b.startMinute));

    final worked = verdictMessages.where((m) => m.verdict == AssistantVerdict.worked).length;
    final failed = verdictMessages
        .where((m) => m.verdict == AssistantVerdict.noEffect || m.verdict == AssistantVerdict.worse)
        .length;
    final insufficient = verdictMessages.where((m) => m.verdict == AssistantVerdict.insufficient).length;

    final userXg = userIsHome ? stats.homeXg : stats.awayXg;
    final opponentXg = userIsHome ? stats.awayXg : stats.homeXg;
    final userShots = userIsHome ? stats.homeShots : stats.awayShots;
    final opponentShots = userIsHome ? stats.awayShots : stats.homeShots;
    final userPossession = userIsHome ? stats.homePossession : stats.awayPossession;
    final opponentPossession = userIsHome ? stats.awayPossession : stats.homePossession;

    final userMetrics = userIsHome ? homeMetrics : awayMetrics;
    final oppMetrics = userIsHome ? awayMetrics : homeMetrics;

    final findings = <String>[
      'Ожидаемые голы: ${formatMetricNumber(userXg)} — ${formatMetricNumber(opponentXg)}; удары $userShots — $opponentShots, владение $userPossession% — $opponentPossession%.',
    ];

    final lessons = <String>[];
    if (expectation != null) {
      final expectedPoss = (expectation.userPossession * 100).round();
      findings.add(
        'Прогноз до матча: наш xG ${formatMetricNumber(expectation.userExpectedXg)} против ${formatMetricNumber(expectation.opponentExpectedXg)}, '
        'владение $expectedPoss%. Факт: наш xG ${formatMetricNumber(userXg)} против ${formatMetricNumber(opponentXg)}, '
        'владение $userPossession%.',
      );
    }

    var lateGoalsConceded = 0;
    if (userMetrics != null && oppMetrics != null) {
      final userEntries = [for (var c = 0; c < 3; c++) userMetrics.corridorEntries(c)];
      final oppEntries = [for (var c = 0; c < 3; c++) oppMetrics.corridorEntries(c)];
      final oppMax = oppEntries.reduce((a, b) => a >= b ? a : b);
      final oppTopCorridor = oppEntries.indexOf(oppMax);
      findings.add(
        'Входы в финальную треть: у нас ${userEntries.join('/')} (левый/центр/правый), у соперника ${oppEntries.join('/')}; '
        'потери в своей трети: ${userMetrics.turnoversOwnThird}; удары соперника из центра: ${oppMetrics.corridorShots(1)}.',
      );
      // Голы соперника после 60-й минуты.
      final opponentId = oppMetrics.clubId;
      lateGoalsConceded = reportEvents
          .where((e) => e.type == MatchEventType.goal && e.clubId == opponentId && e.minute >= 60)
          .length;
      if (lateGoalsConceded > 0) {
        findings.add(
          'Пропущено голов после 60-й минуты: $lateGoalsConceded'
          '${oppMax > 0 ? '; соперник чаще входил в финальную треть через ${corridorLabelRu(oppTopCorridor)}' : ''}.',
        );
        lessons.add('После 60-й минуты пропущено $lateGoalsConceded ${pluralRu(lateGoalsConceded, 'гол', 'гола', 'голов')} — следите за свежестью в обороне.');
      }
      if (oppMetrics.corridorEntries(1) >= 5 && oppMetrics.corridorEntries(1) >= oppMax) {
        lessons.add('Соперник часто входил в центр — в следующий раз плотнее закройте опорную зону.');
      }
      if (userMetrics.turnoversOwnThird >= 5) {
        lessons.add('Много потерь в своей трети (${userMetrics.turnoversOwnThird}) — работайте над выходом из обороны.');
      }
    }

    final workedTitles = <String>[];
    final failedTitles = <String>[];
    for (final message in verdictMessages) {
      final title = message.relatedActionTitle;
      if (title == null || title.isEmpty) continue;
      if (message.verdict == AssistantVerdict.worked) workedTitles.add(title);
      if (message.verdict == AssistantVerdict.noEffect || message.verdict == AssistantVerdict.worse) {
        failedTitles.add(title);
      }
    }
    if (workedTitles.isNotEmpty) {
      final line = 'В прошлый раз сработало: ${workedTitles.take(2).join('; ')}.';
      lessons.insert(0, line);
    }
    if (failedTitles.isNotEmpty) {
      final line = 'Не сработало: ${failedTitles.take(2).join('; ')} — попробуйте другой вариант.';
      if (lessons.length < 2) lessons.add(line);
    }
    if (expectation != null && lessons.length < 2) {
      final diff = (userXg - opponentXg) - (expectation.userExpectedXg - expectation.opponentExpectedXg);
      if (diff >= 0.5) {
        lessons.add('План превзошёл ожидания по разнице xG (${formatMetricSigned(diff, digits: 2)}) — можно повторить.');
      } else if (diff <= -0.5) {
        lessons.add('По разнице xG вышло хуже прогноза (${formatMetricSigned(diff, digits: 2)}) — проверьте линию обороны.');
      }
    }

    if (userChanges.isEmpty) {
      findings.add('Тактика по ходу матча не менялась.');
      if (expectation != null) {
        lessons.add('План не менялся — сравните факт xG ${formatMetricNumber(userXg)} с ожидаемым до матча ${formatMetricNumber(expectation.userExpectedXg)}.');
      }
    } else {
      final tail = verdictMessages.isEmpty
          ? ''
          : ' Помощник проверил ${verdictMessages.length} ${pluralRu(verdictMessages.length, 'изменение', 'изменения', 'изменений')}: '
              'сработало $worked, без явного эффекта или хуже $failed'
              '${insufficient > 0 ? ', данных пока мало — $insufficient' : ''}.';
      findings.add('Тактика по ходу матча менялась ${userChanges.length} ${pluralRu(userChanges.length, 'раз', 'раза', 'раз')}.$tail');
    }
    if (opponentChanges.isNotEmpty) {
      findings.add('Соперник перестраивался ${opponentChanges.length} ${pluralRu(opponentChanges.length, 'раз', 'раза', 'раз')} — помощник учитывал это в рекомендациях.');
    }
    if (motmPlayerName != null && motmPlayerName.isNotEmpty) {
      findings.add('Лучший игрок матча: $motmPlayerName.');
    }
    final substitutionsMade = userChanges.fold<int>(0, (sum, c) => sum + c.substitutions.length);
    if (substitutionsMade > 0) {
      final parts = <String>[];
      for (final change in userChanges) {
        for (final sub in change.substitutions) {
          final outName = data.playerById(sub.outPlayerId)?.shortName ?? sub.outPlayerId;
          final inName = data.playerById(sub.inPlayerId)?.shortName ?? sub.inPlayerId;
          parts.add('$outName → $inName');
        }
      }
      findings.add(
        'Замен сделано: $substitutionsMade (${parts.take(3).join(', ')}).'
        '${userEndEnergy == null ? '' : ' Средний запас сил полевых игроков к концу матча: ${userEndEnergy.round()}%.'} ',
      );
    }
    if (assistantApplied == 0 && verdictMessages.isEmpty && userChanges.isNotEmpty) {
      findings.add('Изменения вносились вручную, без оценки помощника: их эффект по метрикам не проверялся.');
    }
    // Итог для помощника: что сработало / что проверить в следующем матче.
    if (worked > 0 || failed > 0 || insufficient > 0) {
      findings.add(
        'Итог помощника: сработало $worked, не сработало $failed'
        '${insufficient > 0 ? ', мало данных $insufficient' : ''}. '
        '${worked > 0 ? 'Удачные изменения можно повторить в следующем матче.' : 'В следующем матче проверьте другой вариант.'}',
      );
    }

    return MatchReview(
      userClubId: userClubId,
      userIsHome: userIsHome,
      userXg: userXg,
      opponentXg: opponentXg,
      userShots: userShots,
      opponentShots: opponentShots,
      userPossession: userPossession,
      opponentPossession: opponentPossession,
      changesCount: userChanges.length,
      assistantAppliedCount: assistantApplied,
      verdictsCount: verdictMessages.length,
      workedCount: worked,
      failedCount: failed,
      insufficientCount: insufficient,
      timeline: List<ReviewTimelineEntry>.unmodifiable(entries),
      findings: List<String>.unmodifiable(findings),
      episodes: List<ReviewEpisode>.unmodifiable(episodes),
      expectation: expectation,
      lessons: List<String>.unmodifiable(lessons.take(2)),
    );
  }
}
