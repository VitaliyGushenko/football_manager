import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import '../transfer/transfer_models.dart';
import 'news_outlets.dart';
import 'transfer_opinions_engine.dart';

/// Трансферные новости мира: слухи до сделки, сообщения о переходах и арендах
/// клубов ИИ, недельные дайджесты трансферного рынка.
class TransferNewsEngine {
  const TransferNewsEngine._();

  static List<NewsArticle> processDay(
    GameData data,
    CareerState state, {
    required DateTime date,
  }) {
    final generated = <NewsArticle>[];
    final dayIso = isoDate(date);
    final existing = <String>{
      for (final article in state.newsFeed)
        if (article.storyId.isNotEmpty) article.storyId,
      ...state.mediaMemory.recentStoryIds,
    };
    final rng = Random(stableHash('transfer_news|${state.season}|$dayIso|${state.careerSeed}'));
    final minFee = state.newsPreferences.minTransferFeeEur;

    final todayRecords = state.transferHistory
        .where((record) =>
            record.date == dayIso && (minFee <= 0 || _effectiveFee(record) >= minFee))
        .toList()
      ..sort((a, b) => (a.feeEur + a.wageEur).compareTo(b.feeEur + b.wageEur));

    final seenSwapDeals = <String>{};
    for (final record in todayRecords) {
      final isUserInvolved = state.clubId.isNotEmpty &&
          (record.fromClubId == state.clubId || record.toClubId == state.clubId);
      if (isUserInvolved) continue; // сделки пользователя уже освещены движком трансферов
      final player = data.playerById(record.playerId);
      if (player == null) continue;
      if (record.isSwap) {
        final dealKey = record.dealId ?? record.id;
        if (!seenSwapDeals.add(dealKey)) continue;
        final other = data.playerById(record.swapPlayerId ?? '');
        if (other == null) continue;
        final swapStoryId = 'story:swap:$dealKey';
        if (existing.contains(swapStoryId)) continue;
        existing.add(swapStoryId);
        final fromClub = record.fromClubId == null ? null : data.clubById(record.fromClubId!);
        final toClub = data.clubById(record.toClubId);
        final fromName = fromClub?.name ?? 'Свободный агент';
        final toName = toClub?.name ?? record.toClubId;
        final cashNote = record.feeEur > 0
            ? ' $toName доплатил ${formatEuroShort(record.feeEur)}.'
            : (record.feeEur < 0 ? ' $fromName доплатил ${formatEuroShort(-record.feeEur)}.' : '');
        final headlines = [
          'Обмен: ${player.shortName} → $toName, ${other.shortName} → $fromName',
          '$fromName и $toName совершили обмен игроками',
          '${player.shortName} и ${other.shortName} меняют клубы',
        ];
        final swapHeadline = headlines[rng.nextInt(headlines.length)];
        final swapLead = '$fromName и $toName договорились об обмене: ${player.shortName} переходит в $toName, ${other.shortName} — в $fromName.';
        final swapOpinions = toClub == null
            ? const <NewsOpinion>[]
            : TransferOpinionsEngine.build(
                data: data,
                state: state,
                record: record,
                player: player,
                fromClub: fromClub,
                toClub: toClub,
              );
        final swapFanLine = toClub == null
            ? ''
            : TransferOpinionsEngine.fanLine(
                record: record,
                state: state,
                player: player,
                fromClub: fromClub,
                toClub: toClub,
              );
        final swapBody = 'Сделка оформлена как обмен игроками.$cashNote '
            'Для обоих футболистов это шанс получить новую роль и больше игрового времени.'
            '${swapFanLine.isEmpty ? '' : '\n\n$swapFanLine'}';
        final swapOutlets = ['transfer_radar', 'football_herald', 'regional_courier'];
        final swapOutlet = NewsOutlets.resolve(swapOutlets[rng.nextInt(swapOutlets.length)]);
        generated.add(_publish(
          state,
          date: date,
          category: 'transfer',
          storyId: swapStoryId,
          outletId: swapOutlet.id,
          headline: swapHeadline,
          lead: swapLead,
          body: swapBody,
          tone: 'neutral',
          importance: 1,
          opinions: swapOpinions,
          transferFeeEur: _effectiveFee(record),
          relatedClubIds: [
            if (record.fromClubId != null) record.fromClubId!,
            record.toClubId,
          ],
          relatedPlayerIds: [record.playerId, other.id],
          rng: rng,
        ));
        continue;
      }
      final storyId = 'story:transfer:${record.id}';
      if (existing.contains(storyId)) continue;
      existing.add(storyId);

      final fromClub = record.fromClubId == null ? null : data.clubById(record.fromClubId!);
      final toClub = data.clubById(record.toClubId);
      final fromName = fromClub?.name ?? 'Свободный агент';
      final toName = toClub?.name ?? record.toClubId;
      final playerName = player.shortName;
      final relatedClubs = [
        if (record.fromClubId != null) record.fromClubId!,
        record.toClubId,
      ];
      final relatedPlayers = [record.playerId];
      final opinions = toClub == null
          ? const <NewsOpinion>[]
          : TransferOpinionsEngine.build(
              data: data,
              state: state,
              record: record,
              player: player,
              fromClub: fromClub,
              toClub: toClub,
            );
      final fanLine = toClub == null
          ? ''
          : TransferOpinionsEngine.fanLine(
              record: record,
              state: state,
              player: player,
              fromClub: fromClub,
              toClub: toClub,
            );

      // Слух до завершения сделки создаётся заранее в TransferEngine (из
      // реального интереса клуба), а не задним числом. Здесь только фиксируем
      // завершение перехода; если слух был, отмечаем его подтверждение.
      final hadRumor = state.newsFeed.any(
        (article) => article.isRumor && article.relatedPlayerIds.contains(player.id),
      );
      final rumorNote = hadRumor ? ' Ранее об интересе сообщали СМИ, и слух подтвердился.' : '';
      final String headline;
      final String lead;
      final String body;
      final int importance;
      if (record.isLoan) {
        final headlines = [
          'Аренда: $playerName переходит в $toName',
          '$toName усиливается арендой $playerName',
          '$playerName уходит в аренду в $toName',
        ];
        headline = headlines[rng.nextInt(headlines.length)];
        lead = '$playerName проведёт остаток сезона в $toName.';
        body = 'Клубы договорились об аренде $playerName из $fromName до конца сезона. '
            'Стороны делят зарплату игрока; для $playerName это шанс получить больше игрового времени.$rumorNote'
            '${fanLine.isEmpty ? '' : '\n\n$fanLine'}';
        importance = player.overall >= 80 ? 2 : 1;
      } else if (record.fromClubId == null) {
        final headlines = [
          'Свободный агент: $playerName подписал контракт с $toName',
          '$playerName — игрок $toName',
          '$toName усилился свободным агентом $playerName',
        ];
        headline = headlines[rng.nextInt(headlines.length)];
        lead = '$toName подписал $playerName на правах свободного агента.';
        body = '$playerName достался $toName без компенсации. '
            'Контракт рассчитан на ${record.years} ${_yearsWord(record.years)}, зарплата — '
            '${formatEuroShort(record.wageEur)}/нед.'
            '${fanLine.isEmpty ? '' : '\n\n$fanLine'}';
        importance = player.overall >= 82 ? 2 : 1;
      } else {
        final headlines = [
          '$toName подписал $playerName',
          'Трансфер: $playerName переходит из $fromName в $toName',
          '$playerName — игрок $toName!',
        ];
        headline = headlines[rng.nextInt(headlines.length)];
        lead = '$fromName и $toName договорились о переходе $playerName.';
        body = 'Сумма сделки — ${formatEuroShort(record.feeEur)}, зарплата — '
            '${formatEuroShort(record.wageEur)}/нед, контракт на ${record.years} ${_yearsWord(record.years)}. '
            '${_contextLine(player.overall, player.age)}$rumorNote'
            '${fanLine.isEmpty ? '' : '\n\n$fanLine'}';
        importance = record.feeEur >= 20000000 || player.overall >= 85
            ? 3
            : (record.feeEur >= 5000000 || player.overall >= 78 ? 2 : 1);
      }
      final outlets = record.isLoan
          ? ['transfer_radar', 'regional_courier', 'football_herald']
          : ['football_herald', 'transfer_radar', 'world_football', 'match_center'];
      generated.add(_publish(
        state,
        date: date,
        category: 'transfer',
        storyId: storyId,
        outletId: outlets[rng.nextInt(outlets.length)],
        headline: headline,
        lead: lead,
        body: body,
        tone: importance >= 2 ? 'positive' : 'neutral',
        importance: importance,
        opinions: opinions,
        transferFeeEur: _effectiveFee(record),
        relatedClubIds: relatedClubs,
        relatedPlayerIds: relatedPlayers,
        rng: rng,
      ));
    }

    // Дедлайн трансферного окна: итоговая заметка о главных сделках последних
    // дней. Публикуется 31 августа и 1 февраля — в день закрытия окна.
    final isDeadline = (date.month == 8 && date.day == 31) || (date.month == 2 && date.day == 1);
    if (isDeadline) {
      final deadlineStory = 'story:deadline:${state.season}:$dayIso';
      if (!existing.contains(deadlineStory)) {
        final fromIso = isoDate(date.subtract(const Duration(days: 2)));
        final recent = state.transferHistory
            .where((r) =>
                r.date.compareTo(fromIso) >= 0 &&
                r.date.compareTo(dayIso) <= 0 &&
                (minFee <= 0 || _effectiveFee(r) >= minFee))
            .toList()
          ..sort((a, b) => b.feeEur.compareTo(a.feeEur));
        if (minFee <= 0 || recent.isNotEmpty) {
        existing.add(deadlineStory);
        final topDeals = recent.take(4).toList();
        final windowLabel = date.month == 8 ? 'Летнее' : 'Зимнее';
        final lines = <String>[];
        for (final record in topDeals) {
          final playerName = data.playerById(record.playerId)?.shortName ?? 'Игрок';
          final fromName = record.fromClubId == null
              ? 'свободный агент'
              : (data.clubById(record.fromClubId!)?.shortName ?? '—');
          final toName = data.clubById(record.toClubId)?.shortName ?? '—';
          lines.add(record.isLoan
              ? '$playerName: $fromName → $toName (аренда)'
              : '$playerName: $fromName → $toName (${record.fromClubId == null ? 'свободный агент' : formatEuroShort(record.feeEur)})');
        }
        final headline = recent.isEmpty
            ? '$windowLabel трансферное окно: дедлайн без громких сделок'
            : '$windowLabel трансферное окно: дедлайн — ${recent.length} ${_dealsWord(recent.length)}';
        final lead = recent.isEmpty
            ? 'В последние дни окна клубы не оформили крупных переходов.'
            : 'В последние дни окна клубы оформили ${recent.length} ${_dealsWord(recent.length)}. Главные сделки: ${lines.first}.';
        final body = [
          recent.isEmpty
              ? 'Трансферное окно закрывается без громких сделок: клубы предпочли сохранить составы.'
              : 'Трансферное окно закрывается. За последние три дня оформлено ${recent.length} ${_dealsWord(recent.length)}.',
          if (lines.isNotEmpty) 'Главные переходы:\n${lines.join('\n')}',
          'Следующая возможность укрепить состав появится после открытия следующего трансферного окна.',
        ].join('\n\n');
        final relatedClubs = <String>{};
        final relatedPlayers = <String>[];
        for (final record in topDeals) {
          if (record.fromClubId != null) relatedClubs.add(record.fromClubId!);
          relatedClubs.add(record.toClubId);
          relatedPlayers.add(record.playerId);
        }
        generated.add(_publish(
          state,
          date: date,
          category: 'transfer',
          storyId: deadlineStory,
          outletId: 'transfer_radar',
          headline: headline,
          lead: lead,
          body: body,
          tone: recent.isEmpty ? 'neutral' : 'positive',
          importance: 2,
          transferFeeEur: recent.isEmpty ? null : _effectiveFee(recent.first),
          relatedClubIds: relatedClubs.toList(growable: false),
          relatedPlayerIds: relatedPlayers,
          rng: rng,
        ));
        }
      }
    }

    if (date.weekday == DateTime.monday) {
      final digestStory = 'story:transfer_digest:${state.season}:$dayIso';
      if (!existing.contains(digestStory)) {
        final startIso = isoDate(date.subtract(const Duration(days: 6)));
        final week = state.transferHistory
            .where((record) =>
                record.date.compareTo(startIso) >= 0 &&
                record.date.compareTo(dayIso) <= 0 &&
                (minFee <= 0 || _effectiveFee(record) >= minFee))
            .toList();
        if (week.isNotEmpty) {
          existing.add(digestStory);
          week.sort((a, b) => b.feeEur.compareTo(a.feeEur));
          final lines = <String>[];
          for (final record in week.take(3)) {
            final playerName = data.playerById(record.playerId)?.shortName ?? 'Игрок';
            final fromName = record.fromClubId == null
                ? 'Свободный агент'
                : (data.clubById(record.fromClubId!)?.shortName ?? '—');
            final toName = data.clubById(record.toClubId)?.shortName ?? '—';
            lines.add(record.isLoan
                ? '$playerName: $fromName → $toName (аренда)'
                : '$playerName: $fromName → $toName (${record.fromClubId == null ? 'свободный агент' : formatEuroShort(record.feeEur)})');
          }
          final loans = week.where((record) => record.isLoan).length;
          final frees = week.where((record) => record.fromClubId == null).length;
          generated.add(_publish(
            state,
            date: date,
            category: 'transfer',
            storyId: digestStory,
            outletId: 'world_football',
            headline: 'Трансферная неделя: ${week.length} ${_dealsWord(week.length)} в Европе',
            lead: 'Главные сделки недели: ${lines.first}.',
            body: 'За неделю клубы Европы оформили ${week.length} ${_dealsWord(week.length)}, '
                'в том числе $loans ${_loansWord(loans)} и $frees ${_freesWord(frees)}.\n\n'
                'Главные переходы:\n${lines.join('\n')}',
            tone: 'neutral',
            importance: 2,
            transferFeeEur: _effectiveFee(week.first),
            relatedClubIds: const [],
            relatedPlayerIds: const [],
            rng: rng,
          ));
        }
      }
    }
    return generated;
  }

