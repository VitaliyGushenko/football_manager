import 'dart:math';

import '../models/career_state.dart';
import '../models/club.dart';
import '../models/game_data.dart';
import '../models/hash.dart';
import '../models/nationality.dart';
import '../models/player.dart';
import '../transfer/transfer_engine.dart';
import 'pyramid_engine.dart';
import 'value_estimator.dart';

/// Ежегодный выпуск академий: по 1–2 молодых игрока в каждый клуб.
/// Поддерживает поколения игроков в многолетней карьере.
class YouthEngine {
  const YouthEngine._();

  static const List<String> _outfieldKeys = [
    'finishing', 'passing', 'dribbling', 'firstTouch', 'crossing', 'tackling', 'marking',
    'heading', 'technique', 'longShots', 'anticipation', 'composure', 'concentration',
    'decisions', 'determination', 'offTheBall', 'positioning', 'teamwork', 'vision',
    'acceleration', 'pace', 'stamina', 'strength', 'agility', 'balance',
  ];

  static const List<String> _goalkeepingKeys = [
    'reflexes', 'handling', 'oneOnOnes', 'aerialReach', 'commandOfArea',
    'kicking', 'rushingOut', 'communication', 'throwing',
  ];

  /// Смещения ключевых атрибутов относительно overall по амплуа.
  static const Map<String, Map<String, int>> _roleOffsets = {
    'CB': {'marking': 5, 'tackling': 5, 'heading': 4, 'positioning': 4, 'strength': 4, 'anticipation': 3, 'concentration': 2, 'pace': -3, 'acceleration': -3, 'passing': -2, 'dribbling': -4},
    'LB': {'tackling': 2, 'marking': 1, 'crossing': 3, 'pace': 3, 'acceleration': 2, 'stamina': 3, 'positioning': 1, 'finishing': -4, 'heading': -2},
    'RB': {'tackling': 2, 'marking': 1, 'crossing': 3, 'pace': 3, 'acceleration': 2, 'stamina': 3, 'positioning': 1, 'finishing': -4, 'heading': -2},
    'DM': {'tackling': 4, 'positioning': 3, 'anticipation': 2, 'passing': 1, 'stamina': 3, 'strength': 2, 'decisions': 1, 'finishing': -4, 'dribbling': -2},
    'CM': {'passing': 4, 'vision': 3, 'technique': 2, 'decisions': 2, 'firstTouch': 2, 'stamina': 3, 'teamwork': 2, 'finishing': -1},
    'AM': {'passing': 3, 'vision': 4, 'technique': 3, 'firstTouch': 3, 'dribbling': 2, 'finishing': 1, 'offTheBall': 2, 'tackling': -4, 'marking': -4},
    'LW': {'dribbling': 5, 'pace': 4, 'acceleration': 4, 'crossing': 3, 'technique': 2, 'finishing': 1, 'offTheBall': 1, 'tackling': -4, 'marking': -4, 'heading': -3},
    'RW': {'dribbling': 5, 'pace': 4, 'acceleration': 4, 'crossing': 3, 'technique': 2, 'finishing': 1, 'offTheBall': 1, 'tackling': -4, 'marking': -4, 'heading': -3},
    'ST': {'finishing': 6, 'offTheBall': 4, 'composure': 3, 'heading': 2, 'acceleration': 1, 'pace': 1, 'strength': 1, 'passing': -3, 'tackling': -5, 'marking': -5},
  };

  static const Map<String, int> _goalkeeperOffsets = {
    'reflexes': 4, 'handling': 2, 'oneOnOnes': 1, 'aerialReach': 2, 'commandOfArea': 1,
    'kicking': -2, 'rushingOut': -1, 'communication': 0, 'throwing': -2,
  };

