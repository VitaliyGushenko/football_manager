part of 'match_engine.dart';

/// Замена, выбранная тренером в перерыве матча.
class PlayerSwap {
  const PlayerSwap({required this.outPlayerId, required this.inPlayerId});

  final String outPlayerId;
  final String inPlayerId;
}

/// Изменения тактики и замены, сделанные в перерыве живого матча.
class HalfTimeChanges {
  const HalfTimeChanges({
    this.mentality,
    this.pressing,
    this.tempo,
    this.width,
    this.passingStyle,
    this.substitutions = const [],
  });

  final String? mentality;
  final int? pressing;
  final int? tempo;
  final int? width;
  final int? passingStyle;
  final List<PlayerSwap> substitutions;

  bool get hasTacticalChanges =>
      mentality != null || pressing != null || tempo != null || width != null || passingStyle != null;

  bool get isEmpty => !hasTacticalChanges && substitutions.isEmpty;
}

class _LiveTeam {
  _LiveTeam({
    required this.club,
    required this.isUser,
    required this.startingLineup,
    required this.bench,
  }) : lineup = _Lineup(List<_LineupPlayer>.of(startingLineup));

  final Club club;
  final bool isUser;
  final List<_LineupPlayer> startingLineup;
  final List<_LineupPlayer> bench;
  _Lineup lineup;
  final Set<String> usedIn = {};
  int subsMade = 0;
  int goals = 0;
  int yellowCards = 0;
  int redCards = 0;
  int injuries = 0;
  double lambdaTotal = 0;

  _LineupPlayer? nextBenchCandidate() {
    for (final candidate in bench) {
      if (usedIn.contains(candidate.player.id)) continue;
      return candidate;
    }
    return null;
  }
}

/// Живой матч: два тайма с паузой в перерыве, где тренер может изменить
/// тактику и сделать замены. Возвращает полноценный [MatchReport].
class LiveMatch {
  LiveMatch({required this.data, required this.state, required this.fixture}) {
    final home = data.clubById(fixture.homeClubId);
    final away = data.clubById(fixture.awayClubId);
    if (home == null || away == null) {
      throw ArgumentError('Клуб из матча ${fixture.id} не найден в датасете');
    }
    homeClub = home;
    awayClub = away;
    _rng = Random(stableHash('live|${fixture.id}|${state.season}'));
    final homeIsUser = home.id == state.clubId;
    final awayIsUser = away.id == state.clubId;
    final homeFormation = homeIsUser ? state.formation : home.preferredFormation;
    final awayFormation = awayIsUser ? state.formation : away.preferredFormation;
    final homeLineup = MatchEngine._pickLineup(data, state, home.id, homeFormation, useUserSelection: homeIsUser);
    final awayLineup = MatchEngine._pickLineup(data, state, away.id, awayFormation, useUserSelection: awayIsUser);
    final homeBench = MatchEngine._pickBench(
      data,
      state,
      home.id,
      homeLineup.players.map((p) => p.player.id).toSet(),
      useUserSelection: homeIsUser,
    );
    final awayBench = MatchEngine._pickBench(
      data,
      state,
      away.id,
      awayLineup.players.map((p) => p.player.id).toSet(),
      useUserSelection: awayIsUser,
    );
    _home = _LiveTeam(club: home, isUser: homeIsUser, startingLineup: homeLineup.players, bench: homeBench);
    _away = _LiveTeam(club: away, isUser: awayIsUser, startingLineup: awayLineup.players, bench: awayBench);
    _user = homeIsUser ? _home : _away;
  }

  final GameData data;
  final CareerState state;
  final Fixture fixture;
  late final Club homeClub;
  late final Club awayClub;
  late final _LiveTeam _home;
  late final _LiveTeam _away;
  late final _LiveTeam _user;
  late final Random _rng;

  final List<MatchEvent> _events = [];
  final Map<String, int> _goalCount = {};
  final Map<String, int> _assistCount = {};
  final Map<String, int> _yellowCount = {};
  final Map<String, int> _redCount = {};
  bool _firstHalfPlayed = false;
  bool _secondHalfPlayed = false;
  HalfTimeChanges? _halfTimeChanges;
  String? _mentality;
  int? _pressing;
  int? _tempo;
  int? _width;
  int? _passingStyle;
  double _lastDiff = 0;
  MatchReport? _report;