  static NewsArticle _publish(
    CareerState state, {
    required DateTime date,
    required String category,
    required String storyId,
    required String outletId,
    required String headline,
    required String lead,
    required String body,
    required String tone,
    required int importance,
    required List<String> relatedClubIds,
    required List<String> relatedPlayerIds,
    required Random rng,
    List<NewsOpinion> opinions = const [],
    int? transferFeeEur,
    bool isRumor = false,
    double? confidence,
  }) {
    final outlet = NewsOutlets.resolve(outletId);
    final author = outlet.authors.isEmpty ? '' : outlet.authors[rng.nextInt(outlet.authors.length)];
    if (storyId.isNotEmpty) state.mediaMemory.rememberStory(storyId);
    return state.addArticle(
      category: category,
      headline: headline,
      lead: lead,
      body: body,
      outletId: outlet.id,
      authorName: author,
      storyId: storyId,
      tone: tone,
      importance: importance,
      isRumor: isRumor,
      confidence: confidence,
      relatedClubIds: relatedClubIds,
      relatedPlayerIds: relatedPlayerIds,
      opinions: opinions,
      transferFeeEur: transferFeeEur,
      date: date,
    );
  }

  /// Сумма сделки для фильтра «трансферы от суммы»: для обмена — модуль
  /// денежной доплаты, для аренды и свободного агента — 0.
  static int _effectiveFee(TransferRecord record) {
    if (record.isLoan || record.fromClubId == null) return 0;
    return record.feeEur.abs();
  }

  static String _contextLine(int overall, int age) {
    if (overall >= 85) return 'Это один из самых громких переходов окна.';
    if (age <= 23) return 'Клуб делает ставку на молодого игрока с потенциалом роста.';
    if (age >= 31) return 'Опытный футболист должен добавить команде стабильности.';
    return 'Игрок должен усилить состав к новому сезону.';
  }

  static String _yearsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'год';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'года';
    return 'лет';
  }

  static String _dealsWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'сделка';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'сделки';
    return 'сделок';
  }

  static String _loansWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'аренда';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'аренды';
    return 'аренд';
  }

  static String _freesWord(int value) {
    final mod10 = value % 10;
    final mod100 = value % 100;
    if (mod10 == 1 && mod100 != 11) return 'подписание свободного агента';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'подписания свободных агентов';
    return 'подписаний свободных агентов';
  }
}