  static const Map<String, (List<String>, List<String>)> _namesByCountry = {
    'ENG': (
      ['Jack', 'Harry', 'Oliver', 'George', 'Charlie', 'Jacob', 'Thomas', 'Alfie', 'Leo', 'Oscar', 'Archie', 'Freddie', 'Ethan', 'Noah', 'Max', 'Sam'],
      ['Smith', 'Jones', 'Taylor', 'Brown', 'Wilson', 'Evans', 'Thomas', 'Roberts', 'Walker', 'Wright', 'Robinson', 'Thompson', 'Hughes', 'Edwards', 'Green', 'Hall'],
    ),
    'ESP': (
      ['Pablo', 'Alvaro', 'Hugo', 'Mateo', 'Daniel', 'Adrian', 'Iker', 'Marco', 'Nico', 'Sergio', 'Javier', 'Diego', 'Lucas', 'Martin', 'Alejandro', 'Bruno'],
      ['Garcia', 'Lopez', 'Martinez', 'Sanchez', 'Perez', 'Gomez', 'Ruiz', 'Diaz', 'Moreno', 'Alvarez', 'Romero', 'Navarro', 'Torres', 'Dominguez', 'Vazquez', 'Serrano'],
    ),
    'GER': (
      ['Leon', 'Finn', 'Jonas', 'Lukas', 'Elias', 'Noah', 'Felix', 'Julian', 'Tim', 'Niklas', 'Moritz', 'Jannik', 'Emil', 'Paul', 'Oskar', 'Maximilian'],
      ['Muller', 'Schmidt', 'Schneider', 'Fischer', 'Weber', 'Meyer', 'Wagner', 'Becker', 'Hoffmann', 'Schulz', 'Koch', 'Richter', 'Klein', 'Wolf', 'Neumann', 'Schwarz'],
    ),
    'FRA': (
      ['Hugo', 'Gabriel', 'Louis', 'Raphael', 'Arthur', 'Jules', 'Adam', 'Lucas', 'Theo', 'Nathan', 'Enzo', 'Mathis', 'Noe', 'Ethan', 'Paul', 'Antoine'],
      ['Martin', 'Bernard', 'Dubois', 'Robert', 'Richard', 'Petit', 'Durand', 'Leroy', 'Moreau', 'Simon', 'Laurent', 'Lefebvre', 'Michel', 'Garcia', 'David', 'Bertrand'],
    ),
    'ITA': (
      ['Lorenzo', 'Francesco', 'Alessandro', 'Matteo', 'Leonardo', 'Tommaso', 'Riccardo', 'Gabriele', 'Edoardo', 'Nicolo', 'Pietro', 'Marco', 'Luca', 'Davide', 'Andrea', 'Simone'],
      ['Rossi', 'Russo', 'Ferrari', 'Esposito', 'Bianchi', 'Romano', 'Colombo', 'Ricci', 'Marino', 'Greco', 'Bruno', 'Gallo', 'Conti', 'Costa', 'Mancini', 'Lombardi'],
    ),
    'POR': (
      ['Joao', 'Tiago', 'Diogo', 'Ruben', 'Francisco', 'Pedro', 'Andre', 'Goncalo', 'Rafael', 'Bruno', 'Miguel', 'Duarte', 'Vasco', 'Nuno', 'Afonso', 'Martim'],
      ['Silva', 'Santos', 'Ferreira', 'Pereira', 'Oliveira', 'Costa', 'Rodrigues', 'Martins', 'Sousa', 'Fernandes', 'Goncalves', 'Gomes', 'Lopes', 'Marques', 'Almeida', 'Ribeiro'],
    ),
    'NED': (
      ['Daan', 'Sem', 'Lars', 'Bram', 'Thijs', 'Jesse', 'Luuk', 'Stijn', 'Finn', 'Milan', 'Ruben', 'Noah', 'Jens', 'Ties', 'Teun', 'Joris'],
      ['de Vries', 'van Dijk', 'Bakker', 'Janssen', 'Visser', 'Smit', 'Meijer', 'de Boer', 'Mulder', 'de Groot', 'Bos', 'Vos', 'Peters', 'Hendriks', 'van Leeuwen', 'Dekker'],
    ),
    'BEL': (
      ['Arthur', 'Noah', 'Louis', 'Lucas', 'Liam', 'Milan', 'Victor', 'Hugo', 'Emile', 'Jules', 'Wout', 'Senne', 'Lars', 'Matteo', 'Niels', 'Thibaut'],
      ['Peeters', 'Janssens', 'Maes', 'Jacobs', 'Mertens', 'Willems', 'Claes', 'Goossens', 'Wouters', 'De Smet', 'Lambert', 'Dupont', 'Martens', 'Claessens', 'Vermeulen', 'Verhoeven'],
    ),
    'TUR': (
      ['Mehmet', 'Emre', 'Mert', 'Kerem', 'Yusuf', 'Berkay', 'Cengiz', 'Hakan', 'Arda', 'Ozan', 'Umut', 'Furkan', 'Efe', 'Baran', 'Kaan', 'Ege'],
      ['Yilmaz', 'Kaya', 'Demir', 'Sahin', 'Celik', 'Yildiz', 'Yildirim', 'Ozturk', 'Aydin', 'Ozdemir', 'Arslan', 'Dogan', 'Kilic', 'Aslan', 'Cetin', 'Kara'],
    ),
    'AUT': (
      ['Lukas', 'David', 'Philipp', 'Christoph', 'Marcel', 'Stefan', 'Leon', 'Florian', 'Fabian', 'Tobias', 'Julian', 'Maximilian', 'Elias', 'Paul', 'Matthias', 'Manuel'],
      ['Gruber', 'Huber', 'Bauer', 'Wagner', 'Muller', 'Pichler', 'Steiner', 'Moser', 'Mayer', 'Hofer', 'Leitner', 'Berger', 'Fuchs', 'Eder', 'Fischer', 'Schmid'],
    ),
    'SCO': (
      ['Callum', 'Lewis', 'Ryan', 'Finlay', 'Scott', 'Euan', 'Kieran', 'Fraser', 'Jamie', 'Liam', 'Ross', 'Grant', 'Callan', 'Robbie', 'Duncan', 'Angus'],
      ['Smith', 'Brown', 'Wilson', 'Campbell', 'Stewart', 'Robertson', 'Thomson', 'Anderson', 'Murray', 'MacDonald', 'Fraser', 'Reid', 'Clark', 'Paterson', 'Morrison', 'Watson'],
    ),
  };