  bool get userIsHome => _user == _home;
  String get homeName => homeClub.name;
  String get awayName => awayClub.name;
  String get userClubName => _user.club.name;
  int get homeScore => _home.goals;
  int get awayScore => _away.goals;
  bool get firstHalfPlayed => _firstHalfPlayed;
  bool get secondHalfPlayed => _secondHalfPlayed;
  bool get finished => _secondHalfPlayed;
  HalfTimeChanges? get halfTimeChanges => _halfTimeChanges;
  List<MatchEvent> get events => List.unmodifiable(_events);
  MatchReport? get report => _report;

  /// Игроки пользователя, находящиеся на поле (кроме удалённых).
  List<Player> get userOnPitch => [
        for (final item in _user.lineup.players)
          if ((_redCount[item.player.id] ?? 0) == 0) item.player,
      ];

  /// Доступные для выхода на замену игроки скамейки пользователя.
  List<Player> get userBenchAvailable => [
        for (final item in _user.bench)
          if (!_user.usedIn.contains(item.player.id) && (state.players[item.player.id]?.isAvailable ?? true))
            item.player,
      ];

  int get userSubsMade => _user.subsMade;
  int get userSubsRemaining => max(0, 5 - _user.subsMade);

  /// Первый тайм: события 1–45 минут и свисток на перерыв.
  void playFirstHalf() {
    if (_firstHalfPlayed) return;
    _playHalf(fromMinute: 1, toMinute: 45, firstHalf: true);
    _events.add(MatchEvent(
      minute: 45,
      type: MatchEventType.halftime,
      text: "45' Перерыв: ${homeClub.name} ${_home.goals}–${_away.goals} ${awayClub.name}",
    ));
    _sortEvents();
    _firstHalfPlayed = true;
  }

  /// Применяет тактические изменения и замены, выбранные в перерыве.
  void applyHalfTimeChanges(HalfTimeChanges changes) {
    if (!_firstHalfPlayed || _secondHalfPlayed) return;
    _halfTimeChanges = changes;
    _mentality = changes.mentality ?? state.mentality;
    _pressing = changes.pressing ?? state.pressing;
    _tempo = changes.tempo ?? state.tempo;
    _width = changes.width ?? state.width;
    _passingStyle = changes.passingStyle ?? state.passingStyle;
    for (final swap in changes.substitutions) {
      _applyUserSwap(swap);
    }
    _sortEvents();
  }

  /// Второй тайм и финальный отчёт.
  MatchReport playSecondHalf() {
    if (_report != null) return _report!;
    if (!_firstHalfPlayed) playFirstHalf();
    if (!_secondHalfPlayed) {
      if (_halfTimeChanges == null) {
        _mentality = state.mentality;
        _pressing = state.pressing;
        _tempo = state.tempo;
        _width = state.width;
        _passingStyle = state.passingStyle;
      }
      _playHalf(fromMinute: 46, toMinute: 90, firstHalf: false);
      _events.add(MatchEvent(
        minute: 90,
        type: MatchEventType.fulltime,
        text: "90' Матч завершён: ${homeClub.name} ${_home.goals}–${_away.goals} ${awayClub.name}",
      ));
      _sortEvents();
      _secondHalfPlayed = true;
      _report = _buildReport();
    }
    return _report!;
  }

  /// Пропуск второго тайма без изменений (если первый ещё не сыгран — играет оба).
  MatchReport skipToEnd() {
    if (!_firstHalfPlayed) playFirstHalf();
    if (!_secondHalfPlayed) playSecondHalf();
    return _report!;
  }

