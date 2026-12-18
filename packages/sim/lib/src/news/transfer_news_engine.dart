import 'dart:math';

import '../contract/player_talks.dart' show formatEuroShort;
import '../models/career_state.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/news_models.dart';
import 'news_outlets.dart';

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

    final todayRecords = state.transferHistory
        .where((record) => record.date == dayIso)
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
        final swapBody = 'Сделка оформлена как обмен игроками.$cashNote '
            'Для обоих футболистов это шанс получить новую роль и больше игрового времени.';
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

      // Слух до завершения сделки — для заметных переходов.
      if (fromClub != null && (record.feeEur >= 5000000 || player.overall >= 80)) {
        final rumorRng = Random(stableHash('transfer_rumor|${record.id}|${state.careerSeed}'));
        final rumorOutlets = ['transfer_radar', 'zheltaya_kartochka', 'tribuna'];
        final rumors = [
          'Слух: $toName интересуется $playerName',
          '$playerName может перейти в $toName',
          'Инсайд: $toName ведёт переговоры по $playerName',
        ];
        final rumor = _publish(
          state,
          date: date.subtract(const Duration(days: 1)),
          category: 'transfer',
          storyId: storyId,
          outletId: rumorOutlets[rumorRng.nextInt(rumorOutlets.length)],
          headline: rumors[rumorRng.nextInt(rumors.length)],
          lead: 'По данным источников, $toName проявляет интерес к $playerName.',
          body: 'По данным источников, $toName рассматривает подписание $playerName из $fromName. '
              'Сумма возможной сделки — около ${formatEuroShort(record.feeEur)}. '
              'Официального подтверждения пока нет, стороны продолжают переговоры.',
          tone: 'neutral',
          importance: 1,
          relatedClubIds: relatedClubs,
          relatedPlayerIds: relatedPlayers,
          rng: rumorRng,
          isRumor: true,
          confidence: 0.55 + rumorRng.nextDouble() * 0.25,
        );
        generated.add(rumor);
      }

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
            'Стороны делят зарплату игрока; для $playerName это шанс получить больше игрового времени.';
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
            '${formatEuroShort(record.wageEur)}/нед.';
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
            '${_contextLine(player.overall, player.age)}';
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
        relatedClubIds: relatedClubs,
        relatedPlayerIds: relatedPlayers,
        rng: rng,
      ));
    }

    if (date.weekday == DateTime.monday) {
      final digestStory = 'story:transfer_digest:${state.season}:$dayIso';
      if (!existing.contains(digestStory)) {
        final startIso = isoDate(date.subtract(const Duration(days: 6)));
        final week = state.transferHistory
            .where((record) => record.date.compareTo(startIso) >= 0 && record.date.compareTo(dayIso) <= 0)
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
      date: date,
    );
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