  static const Map<String, (String, String)> _nationalityNames = {
    'ENG': ('England', 'Англия'),
    'ESP': ('Spain', 'Испания'),
    'GER': ('Germany', 'Германия'),
    'FRA': ('France', 'Франция'),
    'ITA': ('Italy', 'Италия'),
    'POR': ('Portugal', 'Португалия'),
    'NED': ('Netherlands', 'Нидерланды'),
    'BEL': ('Belgium', 'Бельгия'),
    'TUR': ('Türkiye', 'Турция'),
    'AUT': ('Austria', 'Австрия'),
    'SCO': ('Scotland', 'Шотландия'),
  };

  static const Map<String, String> _nationalityIso3 = {
    'ENG': 'GBR',
    'SCO': 'GBR',
  };

  /// Проводит выпуск академий перед стартом нового сезона.
  static List<Player> conductIntake({
    required GameData data,
    required CareerState state,
    required String season,
    required int startYear,
  }) {
    final created = <Player>[];
    final squadSizes = <String, int>{};
    final groupCounts = <String, Map<String, int>>{};
    for (final entry in state.players.entries) {
      final clubId = entry.value.clubId;
      if (clubId == null) continue;
      final player = data.playerById(entry.key);
      if (player == null) continue;
      squadSizes[clubId] = (squadSizes[clubId] ?? 0) + 1;
      final groups = groupCounts.putIfAbsent(clubId, () => <String, int>{});
      groups[player.positionGroup] = (groups[player.positionGroup] ?? 0) + 1;
    }

    final arrivalIndex = TransferEngine.permanentArrivalIndex(state);
    final seasonCode = season.replaceAll('/', '');
    for (final club in data.clubs) {
      if (PyramidEngine.isDormantPoolClub(data, club.id)) continue;
      final rng = Random(stableHash('youth|${club.id}|$season|${state.careerSeed}'));
      final academyLevel = state.clubState(club.id)?.academyLevel ?? 1;
      final academyBonus = academyLevel - 1;
      // Число выпускников зависит от репутации клуба и уровня академии:
      // скромные клубы с базовой академией получают 1 игрока за сезон,
      // середняки и клубы с улучшенной академией — 2, гранды — иногда 3.
      // Это сдерживает ежегодный приток ~590 новичков и инфляцию талантов.
      var desired = 1;
      if (club.reputation >= 62 || academyBonus >= 1) desired = 2;
      if (club.reputation >= 74) {
        final thirdChance = (club.reputation >= 82 ? 0.16 : 0.06) + 0.025 * academyBonus;
        if (rng.nextDouble() < thirdChance) desired = 3;
      }
      var freeSlots = max(0, TransferEngine.maxSquadSize - (squadSizes[club.id] ?? 0));
      // Академия выпускает 2–3 игрока за сезон; под них освобождаются места
      // за счёт наименее нужных игроков роста (21+), не входящих в минимум.
      while (freeSlots < desired) {
        if (!_makeRoomForGraduate(data, state, club.id, rng, arrivalIndex)) break;
        freeSlots++;
      }
      final count = min(desired, freeSlots);
      if (count <= 0) continue;

      for (var i = 0; i < count; i++) {
        final groups = groupCounts.putIfAbsent(club.id, () => <String, int>{});
        final group = _pickGroup(rng, groups);
        final primaryPosition = _pickPosition(rng, group);
        final age = 16 + rng.nextInt(3);
        final baseOverall = (45 + (club.reputation - 48) * 0.30 + rng.nextInt(8) + academyBonus * 0.7)
            .round()
            .clamp(42, 72);
        final basePotentialCap = min(92, 89 + academyBonus * 2);
        final basePotential = min(
          basePotentialCap,
          baseOverall + 6 + rng.nextInt(20) + (club.reputation >= 82 ? 2 : 0) + academyBonus * 2,
        );

        // Редкие вундеркинды топ-академий: сразу близки к основе и способны
        // выйти на 85+ в 18–20 лет. Обычные таланты — чуть выше среднего.
        final wonderChance = club.reputation < 78
            ? 0.0
            : (0.002 + max(0, club.reputation - 78) * 0.0007 + academyBonus * 0.002).clamp(0.0, 0.02);
        final isWonderkid = rng.nextDouble() < wonderChance;
        final highlightChance = club.reputation < 66
            ? 0.01
            : (0.015 + max(0, club.reputation - 66) * 0.0006 + academyBonus * 0.006).clamp(0.01, 0.05);
        final isHighlight = !isWonderkid && rng.nextDouble() < highlightChance;

        final int overall;
        final int potential;
        if (isWonderkid) {
          overall = (76 + rng.nextInt(6) + (academyBonus >= 3 ? 1 : 0)).clamp(76, 83);
          potential = max(overall + 5, 88 + rng.nextInt(6)).clamp(88, 95);
        } else if (isHighlight) {
          overall = min(78, baseOverall + 2 + rng.nextInt(4) + (academyBonus >= 2 ? 1 : 0));
          potential = min(92, basePotential + 2 + rng.nextInt(4));
        } else {
          overall = baseOverall;
          potential = basePotential;
        }
        final positionGroup = _groupOf(primaryPosition);
        final attributes = _buildAttributes(rng, primaryPosition, overall);
        final goalkeeping = positionGroup == 'GK' ? _buildGoalkeeping(rng, overall) : <String, int>{};

        final countryCode = _namesByCountry.containsKey(club.country) ? club.country : 'ENG';
        final (firstNames, lastNames) = _namesByCountry[countryCode]!;
        final first = firstNames[rng.nextInt(firstNames.length)];
        final last = lastNames[rng.nextInt(lastNames.length)];
        final (natName, natNameRu) = _nationalityNames[countryCode]!;
        final natIso3 = _nationalityIso3[countryCode] ?? countryCode;
        final nationality = Nationality(name: natName, nameRu: natNameRu, iso3: natIso3);

        final isGoalkeeper = primaryPosition == 'GK';
        final heightCm = isGoalkeeper
            ? 183 + rng.nextInt(16)
            : (positionGroup == 'DEF' || primaryPosition == 'ST' ? 176 + rng.nextInt(19) : 168 + rng.nextInt(21));
        final weightKg = isGoalkeeper
            ? 76 + rng.nextInt(16)
            : 60 + ((heightCm - 160) * 0.55).round() + rng.nextInt(7);
        final preferredFoot = rng.nextDouble() < (isGoalkeeper ? 0.16 : 0.22) ? 'left' : 'right';
        final month = 1 + rng.nextInt(9);
        final day = 1 + rng.nextInt(28);
        final year = startYear - age;
        final dateOfBirth = '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
        final usedNumbers = <int>{};
        for (final entry in state.players.entries) {
          if (entry.value.clubId == club.id && entry.value.squadNumber != null) {
            usedNumbers.add(entry.value.squadNumber!);
          }
        }
        var squadNumber = 99;
        for (var n = 30; n <= 99; n++) {
          if (!usedNumbers.contains(n)) {
            squadNumber = n;
            break;
          }
        }
        final contractUntil = '${startYear + 3 + rng.nextInt(2)}-06-30';
        final wage = max(1000, estimateWeeklyWage(overall, age));
        final value = estimateMarketValue(overall, potential, age);
        final player = Player(
          id: 'player:youth_${seasonCode}_${club.id.replaceFirst('club:', '')}_${i + 1}',
          sourceId: null,
          name: '$first $last',
          shortName: '$first ${last[0]}.',
          nationality: nationality,
          age: age,
          dateOfBirth: dateOfBirth,
          heightCm: heightCm,
          weightKg: weightKg,
          preferredFoot: preferredFoot,
          positions: [primaryPosition],
          primaryPosition: primaryPosition,
          overall: overall,
          potential: potential,
          attributes: attributes,
          goalkeeping: goalkeeping,
          marketValueEur: value,
          weeklyWageEur: wage,
          contractUntil: contractUntil,
          morale: 65,
          fitness: 100,
          form: 0,
          isGenerated: true,
          isLoanedIn: false,
          squadNumber: squadNumber,
          clubId: club.id,
        );
        data.registerPlayer(player, club.leagueId);
        state.players[player.id] = PlayerState(
          clubId: club.id,
          squadNumber: squadNumber,
          morale: 65,
          fitness: 100,
          form: 0,
          injuryWeeks: 0,
          suspensionMatches: 0,
          contractUntil: contractUntil,
          weeklyWageEur: wage,
          marketValueEur: value,
          yellowCards: 0,
          goals: 0,
          assists: 0,
          appearances: 0,
          isYouth: true,
          seasonStartOverall: overall,
          seasonStartPotential: potential,
          seasonStartMarketValueEur: value,
        );
        state.newPlayers.add(player);
        created.add(player);
        squadSizes[club.id] = (squadSizes[club.id] ?? 0) + 1;
        groups[positionGroup] = (groups[positionGroup] ?? 0) + 1;
      }
    }
    return created;
  }

