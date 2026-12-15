import '../match/match_beat.dart';
import '../match/match_engine.dart';
import '../models/game_data.dart';
import 'assistant_engine.dart';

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
  });

  final int minute;
  final ReviewEntryKind kind;
  final String title;
  final String? detail;
  final AssistantVerdict? verdict;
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
  final List<ReviewTimelineEntry> timeline;
  final List<String> findings;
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

    for (final change in userChanges) {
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
      ));
    }

    entries.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.kind.index.compareTo(b.kind.index);
    });

    final verdictMessages = assistantMessages.where((m) => m.kind == AssistantMessageKind.verdict).toList();
    final worked = verdictMessages.where((m) => m.verdict == AssistantVerdict.worked).length;
    final failed = verdictMessages
        .where((m) => m.verdict == AssistantVerdict.noEffect || m.verdict == AssistantVerdict.worse)
        .length;

    final userXg = userIsHome ? stats.homeXg : stats.awayXg;
    final opponentXg = userIsHome ? stats.awayXg : stats.homeXg;
    final userShots = userIsHome ? stats.homeShots : stats.awayShots;
    final opponentShots = userIsHome ? stats.awayShots : stats.homeShots;
    final userPossession = userIsHome ? stats.homePossession : stats.awayPossession;
    final opponentPossession = userIsHome ? stats.awayPossession : stats.homePossession;

    final findings = <String>[
      'Ожидаемые голы: ${_num(userXg)} — ${_num(opponentXg)}; удары $userShots — $opponentShots, владение $userPossession% — $opponentPossession%.',
    ];
    if (userChanges.isEmpty) {
      findings.add('Тактика по ходу матча не менялась.');
    } else {
      final tail = verdictMessages.isEmpty
          ? ''
          : ' Помощник проверил ${verdictMessages.length} ${_plural(verdictMessages.length, 'изменение', 'изменения', 'изменений')}: '
              'сработало $worked, без явного эффекта или хуже $failed.';
      findings.add('Тактика по ходу матча менялась ${userChanges.length} ${_plural(userChanges.length, 'раз', 'раза', 'раз')}.$tail');
    }
    if (opponentChanges.isNotEmpty) {
      findings.add('Соперник перестраивался ${opponentChanges.length} ${_plural(opponentChanges.length, 'раз', 'раза', 'раз')} — помощник учитывал это в рекомендациях.');
    }
    if (motmPlayerName != null && motmPlayerName.isNotEmpty) {
      findings.add('Лучший игрок матча: $motmPlayerName.');
    }
    if (assistantApplied == 0 && verdictMessages.isEmpty && userChanges.isNotEmpty) {
      findings.add('Изменения вносились вручную, без оценки помощника: их эффект по метрикам не проверялся.');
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
      timeline: List<ReviewTimelineEntry>.unmodifiable(entries),
      findings: List<String>.unmodifiable(findings),
    );
  }

  static String _num(double value) => value.toStringAsFixed(2).replaceAll('.', ',');

  static String _plural(int n, String one, String few, String many) {
    final n10 = n % 10;
    final n100 = n % 100;
    if (n10 == 1 && n100 != 11) return one;
    if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return few;
    return many;
  }
}
