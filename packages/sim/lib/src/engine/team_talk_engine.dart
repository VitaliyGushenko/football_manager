import '../match/match_engine.dart' show MatchReport;
import '../models/career_state.dart';
import '../models/european_competition.dart';
import '../models/fixture.dart';
import '../models/game_data.dart';

class TeamTalkOption {
  const TeamTalkOption({required this.id, required this.label, required this.description});

  final String id;
  final String label;
  final String description;
}

/// Командная установка тренера до или после матча.
class TeamTalk {
  const TeamTalk({
    required this.title,
    required this.subtitle,
    required this.options,
    required this.preMatch,
  });

  final String title;
  final String subtitle;
  final List<TeamTalkOption> options;
  final bool preMatch;
}

/// Командные установки до и после матча: влияют на мораль и форму всей команды.
class TeamTalkEngine {
  const TeamTalkEngine._();

  static TeamTalk preMatch(GameData data, CareerState state, Fixture fixture) {
    final isHome = fixture.homeClubId == state.clubId;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final opponentName = data.clubById(opponentId)?.name ?? 'соперник';
    final competition = fixture.leagueId.startsWith('cup:') || isEuropeanId(fixture.leagueId)
        ? fixture.roundLabel
        : 'Тур ${fixture.round}';
    return TeamTalk(
      title: 'Установка на матч',
      subtitle: '$opponentName · $competition',
      preMatch: true,
      options: const [
        TeamTalkOption(
          id: 'calm',
          label: 'Спокойно, играем в свой футбол',
          description: 'Без лишнего давления: небольшая уверенность и собранность всей команды.',
        ),
        TeamTalkOption(
          id: 'confident',
          label: 'Уверенно: мы сильнее',
          description: 'Против равного или более слабого соперника заряжает команду. Против явно более сильного — риск переоценить силы.',
        ),
        TeamTalkOption(
          id: 'demanding',
          label: 'Требую максимум',
          description: 'Игроки с высокой моралью получат заряд и прибавят в форме, но тем, кто не в форме, станет тяжелее.',
        ),
        TeamTalkOption(
          id: 'relaxed',
          label: 'Никакого давления',
          description: 'Поддержит игроков с низкой моралью, остальным настроение почти не изменит.',
        ),
      ],
    );
  }

  static TeamTalk postMatch(GameData data, CareerState state, MatchReport report) {
    final isHome = report.homeClubId == state.clubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final opponentName = isHome ? report.awayClubName : report.homeClubName;
    final userClubName = isHome ? report.homeClubName : report.awayClubName;
    final List<TeamTalkOption> options;
    final String subtitle;
    if (userGoals > opponentGoals) {
      subtitle = '$userClubName $userGoals:$opponentGoals $opponentName · победа';
      options = const [
        TeamTalkOption(
          id: 'praise',
          label: 'Отличная работа, так держать',
          description: 'Похвала всей команде и отдельно лучшему игроку матча.',
        ),
        TeamTalkOption(
          id: 'focused',
          label: 'Хорошая победа, но не расслабляемся',
          description: 'Сдержанная похвала и настрой на дальнейшую работу.',
        ),
        TeamTalkOption(
          id: 'critical_win',
          label: 'Победа есть, но игра сырая',
          description: 'Требовательный разбор: чуть больше концентрации, но удар по настроению.',
        ),
      ];
    } else if (userGoals == opponentGoals) {
      subtitle = '$userClubName $userGoals:$opponentGoals $opponentName · ничья';
      options = const [
        TeamTalkOption(
          id: 'support',
          label: 'Хороший матч, продолжаем работать',
          description: 'Поддержит команду и сохранит рабочий настрой.',
        ),
        TeamTalkOption(
          id: 'analyze',
          label: 'Разберём, где не хватило остроты',
          description: 'Спокойный разбор: немного концентрации и формы.',
        ),
        TeamTalkOption(
          id: 'demand',
          label: 'Нам нужно больше!',
          description: 'Требование прибавить: мотивирует не всех, по морали может ударить.',
        ),
      ];
    } else {
      subtitle = '$userClubName $userGoals:$opponentGoals $opponentName · поражение';
      options = const [
        TeamTalkOption(
          id: 'support',
          label: 'Не опускаем головы, поддерживаем друг друга',
          description: 'Поддержит расстроенных игроков и поможет сохранить единство.',
        ),
        TeamTalkOption(
          id: 'analyze',
          label: 'Разберём ошибки и идём дальше',
          description: 'Рабочий разговор без лишних эмоций.',
        ),
        TeamTalkOption(
          id: 'fury',
          label: 'Так играть нельзя!',
          description: 'Жёсткий разговор: может встряхнуть, но серьёзно бьёт по морали.',
        ),
      ];
    }
    return TeamTalk(title: 'Разговор после матча', subtitle: subtitle, options: options, preMatch: false);
  }

  static String _talkKey(String prefix, String id, String date) =>
      id.isEmpty ? '$prefix:$date' : '$prefix:$id:$date';

  static bool _alreadyHeld(CareerState state, String key) =>
      state.talkHistory.contains(key);

  static void _rememberTalk(CareerState state, String key) {
    state.talkHistory.remove(key);
    state.talkHistory.add(key);
    if (state.talkHistory.length > CareerState.maxTalkHistory) {
      state.talkHistory.removeRange(
        0,
        state.talkHistory.length - CareerState.maxTalkHistory,
      );
    }
  }