  /// Экстренное пополнение заявки: если в пуле нет ни одного доступного
  /// свободного агента, клуб получает молодого игрока из академии на
  /// минимальном контракте. Детерминирован по клубу, дате и состоянию.
  static Player createEmergencyPlayer({
    required GameData data,
    required CareerState state,
    required Club club,
    required String positionGroup,
    required DateTime date,
  }) {
    final seed = stableHash(
      'emergency|${club.id}|$positionGroup|${isoDate(date)}|${state.players.length}|${state.careerSeed}',
    );
    final rng = Random(seed);
    final position = _pickPosition(rng, positionGroup);
    final age = 18 + rng.nextInt(3);
    final base = (48 + (club.reputation - 48) * 0.22).round().clamp(46, 64);
    final overall = (base + rng.nextInt(5) - 2).clamp(42, 68);
    final potential = min(90, overall + 8 + rng.nextInt(14));
    final attributes = _buildAttributes(rng, position, overall);
    final goalkeeping = positionGroup == 'GK' ? _buildGoalkeeping(rng, overall) : <String, int>{};
    final countryCode = _namesByCountry.containsKey(club.country) ? club.country : 'ENG';
    final (firstNames, lastNames) = _namesByCountry[countryCode]!;
    final (natName, natNameRu) = _nationalityNames[countryCode]!;
    final natIso3 = _nationalityIso3[countryCode] ?? countryCode;
    final first = firstNames[rng.nextInt(firstNames.length)];
    final last = lastNames[rng.nextInt(lastNames.length)];
    final isGoalkeeper = position == 'GK';
    final heightCm = isGoalkeeper
        ? 183 + rng.nextInt(14)
        : (positionGroup == 'DEF' || position == 'ST'
            ? 176 + rng.nextInt(18)
            : 168 + rng.nextInt(20));
    final weightKg = isGoalkeeper
        ? 76 + rng.nextInt(15)
        : 60 + ((heightCm - 160) * 0.55).round() + rng.nextInt(6);
    final usedNumbers = <int>{
      for (final entry in state.players.entries)
        if (entry.value.clubId == club.id && entry.value.squadNumber != null)
          entry.value.squadNumber!,
    };
    var squadNumber = 99;
    for (var n = 30; n <= 99; n++) {
      if (!usedNumbers.contains(n)) {
        squadNumber = n;
        break;
      }
    }
    final contractUntil = '${date.year + 2}-06-30';
    final wage = max(1000, estimateWeeklyWage(overall, age));
    final value = estimateMarketValue(overall, potential, age);
    final clubSlug = club.id.replaceFirst('club:', '');
    var playerId = 'player:emergency_${clubSlug}_${state.players.length}';
    var suffix = 0;
    while (data.playerById(playerId) != null || state.players.containsKey(playerId)) {
      suffix++;
      playerId = 'player:emergency_${clubSlug}_${state.players.length}_$suffix';
    }
    final player = Player(
      id: playerId,
      sourceId: null,
      name: '$first $last',
      shortName: '$first ${last[0]}.',
      nationality: Nationality(name: natName, nameRu: natNameRu, iso3: natIso3),
      age: age,
      dateOfBirth: '${date.year - age}-01-01',
      heightCm: heightCm,
      weightKg: weightKg,
      preferredFoot: rng.nextDouble() < 0.2 ? 'left' : 'right',
      positions: [position],
      primaryPosition: position,
      overall: overall,
      potential: potential,
      attributes: attributes,
      goalkeeping: goalkeeping,
      marketValueEur: value,
      weeklyWageEur: wage,
      contractUntil: contractUntil,
      morale: 65,
      fitness: 100,
      form: 0,
      isGenerated: true,
      isLoanedIn: false,
      squadNumber: squadNumber,
      clubId: club.id,
    );
    data.registerPlayer(player, club.leagueId);
    state.players[player.id] = PlayerState(
      clubId: club.id,
      squadNumber: squadNumber,
      morale: 65,
      fitness: 100,
      form: 0,
      injuryWeeks: 0,
      suspensionMatches: 0,
      contractUntil: contractUntil,
      weeklyWageEur: wage,
      marketValueEur: value,
      yellowCards: 0,
      goals: 0,
      assists: 0,
      appearances: 0,
      isYouth: false,
      seasonStartOverall: overall,
      seasonStartPotential: potential,
      seasonStartMarketValueEur: value,
    );
    state.newPlayers.add(player);
    return player;
  }