  void _applyUserSwap(PlayerSwap swap) {
    final team = _user;
    if (team.subsMade >= 5) return;
    _LineupPlayer? out;
    for (final item in team.lineup.players) {
      if (item.player.id == swap.outPlayerId) {
        out = item;
        break;
      }
    }
    if (out == null) return;
    if ((_redCount[out.player.id] ?? 0) > 0) return;
    _LineupPlayer? incoming;
    for (final candidate in team.bench) {
      if (candidate.player.id == swap.inPlayerId && !team.usedIn.contains(candidate.player.id)) {
        incoming = candidate;
        break;
      }
    }
    if (incoming == null) return;
    final ps = state.players[incoming.player.id];
    if (ps != null && !ps.isAvailable) return;
    final outPlayer = out;
    final inPlayer = incoming;
    team.usedIn.add(inPlayer.player.id);
    team.subsMade++;
    team.lineup = _Lineup([
      for (final item in team.lineup.players) item.player.id == outPlayer.player.id ? inPlayer : item,
    ]);
    _events.add(MatchEvent(
      minute: 46,
      type: MatchEventType.substitution,
      clubId: team.club.id,
      playerId: outPlayer.player.id,
      playerName: outPlayer.player.shortName,
      playerInId: inPlayer.player.id,
      playerInName: inPlayer.player.shortName,
      text: "46' Замена: ${outPlayer.player.shortName} → ${inPlayer.player.shortName} (${team.club.name})",
    ));
  }