  static String applyPreMatch(GameData data, CareerState state, Fixture fixture, String optionId) {
    final key = _talkKey('pre', fixture.id, fixture.date);
    if (_alreadyHeld(state, key)) {
      return 'Установка на этот матч уже проводилась.';
    }
    _rememberTalk(state, key);
    final isHome = fixture.homeClubId == state.clubId;
    final opponentId = isHome ? fixture.awayClubId : fixture.homeClubId;
    final ownReputation = data.clubById(state.clubId)?.reputation ?? 60;
    final opponentReputation = data.clubById(opponentId)?.reputation ?? 60;
    final players = _clubPlayers(state);
    switch (optionId) {
      case 'calm':
        for (final ps in players) {
          ps.addMorale(1.0);
          ps.addForm(0.01);
        }
        return 'Команда спокойно и уверенно подходит к матчу.';
      case 'confident':
        if (opponentReputation > ownReputation + 8) {
          for (final ps in players) {
            ps.addMorale(-1.5);
          }
          return 'Соперник заметно сильнее — часть игроков занервничала.';
        }
        for (final ps in players) {
          ps.addMorale(2.5);
          ps.addForm(0.02);
        }
        return 'Игроки заряжены уверенностью тренера.';
      case 'demanding':
        for (final ps in players) {
          if (ps.morale >= 65) {
            ps.addMorale(2.0);
            ps.addForm(0.03);
          } else {
            ps.addMorale(-2.0);
            ps.addForm(-0.01);
          }
        }
        return 'Часть игроков загорелась идеей, но не всем понравился жёсткий тон.';
      case 'relaxed':
        for (final ps in players) {
          if (ps.morale < 60) {
            ps.addMorale(3.0);
            ps.addForm(0.01);
          } else {
            ps.addMorale(0.5);
          }
        }
        return 'Команда почувствовала свободу и поддержку тренера.';
      default:
        return 'Установка принята.';
    }
  }

  static String applyPostMatch(GameData data, CareerState state, MatchReport report, String optionId) {
    final key = _talkKey('post', report.fixtureId, state.isoDateValue);
    if (_alreadyHeld(state, key)) {
      return 'Разговор после этого матча уже состоялся.';
    }
    _rememberTalk(state, key);
    final isHome = report.homeClubId == state.clubId;
    final userGoals = isHome ? report.homeScore : report.awayScore;
    final opponentGoals = isHome ? report.awayScore : report.homeScore;
    final players = _clubPlayers(state);
    final won = userGoals > opponentGoals;
    final draw = userGoals == opponentGoals;
    if (won) {
      switch (optionId) {
        case 'praise':
          for (final ps in players) {
            ps.addMorale(2.0);
            ps.addForm(0.03);
          }
          String? bestId;
          var bestRating = -1.0;
          for (final entry in report.ratings.entries) {
            final ps = state.players[entry.key];
            if (ps == null || ps.clubId != state.clubId) continue;
            if (entry.value > bestRating) {
              bestRating = entry.value;
              bestId = entry.key;
            }
          }
          final bestPs = bestId == null ? null : state.players[bestId];
          final bestName = bestId == null ? null : data.playerById(bestId)?.shortName;
          if (bestPs != null) bestPs.addMorale(3.0);
          return bestName == null
              ? 'Команда воодушевлена похвалой тренера.'
              : 'Команда воодушевлена похвалой, $bestName особенно доволен.';
        case 'focused':
          for (final ps in players) {
            ps.addMorale(1.0);
            ps.addForm(0.03);
          }
          return 'Победа отмечена, но тренер сразу вернул команду к работе.';
        case 'critical_win':
          for (final ps in players) {
            ps.addMorale(-1.5);
            ps.addForm(0.02);
          }
          return 'Игроки понимают требования, но недовольны резкой оценкой игры.';
        default:
          return 'Разговор завершён.';
      }
    }
    if (draw) {
      switch (optionId) {
        case 'support':
          for (final ps in players) {
            ps.addMorale(2.0);
            ps.addForm(0.01);
          }
          return 'Команда сохранила рабочий настрой.';
        case 'analyze':
          for (final ps in players) {
            ps.addMorale(1.0);
            ps.addForm(0.03);
          }
          return 'Команда спокойно разобрала игру и готова прибавить.';
        case 'demand':
          for (final ps in players) {
            if (ps.morale >= 65) {
              ps.addMorale(1.0);
              ps.addForm(0.03);
            } else {
              ps.addMorale(-2.0);
              ps.addForm(0.01);
            }
          }
          return 'Требовательный тон подстегнул не всех — часть игроков расстроилась.';
        default:
          return 'Разговор завершён.';
      }
    }
    switch (optionId) {
      case 'support':
        for (final ps in players) {
          if (ps.morale < 60) {
            ps.addMorale(3.5);
            ps.addForm(0.01);
          } else {
            ps.addMorale(1.5);
            ps.addForm(0.01);
          }
        }
        return 'Команда сплотилась после поражения и почувствовала поддержку.';
      case 'analyze':
        for (final ps in players) {
          ps.addMorale(1.0);
          ps.addForm(0.03);
        }
        return 'Команда сосредоточена на разборе ошибок.';
      case 'fury':
        for (final ps in players) {
          ps.addMorale(-3.0);
          ps.addForm(0.02);
        }
        return 'Жёсткий разговор встряхнул команду, но сильно ударил по морали.';
      default:
        return 'Разговор завершён.';
    }
  }

  static List<PlayerState> _clubPlayers(CareerState state) => [
        for (final entry in state.players.entries)
          if (entry.value.clubId == state.clubId) entry.value,
      ];
}