  /// Генерирует стартовый состав клуба нижнего дивизиона (20 игроков:
  /// 2 вратаря, 6 защитников, 7 полузащитников, 5 форвардов). Используется
  /// PyramidEngine для клубов, поднимающихся из пула нижних дивизионов.
  static List<Player> generateSquadForClub({
    required Club club,
    required int overall,
    required String season,
    required int seed,
  }) {
    final rng = Random(stableHash('pyramid_squad|${club.id}|$season|$seed'));
    final startYear = int.tryParse(season.split('/').first) ?? 2025;
    const groups = ['GK', 'GK', 'DEF', 'DEF', 'DEF', 'DEF', 'DEF', 'DEF', 'MID', 'MID', 'MID', 'MID', 'MID', 'MID', 'MID', 'FWD', 'FWD', 'FWD', 'FWD', 'FWD'];
    final countryCode = _namesByCountry.containsKey(club.country) ? club.country : 'ENG';
    final (firstNames, lastNames) = _namesByCountry[countryCode]!;
    final (natName, natNameRu) = _nationalityNames[countryCode]!;
    final natIso3 = _nationalityIso3[countryCode] ?? countryCode;
    final players = <Player>[];
    for (var i = 0; i < groups.length; i++) {
      final group = groups[i];
      final position = _pickPosition(rng, group);
      final age = 21 + rng.nextInt(9);
      final ovr = (overall + rng.nextInt(9) - 4).clamp(45, 84);
      final potential = min(91, ovr + 2 + rng.nextInt(8));
      final attrs = _buildAttributes(rng, position, ovr);
      final goalkeeping = group == 'GK' ? _buildGoalkeeping(rng, ovr) : <String, int>{};
      final first = firstNames[rng.nextInt(firstNames.length)];
      final last = lastNames[rng.nextInt(lastNames.length)];
      final isGoalkeeper = position == 'GK';
      final heightCm = isGoalkeeper
          ? 183 + rng.nextInt(16)
          : (group == 'DEF' || position == 'ST' ? 176 + rng.nextInt(19) : 168 + rng.nextInt(21));
      final weightKg = isGoalkeeper
          ? 76 + rng.nextInt(16)
          : 60 + ((heightCm - 160) * 0.55).round() + rng.nextInt(7);
      final birthYear = startYear - age;
      final month = 1 + rng.nextInt(12);
      final day = 1 + rng.nextInt(28);
      final contractUntil = '${startYear + 2 + rng.nextInt(4)}-06-30';
      players.add(Player(
        id: 'player:pyramid_${club.id.replaceFirst('club:', '')}_${i + 1}',
        sourceId: null,
        name: '$first $last',
        shortName: '$first ${last[0]}.',
        nationality: Nationality(name: natName, nameRu: natNameRu, iso3: natIso3),
        age: age,
        dateOfBirth: '$birthYear-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
        heightCm: heightCm,
        weightKg: weightKg,
        preferredFoot: rng.nextDouble() < (isGoalkeeper ? 0.16 : 0.22) ? 'left' : 'right',
        positions: [position],
        primaryPosition: position,
        overall: ovr,
        potential: potential,
        attributes: attrs,
        goalkeeping: goalkeeping,
        marketValueEur: estimateMarketValue(ovr, potential, age),
        weeklyWageEur: max(1000, estimateWeeklyWage(ovr, age)),
        contractUntil: contractUntil,
        morale: 65,
        fitness: 100,
        form: 0,
        isGenerated: true,
        isLoanedIn: false,
        squadNumber: i + 1,
        clubId: club.id,
      ));
    }
    return players;
  }