  void _playHalf({required int fromMinute, required int toMinute, required bool firstHalf}) {
    final homeStrength = MatchEngine._teamStrength(
      _home.lineup,
      state,
      applyTactics: _home.isUser,
      mentality: _home.isUser ? _mentality : null,
      pressing: _home.isUser ? _pressing : null,
      tempo: _home.isUser ? _tempo : null,
      width: _home.isUser ? _width : null,
      passingStyle: _home.isUser ? _passingStyle : null,
    );
    final awayStrength = MatchEngine._teamStrength(
      _away.lineup,
      state,
      applyTactics: _away.isUser,
      mentality: _away.isUser ? _mentality : null,
      pressing: _away.isUser ? _pressing : null,
      tempo: _away.isUser ? _tempo : null,
      width: _away.isUser ? _width : null,
      passingStyle: _away.isUser ? _passingStyle : null,
    );
    final diff = (homeStrength.overall + 1.6) - awayStrength.overall;
    _lastDiff = diff;
    final homeFull = (1.40 * exp(diff * 0.045)).clamp(0.35, 3.8).toDouble();
    final awayFull = (1.15 * exp(-diff * 0.045)).clamp(0.25, 3.2).toDouble();
    final halfShare = firstHalf ? 0.46 : 0.54;
    final homeLambda = homeFull * halfShare;
    final awayLambda = awayFull * halfShare;
    _home.lambdaTotal += homeLambda;
    _away.lambdaTotal += awayLambda;

    final halfEvents = <MatchEvent>[];
    final homeGoals = MatchEngine._poisson(_rng, homeLambda);
    final awayGoals = MatchEngine._poisson(_rng, awayLambda);
    for (var i = 0; i < homeGoals; i++) {
      halfEvents.add(_createGoalEvent(_home, _randomMinute(fromMinute, toMinute)));
    }
    for (var i = 0; i < awayGoals; i++) {
      halfEvents.add(_createGoalEvent(_away, _randomMinute(fromMinute, toMinute)));
    }

    void addCardsAndInjuries(_LiveTeam team) {
      final roll = _rng.nextDouble();
      var yellows = 0;
      if (roll >= 0.42) {
        if (roll < 0.75) {
          yellows = 1;
        } else if (roll < 0.91) {
          yellows = 2;
        } else if (roll < 0.97) {
          yellows = 3;
        } else {
          yellows = 4;
        }
      }
      for (var i = 0; i < yellows; i++) {
        final picked = team.lineup.players[_rng.nextInt(team.lineup.players.length)];
        _yellowCount[picked.player.id] = (_yellowCount[picked.player.id] ?? 0) + 1;
        team.yellowCards++;
        final minute = _randomMinute(fromMinute, toMinute);
        halfEvents.add(MatchEvent(
          minute: minute,
          type: MatchEventType.yellowCard,
          clubId: team.club.id,
          playerId: picked.player.id,
          playerName: picked.player.shortName,
          text: 'Жёлтая карточка: ${picked.player.shortName} (${team.club.name})',
        ));
      }
      if (_rng.nextDouble() < 0.0275) {
        final picked = team.lineup.players[_rng.nextInt(team.lineup.players.length)];
        _redCount[picked.player.id] = (_redCount[picked.player.id] ?? 0) + 1;
        team.redCards++;
        final minute = _randomMinute(fromMinute, toMinute);
        halfEvents.add(MatchEvent(
          minute: minute,
          type: MatchEventType.redCard,
          clubId: team.club.id,
          playerId: picked.player.id,
          playerName: picked.player.shortName,
          text: 'Красная карточка: ${picked.player.shortName} (${team.club.name})',
        ));
      }
      if (_rng.nextDouble() < 0.07) {
        final picked = team.lineup.players[_rng.nextInt(team.lineup.players.length)];
        final weeks = 1 + _rng.nextInt(4);
        team.injuries++;
        final minute = _randomMinute(fromMinute, toMinute);
        halfEvents.add(MatchEvent(
          minute: minute,
          type: MatchEventType.injury,
          clubId: team.club.id,
          playerId: picked.player.id,
          playerName: picked.player.shortName,
          weeks: weeks,
          text: 'Травма: ${picked.player.shortName} (${team.club.name}) — выбыл на $weeks нед.',
        ));
      }
    }

    addCardsAndInjuries(_home);
    addCardsAndInjuries(_away);
    halfEvents.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.type.index.compareTo(b.type.index);
    });
    _events.addAll(halfEvents);

    // Вынужденные замены травмированных.
    for (final team in [_home, _away]) {
      _applyForcedInjurySubs(team, toMinute);
    }
    // Плановые замены во втором тайме (для обеих команд; у пользователя —
    // если он не исчерпал лимит заменами в перерыве).
    if (!firstHalf) {
      for (final team in [_home, _away]) {
        _applyPlannedSubs(team);
      }
    }
  }

  int _randomMinute(int from, int to) {
    if (to <= from) return from;
    return from + _rng.nextInt(to - from + 1);
  }

  MatchEvent _createGoalEvent(_LiveTeam team, int minute) {
    final scorer = MatchEngine._pickScorer(_rng, team.lineup.players);
    final hasAssist = _rng.nextDouble() < 0.68;
    _LineupPlayer? assister;
    if (hasAssist) {
      final candidates = team.lineup.players.where((p) => p.player.id != scorer.player.id).toList(growable: false);
      if (candidates.isNotEmpty) {
        assister = MatchEngine._pickAssister(_rng, candidates);
      }
    }
    _goalCount[scorer.player.id] = (_goalCount[scorer.player.id] ?? 0) + 1;
    team.goals++;
    var text = "$minute' ГОЛ! ${scorer.player.shortName} (${team.club.name})";
    if (assister != null) {
      _assistCount[assister.player.id] = (_assistCount[assister.player.id] ?? 0) + 1;
      text += ', ассист — ${assister.player.shortName}';
    }
    return MatchEvent(
      minute: minute,
      type: MatchEventType.goal,
      clubId: team.club.id,
      playerId: scorer.player.id,
      playerName: scorer.player.shortName,
      assistPlayerId: assister?.player.id,
      assistName: assister?.player.shortName,
      text: text,
    );
  }

  void _makeSub(_LiveTeam team, _LineupPlayer out, int minute) {
    if (team.subsMade >= 5) return;
    final incoming = team.nextBenchCandidate();
    if (incoming == null) return;
    team.usedIn.add(incoming.player.id);
    team.subsMade++;
    team.lineup = _Lineup([
      for (final item in team.lineup.players) item.player.id == out.player.id ? incoming : item,
    ]);
    final subMinute = minute.clamp(1, 90);
    _events.add(MatchEvent(
      minute: subMinute,
      type: MatchEventType.substitution,
      clubId: team.club.id,
      playerId: out.player.id,
      playerName: out.player.shortName,
      playerInId: incoming.player.id,
      playerInName: incoming.player.shortName,
      text: "$subMinute' Замена: ${out.player.shortName} → ${incoming.player.shortName} (${team.club.name})",
    ));
  }

  void _applyForcedInjurySubs(_LiveTeam team, int toMinute) {
    for (final event in List<MatchEvent>.of(_events)) {
      if (event.type != MatchEventType.injury || event.clubId != team.club.id || event.playerId == null) continue;
      _LineupPlayer? out;
      for (final item in team.lineup.players) {
        if (item.player.id == event.playerId) {
          out = item;
          break;
        }
      }
      if (out == null) continue;
      final subMinute = (event.minute + 1).clamp(1, toMinute);
      _makeSub(team, out, subMinute);
    }
  }

  void _applyPlannedSubs(_LiveTeam team) {
    for (final minute in const [62, 70, 78]) {
      if (team.subsMade >= 5) break;
      final candidates = team.lineup.players
          .where((item) => (_redCount[item.player.id] ?? 0) == 0)
          .toList();
      if (candidates.isEmpty) break;
      final outfield = candidates.where((item) => item.role != 'GK').toList();
      final pool = outfield.isNotEmpty ? outfield : candidates;
      pool.sort((a, b) {
        final fitA = state.players[a.player.id]?.fitness ?? 100;
        final fitB = state.players[b.player.id]?.fitness ?? 100;
        final byFitness = fitA.compareTo(fitB);
        if (byFitness != 0) return byFitness;
        return a.player.overall.compareTo(b.player.overall);
      });
      _makeSub(team, pool.first, minute);
    }
  }

  void _sortEvents() {
    _events.sort((a, b) {
      final byMinute = a.minute.compareTo(b.minute);
      if (byMinute != 0) return byMinute;
      return a.type.index.compareTo(b.type.index);
    });
  }

  MatchReport _buildReport() {
    final statsRng = Random(stableHash('live_stats|${fixture.id}|${state.season}'));
    final stats = MatchEngine._buildStats(
      rng: statsRng,
      diff: _lastDiff,
      homeLambda: _home.lambdaTotal,
      awayLambda: _away.lambdaTotal,
      homeGoals: _home.goals,
      awayGoals: _away.goals,
      homeYellow: _home.yellowCards,
      awayYellow: _away.yellowCards,
      homeRed: _home.redCards,
      awayRed: _away.redCards,
      homeInjuries: _home.injuries,
      awayInjuries: _away.injuries,
    );

    final ratingRng = Random(stableHash('live_ratings|${fixture.id}|${state.season}'));
    final ratings = <String, double>{};
    String? motmPlayerId;
    String? motmPlayerName;
    void rateTeam(_LiveTeam team, int goalsFor, int goalsAgainst) {
      final resultBonus = goalsFor > goalsAgainst ? 0.4 : (goalsFor == goalsAgainst ? 0.0 : -0.35);
      final rated = <_LineupPlayer>[...team.startingLineup];
      for (final candidate in team.bench) {
        if (team.usedIn.contains(candidate.player.id)) rated.add(candidate);
      }
      for (final item in rated) {
        final id = item.player.id;
        double value = 6.2 + resultBonus;
        value += (_goalCount[id] ?? 0) * 1.1;
        value += (_assistCount[id] ?? 0) * 0.55;
        value -= (_yellowCount[id] ?? 0) * 0.2;
        value -= (_redCount[id] ?? 0) * 1.2;
        if (goalsAgainst == 0 && item.role == 'GK') value += 0.5;
        if (goalsAgainst == 0 && item.role == 'DEF') value += 0.3;
        if (item.role == 'GK') value -= goalsAgainst * 0.15;
        if (item.role == 'DEF') value -= goalsAgainst * 0.08;
        value += ratingRng.nextDouble() * 0.8 - 0.35;
        ratings[id] = (value.clamp(4.5, 9.9) * 10).round() / 10.0;
      }
    }

    rateTeam(_home, _home.goals, _away.goals);
    rateTeam(_away, _away.goals, _home.goals);
    var best = -1.0;
    for (final entry in ratings.entries) {
      if (entry.value > best) {
        best = entry.value;
        motmPlayerId = entry.key;
      }
    }
    if (motmPlayerId != null) {
      motmPlayerName = data.playerById(motmPlayerId)?.shortName;
    }

    return MatchReport(
      fixtureId: fixture.id,
      homeClubId: homeClub.id,
      awayClubId: awayClub.id,
      homeClubName: homeClub.name,
      awayClubName: awayClub.name,
      homeScore: _home.goals,
      awayScore: _away.goals,
      events: List.unmodifiable(_events),
      stats: stats,
      ratings: Map.unmodifiable(ratings),
      homeLineup: _home.startingLineup.map((p) => p.player.id).toList(growable: false),
      awayLineup: _away.startingLineup.map((p) => p.player.id).toList(growable: false),
      motmPlayerId: motmPlayerId,
      motmPlayerName: motmPlayerName,
      detailed: true,
    );
  }
}