  /// Переводит выпускника академии из молодёжной команды в основной состав.
  static bool promote(CareerState state, String playerId) {
    final ps = state.players[playerId];
    if (ps == null || !ps.isYouth || ps.clubId == null || ps.clubId != state.clubId) return false;
    ps.isYouth = false;
    ps.addMorale(6);
    return true;
  }

  static List<String> youthSquad(CareerState state, String clubId) => [
        for (final entry in state.players.entries)
          if (entry.value.clubId == clubId && entry.value.isYouth) entry.key,
      ];

  static bool _makeRoomForGraduate(
    GameData data,
    CareerState state,
    String clubId,
    Random rng,
    Map<String, DateTime> arrivalIndex,
  ) {
    final roster = <Player>[];
    for (final entry in state.players.entries) {
      if (entry.value.clubId != clubId) continue;
      final player = data.playerById(entry.key);
      if (player != null) roster.add(player);
    }
    if (roster.isEmpty) return false;
    roster.sort((a, b) => a.overall.compareTo(b.overall));
    for (var pass = 0; pass < 2; pass++) {
      for (final player in roster) {
        final ps = state.players[player.id]!;
        if (ps.loanParentClubId != null || ps.isYouth) continue;
        if (player.age < 21) continue;
        if (pass == 0 &&
            !TransferEngine.minimumStayCompleted(
              arrival: arrivalIndex['${player.id}|$clubId'],
              now: state.date,
            )) {
          continue;
        }
        final group = player.positionGroup;
        final groupCount = roster.where((p) => p.positionGroup == group).length;
        final minKeep = group == 'GK' ? 3 : (TransferEngine.groupMin[group] ?? 0);
        if (groupCount <= minKeep) continue;
        ps.clubId = null;
        data.reassignPlayer(player.id, null);
        ps.squadNumber = null;
        ps.contractUntil = isoDate(state.date);
        ps.loanParentClubId = null;
        ps.loanEndDate = null;
        ps.promisedRole = null;
        ps.unfulfilledPromiseMatches = 0;
        state.individualPrograms.remove(player.id);
        state.pairCohesion.removeWhere(
          (key, _) =>
              key.startsWith('${player.id}|') || key.endsWith('|${player.id}'),
        );
        state.forgetPlayerTactics(player.id);
        state.transferListed.remove(player.id);
        state.loanListed.remove(player.id);
        state.incomingOffers.removeWhere(
          (offer) =>
              offer.playerId == player.id || offer.incomingPlayerId == player.id,
        );
        state.syncTransferOfferInbox();
        return true;
      }
    }
    return false;
  }

  static String _pickGroup(Random rng, Map<String, int> groups) {
    for (final entry in TransferEngine.groupMin.entries) {
      if ((groups[entry.key] ?? 0) < entry.value) return entry.key;
    }
    final roll = rng.nextDouble();
    final gkCount = groups['GK'] ?? 0;
    // Вратарей нужно держать в запасе глубже: 3 на клуб. Поэтому при двух
    // вратарях шанс выпуска голкипера заметно выше, чем у полевого.
    if (gkCount < 3) {
      if (roll < 0.14) return 'GK';
      if (roll < 0.48) return 'DEF';
      if (roll < 0.80) return 'MID';
      return 'FWD';
    }
    if (roll < 0.36) return 'DEF';
    if (roll < 0.72) return 'MID';
    return 'FWD';
  }

  static String _pickPosition(Random rng, String group) {
    switch (group) {
      case 'GK':
        return 'GK';
      case 'DEF':
        final roll = rng.nextDouble();
        return roll < 0.6 ? 'CB' : (roll < 0.8 ? 'LB' : 'RB');
      case 'MID':
        final roll = rng.nextDouble();
        return roll < 0.45 ? 'CM' : (roll < 0.70 ? 'DM' : 'AM');
      default:
        final roll = rng.nextDouble();
        return roll < 0.45 ? 'ST' : (roll < 0.725 ? 'LW' : 'RW');
    }
  }

  static String _groupOf(String position) {
    if (position == 'GK') return 'GK';
    if (const {'CB', 'LB', 'RB'}.contains(position)) return 'DEF';
    if (const {'DM', 'CM', 'AM'}.contains(position)) return 'MID';
    return 'FWD';
  }

  static Map<String, int> _buildAttributes(Random rng, String position, int overall) {
    final offsets = _roleOffsets[position] ?? const <String, int>{};
    final attrs = <String, int>{};
    for (final key in _outfieldKeys) {
      final offset = offsets[key] ?? (key == 'determination' ? 2 : -3);
      final value = overall + offset + rng.nextInt(4) - 1;
      attrs[key] = value.clamp(15, 95);
    }
    return attrs;
  }

  static Map<String, int> _buildGoalkeeping(Random rng, int overall) {
    final result = <String, int>{};
    for (final key in _goalkeepingKeys) {
      final offset = _goalkeeperOffsets[key] ?? 0;
      result[key] = (overall + offset + rng.nextInt(4) - 1).clamp(15, 95);
    }
    return result;
  }
}
