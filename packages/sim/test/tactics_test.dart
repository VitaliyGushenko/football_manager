import 'dart:convert';
import 'dart:io';

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:test/test.dart';

Directory _projectRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/assets/data/manifest.json').existsSync()) return dir;
    dir = dir.parent;
  }
  throw StateError('Не найден корень проекта');
}

Map<String, dynamic> _readJson(Directory root, String path) {
  return (jsonDecode(File('${root.path}/$path').readAsStringSync()) as Map).cast<String, dynamic>();
}

GameData _loadData(Directory root) {
  final manifest = _readJson(root, 'assets/data/manifest.json');
  final files = (manifest['files'] as Map).cast<String, dynamic>();
  final playersFiles = <String, Map<String, dynamic>>{};
  final fixturesFiles = <String, Map<String, dynamic>>{};
  (files['players'] as Map).forEach((key, value) {
    playersFiles[key.toString()] = _readJson(root, value.toString());
  });
  (files['fixtures'] as Map).forEach((key, value) {
    fixturesFiles[key.toString()] = _readJson(root, value.toString());
  });
  return GameData.fromJson(
    manifest: manifest,
    leaguesJson: _readJson(root, 'assets/data/leagues.json'),
    clubsJson: _readJson(root, 'assets/data/clubs.json'),
    playersJsonByFile: playersFiles,
    fixturesJsonByFile: fixturesFiles,
    freeAgentsJson: files['freeAgents'] == null ? null : _readJson(root, files['freeAgents'] as String),
  );
}

void main() {
  late Directory root;
  late GameData data;
  const arsenalId = 'club:eng_arsenal';
  const cityId = 'club:eng_manchester_city';

  setUpAll(() {
    root = _projectRoot();
    data = _loadData(root);
  });

  CareerState newCareer() {
    final state = CareerState.create(
      data: data,
      clubId: arsenalId,
      coachName: 'Тестовый тренер',
      coachNationality: 'Россия',
      coachAge: 35,
      careerSeed: 1,
    );
    // Для единообразия тестов используем схему с явными LW/CM/ST/RB/CB.
    state.formation = '4-3-3';
    return state;
  }

  ResolvedTacticalPlan resolveUser(CareerState state, TacticalPlan plan) => ResolvedTacticalPlan.resolve(
        data: data,
        state: state,
        clubId: arsenalId,
        plan: plan,
        useUserSelection: true,
      );

  ResolvedTacticalPlan resolveOpponent(CareerState state, {TacticalPlan? plan, String clubId = cityId}) {
    final club = data.clubById(clubId)!;
    return ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: clubId,
      plan: plan ?? OpponentPlanBuilder.forClub(club),
      useUserSelection: false,
    );
  }

  group('Геометрия поля и планы', () {
    test('15 зон, корректные границы и координаты слотов для всех формаций', () {
      expect(pitchZones, hasLength(15));
      expect(pitchZones.map((z) => z.id).toSet(), hasLength(15));
      expect(zoneForPoint(const PitchPoint(0.1, 0.5)), const PitchZone(PitchThird.defensive, PitchChannel.center));
      expect(zoneForPoint(const PitchPoint(0.5, 0.1)), const PitchZone(PitchThird.middle, PitchChannel.leftFlank));
      expect(zoneForPoint(const PitchPoint(0.9, 0.9)), const PitchZone(PitchThird.finalThird, PitchChannel.rightFlank));
      expect(pitchZoneById('f-C')?.third, PitchThird.finalThird);
      expect(const PitchPoint(0.2, 0.3).mirror(), const PitchPoint(0.8, 0.7));

      for (final formation in formationNames) {
        final slots = formationSlots[formation]!;
        final anchors = formationAnchors[formation]!;
        expect(anchors, hasLength(slots.length), reason: 'формация $formation');
        expect(slots, hasLength(11));
        for (final point in anchors) {
          expect(point.x, inInclusiveRange(0.0, 1.0));
          expect(point.y, inInclusiveRange(0.0, 1.0));
        }
        expect(channelForSlot(formation, 0), PitchChannel.center, reason: 'вратарь всегда в центре');
      }
      expect(sideForSlot('4-4-2', 5), -1); // LM
      expect(sideForSlot('4-4-2', 8), 1); // RM
    });

    test('пригодность позиций: естественная, смежная и вне позиции', () {
      final players = data.playersOfClub(arsenalId);
      final centreBack = players.firstWhere((p) => p.positions.contains('CB') || p.primaryPosition == 'CB');
      final striker = players.firstWhere((p) => p.primaryPosition == 'ST');
      expect(slotFamiliarity(positions: centreBack.positions, primaryPosition: centreBack.primaryPosition, slot: 'CB'), 1.0);
      expect(slotFamiliarity(positions: centreBack.positions, primaryPosition: centreBack.primaryPosition, slot: 'DM'),
          greaterThanOrEqualTo(0.82));
      expect(slotFamiliarity(positions: striker.positions, primaryPosition: striker.primaryPosition, slot: 'CB'), lessThan(0.8));
      expect(slotFamiliarity(positions: const ['GK'], primaryPosition: 'GK', slot: 'ST'), 0.5);
    });

    test('валидация плана ловит дубли, лишние и неуместные указания', () {
      final state = newCareer();
      final base = resolveUser(state, state.tacticalPlan).plan;
      expect(base.validate(), isEmpty);

      final duplicate = base.copyWith(bench: [base.lineup.first]);
      expect(duplicate.validate().map((i) => i.code), contains('benchStarter'));

      final slots = base.slots;
      final cbId = base.lineup[2];
      final cbSlot = slots[2];
      expect(cbSlot, 'CB');
      final ms = base.withInstruction(cbId, cbSlot, PlayerInstruction(IndividualInstruction.manMark, targetPlayerId: cbId));
      expect(ms.validate().map((i) => i.code), contains('manMarkSelf'));

      final raw = TacticalPlan(
        lineup: base.lineup,
        playerInstructions: {
          cbId: const [
            PlayerInstruction(IndividualInstruction.stayWide),
            PlayerInstruction(IndividualInstruction.shootMore),
            PlayerInstruction(IndividualInstruction.manMark, targetPlayerId: 'x'),
          ],
        },
      );
      final codes = raw.validate().map((i) => i.code).toList();
      expect(codes, contains('instructionCount'));
      expect(codes, contains('instructionSlot'));

      // Конструктор withInstruction сам отбрасывает недопустимое для слота.
      final filtered = base.withInstruction(cbId, cbSlot, const PlayerInstruction(IndividualInstruction.stayWide));
      expect(filtered.instructionsFor(cbId), isEmpty);
    });

    test('JSON плана и мягкое чтение неизвестных полей', () {
      final state = newCareer();
      final base = resolveUser(state, state.tacticalPlan).plan;
      final lw = base.slots.indexOf('LW');
      final lwId = base.lineup[lw];
      final plan = base
          .withInstruction(lwId, 'LW', const PlayerInstruction(IndividualInstruction.cutInside))
          .withDuty(lwId, PlayerDuty.support)
          .copyWith(defensiveLine: 0, attackFocus: 'left');
      final restored = TacticalPlan.fromJson(jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>);
      expect(restored.formation, plan.formation);
      expect(restored.attackFocus, 'left');
      expect(restored.defensiveLine, 0);
      expect(restored.dutyFor(lwId, 'LW'), PlayerDuty.support);
      expect(restored.instructionsFor(lwId), hasLength(1));
      expect(restored.instructionsFor(lwId).first.type, IndividualInstruction.cutInside);

      final dirty = Map<String, dynamic>.from(plan.toJson());
      dirty['attackFocus'] = 'куда-то';
      dirty['defensiveLine'] = 99;
      dirty['mentality'] = 'хаос';
      dirty['playerDuties'] = {lwId: 'unknown'};
      dirty['playerInstructions'] = {
        lwId: [
          {'type': 'teleport'},
          {'type': 'stayWide'},
          {'type': 'cutInside'},
          {'type': 'dribbleMore'},
        ],
      };
      final sanitized = TacticalPlan.fromJson(dirty);
      expect(sanitized.attackFocus, 'balanced');
      expect(sanitized.defensiveLine, 2);
      expect(sanitized.mentality, 'balanced');
      expect(sanitized.playerDuties, isEmpty);
      expect(sanitized.instructionsFor(lwId).map((i) => i.type),
          [IndividualInstruction.stayWide, IndividualInstruction.cutInside]);
    });
  });

  group('Сохранение v11 и совместимость', () {
    test('новые поля тактики сохраняются и восстанавливаются', () {
      final state = newCareer();
      final resolved = resolveUser(state, state.tacticalPlan);
      final plan = resolved.plan;
      final lwIndex = plan.slots.indexOf('LW');
      final lwId = plan.lineup[lwIndex];
      final stIndex = plan.slots.indexOf('ST');
      final stId = plan.lineup[stIndex];

      final edited = plan
          .withInstruction(lwId, 'LW', const PlayerInstruction(IndividualInstruction.stayWide))
          .withInstruction(stId, 'ST', const PlayerInstruction(IndividualInstruction.runsBehind))
          .withDuty(stId, PlayerDuty.support)
          .copyWith(defensiveLine: 2, attackFocus: 'right');
      state.applyTacticalPlan(edited);

      final restored = SaveCodec.decode(SaveCodec.encode(state));
      expect(restored.defensiveLine, 2);
      expect(restored.attackFocus, 'right');
      expect(restored.tacticalPlan.dutyFor(stId, 'ST'), PlayerDuty.support);
      expect(restored.tacticalPlan.instructionsFor(lwId).single.type, IndividualInstruction.stayWide);
      expect(restored.tacticalPlan.instructionsFor(stId).single.type, IndividualInstruction.runsBehind);
      expect(restored.lineup, edited.lineup);
      expect(restored.bench, edited.bench);
    });

    test('сейв v10 без новых полей читается с безопасными значениями по умолчанию', () {
      final state = newCareer();
      state.mentality = 'positive';
      final resolved = resolveUser(state, state.tacticalPlan);
      state.applyTacticalPlan(resolved.plan.copyWith(defensiveLine: 2, attackFocus: 'left'));
      final json = (jsonDecode(SaveCodec.encode(state)) as Map).cast<String, dynamic>();
      json['schemaVersion'] = 10;
      json.remove('defensiveLine');
      json.remove('attackFocus');
      json.remove('playerDuties');
      json.remove('playerInstructions');

      final migrated = SaveCodec.decodeMap(json);
      expect(SaveCodec.currentVersion, CareerState.schemaVersion);
      expect(migrated.defensiveLine, 1);
      expect(migrated.attackFocus, 'balanced');
      expect(migrated.playerDuties, isEmpty);
      expect(migrated.playerInstructions, isEmpty);
      expect(migrated.mentality, 'positive');
      expect(migrated.lineup, resolved.plan.lineup);
    });
  });

  group('Резолвер состава', () {
    test('пустой состав подбирается автоматически: 11 уникальных, вратарь, скамейка 7', () {
      final state = newCareer();
      final resolved = resolveUser(state, state.tacticalPlan);
      expect(resolved.autoFilled, isTrue);
      expect(resolved.slots, hasLength(11));
      expect(resolved.slots.map((s) => s.player.id).toSet(), hasLength(11));
      expect(resolved.slots.first.slot, 'GK');
      expect(resolved.hasNaturalGoalkeeper, isTrue);
      expect(resolved.bench, hasLength(7));
      expect(resolved.bench.map((p) => p.id).toSet().intersection(resolved.slots.map((s) => s.player.id).toSet()), isEmpty);
    });

    test('пользовательский состав сохраняет порядок по слотам', () {
      final state = newCareer();
      final auto = resolveUser(state, state.tacticalPlan).plan;
      final custom = TacticalPlan(
        formation: auto.formation,
        lineup: List<String>.of(auto.lineup),
        bench: auto.bench.take(5).toList(),
        mentality: 'attacking',
        defensiveLine: 2,
        attackFocus: 'right',
      );
      final resolved = resolveUser(state, custom);
      expect(resolved.autoFilled, isFalse);
      for (var i = 0; i < 11; i++) {
        expect(resolved.slots[i].player.id, auto.lineup[i]);
        expect(resolved.slots[i].slot, auto.slots[i]);
      }
      expect(resolved.slots.where((s) => s.duty == PlayerDuty.attack), isNotEmpty);
      expect(resolved.slots.where((s) => s.duty == PlayerDuty.defend), isNotEmpty);
    });

    test('невалидный состав (10 игроков) заменяется автоподбором', () {
      final state = newCareer();
      final auto = resolveUser(state, state.tacticalPlan).plan;
      final broken = TacticalPlan(lineup: auto.lineup.take(10).toList());
      final resolved = resolveUser(state, broken);
      expect(resolved.autoFilled, isTrue);
      expect(resolved.slots, hasLength(11));
    });

    test('игрок вне позиции получает меньшую пригодность и эффективность', () {
      final state = newCareer();
      final auto = resolveUser(state, state.tacticalPlan).plan;
      // Ставим форварда в слот центрального защитника (индекс 2 в 4-3-3).
      final stIndex = auto.slots.indexOf('ST');
      final cbIndex = auto.slots.indexOf('CB');
      final outOfPosition = List<String>.of(auto.lineup);
      final tmp = outOfPosition[cbIndex];
      outOfPosition[cbIndex] = outOfPosition[stIndex];
      outOfPosition[stIndex] = tmp;
      final resolved = resolveUser(state, auto.copyWith(lineup: outOfPosition));
      final moved = resolved.slots[cbIndex];
      expect(moved.slot, 'CB');
      expect(moved.familiarity, lessThan(0.8));
      expect(moved.fitFactor, lessThan(0.95));
      expect(moved.effectiveness, lessThan(1.0));
      // Игроки на естественных позициях имеют полный коэффициент пригодности.
      final natural = resolved.slots.firstWhere((s) => s.familiarity >= 0.99 && s.slot != 'GK');
      expect(natural.fitFactor, 1.0);
      expect(moved.fitFactor, lessThan(natural.fitFactor));
    });
  });

  group('Тактическая модель: ожидаемая картина', () {
    test('матч равных команд: вероятности, домашнее преимущество, согласованность метрик', () {
      final state = newCareer();
      final home = resolveUser(state, state.tacticalPlan);
      final away = resolveUser(state, state.tacticalPlan);
      final expected = TacticalModel.expected(home: home, away: away);

      expect(expected.home.xg / expected.away.xg, inInclusiveRange(1.25, 1.60));
      expect(expected.home.xg, greaterThan(expected.away.xg));
      expect(expected.home.possession, greaterThan(0.5));
      expect(expected.homeWinProbability + expected.drawProbability + expected.awayWinProbability, closeTo(1.0, 1e-6));
      expect(expected.homeWinProbability, greaterThan(expected.awayWinProbability));

      for (final metrics in [expected.home, expected.away]) {
        final finalEntries = metrics.zoneEntries.entries
            .where((e) => pitchZoneById(e.key)!.third == PitchThird.finalThird)
            .fold<double>(0, (sum, e) => sum + e.value);
        expect(finalEntries, closeTo(metrics.finalThirdEntries, 1e-6));
        expect(metrics.zoneShots.values.fold<double>(0, (a, b) => a + b), closeTo(metrics.shots, 1e-6));
        expect(metrics.zoneXg.values.fold<double>(0, (a, b) => a + b), closeTo(metrics.xg, 1e-6));
        expect(metrics.shotsOnTarget, inInclusiveRange(0, metrics.shots));
        expect(metrics.xg, inInclusiveRange(0.12, 4.2));
      }
      // Сильные атаки идут в основном через центр и полуфланги.
      final homeShots = expected.home.zoneShots;
      expect(homeShots['f-C']!, greaterThan(homeShots['f-LF']!));
      expect(homeShots['f-C']!, greaterThan(homeShots['f-RF']!));
    });

    test('без домашнего преимущества владение и xG симметричны', () {
      final state = newCareer();
      final home = resolveUser(state, state.tacticalPlan);
      final away = resolveUser(state, state.tacticalPlan);
      final neutral = TacticalModel.expected(
        home: home,
        away: away,
        context: const MatchContext(includeHomeAdvantage: false),
      );
      expect(neutral.home.xg, closeTo(neutral.away.xg, 1e-9));
      expect(neutral.home.possession, closeTo(0.5, 1e-9));
      expect(neutral.homeWinProbability, closeTo(neutral.awayWinProbability, 1e-9));
    });
  });

  group('Тактическая модель: эффекты рычагов', () {
    late CareerState state;
    late ResolvedTacticalPlan base;
    late ResolvedTacticalPlan opponent;
    late TacticalProfile baseProfile;

    setUp(() {
      state = newCareer();
      base = resolveUser(state, state.tacticalPlan);
      opponent = resolveOpponent(state);
      baseProfile = TacticalModel.profile(base, opponent: opponent);
    });

    TacticalProfile profileOf(TacticalPlan plan, {ResolvedTacticalPlan? opp}) {
      final resolved = resolveUser(state, plan);
      return TacticalModel.profile(resolved, opponent: opp ?? opponent);
    }

    int slotIndex(String slot) => base.plan.slots.indexOf(slot);

    test('ментальность: атакующая добавляет xG и риск, оборонительная — наоборот', () {
      final attacking = profileOf(base.plan.copyWith(mentality: 'attacking'));
      final defensive = profileOf(base.plan.copyWith(mentality: 'defensive'));
      expect(attacking.attackMultiplier, greaterThan(baseProfile.attackMultiplier));
      expect(attacking.vulnerabilityMultiplier, greaterThan(baseProfile.vulnerabilityMultiplier));
      expect(defensive.attackMultiplier, lessThan(baseProfile.attackMultiplier));
      expect(defensive.vulnerabilityMultiplier, lessThan(baseProfile.vulnerabilityMultiplier));
    });

    test('прессинг: высокий даёт владение, но забирает силы и повышает риск карточек', () {
      final high = profileOf(base.plan.copyWith(pressing: 2));
      final low = profileOf(base.plan.copyWith(pressing: 0));
      expect(high.possessionLogit, greaterThan(baseProfile.possessionLogit));
      expect(high.staminaDrain, greaterThan(baseProfile.staminaDrain));
      expect(high.cardRiskLog, greaterThan(baseProfile.cardRiskLog));
      expect(low.possessionLogit, lessThan(baseProfile.possessionLogit));
      expect(low.staminaDrain, lessThanOrEqualTo(baseProfile.staminaDrain));
    });

    test('ширина и акцент атаки меняют коридоры и зоны входов', () {
      final wide = profileOf(base.plan.copyWith(width: 2));
      final narrow = profileOf(base.plan.copyWith(width: 0));
      final wideShare = wide.corridorShares[0] + wide.corridorShares[2];
      final narrowShare = narrow.corridorShares[0] + narrow.corridorShares[2];
      expect(wideShare, greaterThan(baseProfile.corridorShares[0] + baseProfile.corridorShares[2]));
      expect(narrowShare, lessThan(baseProfile.corridorShares[0] + baseProfile.corridorShares[2]));

      final left = profileOf(base.plan.copyWith(attackFocus: 'left'));
      final right = profileOf(base.plan.copyWith(attackFocus: 'right'));
      expect(left.corridorShares[0], greaterThan(baseProfile.corridorShares[0] + 0.05));
      expect(left.corridorShares[2], lessThan(baseProfile.corridorShares[2] - 0.03));
      expect(right.corridorShares[2], greaterThan(baseProfile.corridorShares[2] + 0.05));

      final leftResolved = resolveUser(state, base.plan.copyWith(attackFocus: 'left'));
      final baseExpected = TacticalModel.expected(home: base, away: opponent);
      final leftExpected = TacticalModel.expected(home: leftResolved, away: opponent);
      double finalThirdShare(ExpectedTeamMetrics m, List<String> zones) =>
          zones.fold<double>(0, (sum, id) => sum + (m.zoneEntries[id] ?? 0)) / m.finalThirdEntries;
      expect(
        finalThirdShare(leftExpected.home, ['f-LF', 'f-LH']),
        greaterThan(finalThirdShare(baseExpected.home, ['f-LF', 'f-LH']) + 0.03),
      );
    });

    test('держать ширину и смещаться в центр меняют фланги, центр и уязвимость', () {
      final lw = base.slots[slotIndex('LW')];
      final widePlan = base.plan.withInstruction(lw.player.id, lw.slot, const PlayerInstruction(IndividualInstruction.stayWide));
      final wide = profileOf(widePlan);
      expect(wide.corridorShares[0], greaterThan(baseProfile.corridorShares[0] + 0.01));
      expect(wide.corridorShares[1], lessThan(baseProfile.corridorShares[1]));

      final cutPlan = base.plan.withInstruction(lw.player.id, lw.slot, const PlayerInstruction(IndividualInstruction.cutInside));
      final cut = profileOf(cutPlan);
      expect(cut.corridorShares[1], greaterThan(baseProfile.corridorShares[1] + 0.008));
      expect(cut.corridorShares[0], lessThan(baseProfile.corridorShares[0]));
      expect(cut.vulnerabilityLog, greaterThan(baseProfile.vulnerabilityLog));
    });

    test('рывки в глубину и разрезающий пас полезнее против высокой линии', () {
      final st = base.slots[slotIndex('ST')];
      final runsPlan = base.plan.withInstruction(st.player.id, st.slot, const PlayerInstruction(IndividualInstruction.runsBehind));
      final cm = base.slots[slotIndex('CM')];
      final throughPlan = base.plan.withInstruction(cm.player.id, cm.slot, const PlayerInstruction(IndividualInstruction.throughBalls));

      final city = data.clubById(cityId)!;
      final highOpp = resolveOpponent(state, plan: OpponentPlanBuilder.forClub(city).copyWith(defensiveLine: 2));
      final lowOpp = resolveOpponent(state, plan: OpponentPlanBuilder.forClub(city).copyWith(defensiveLine: 0));

      final runsGainHigh = profileOf(runsPlan, opp: highOpp).attackLog - profileOf(base.plan, opp: highOpp).attackLog;
      final runsGainLow = profileOf(runsPlan, opp: lowOpp).attackLog - profileOf(base.plan, opp: lowOpp).attackLog;
      expect(runsGainHigh, greaterThan(runsGainLow + 0.015));
      expect(profileOf(runsPlan).possessionLogit, lessThan(baseProfile.possessionLogit));

      final throughGainHigh = profileOf(throughPlan, opp: highOpp).attackLog - profileOf(base.plan, opp: highOpp).attackLog;
      final throughGainLow = profileOf(throughPlan, opp: lowOpp).attackLog - profileOf(base.plan, opp: lowOpp).attackLog;
      expect(throughGainHigh, greaterThan(throughGainLow + 0.008));
      expect(profileOf(throughPlan).possessionLogit, lessThan(baseProfile.possessionLogit));
    });

    test('опускаться глубже и держать позицию укрепляют оборону ценой атаки', () {
      final cm = base.slots[slotIndex('CM')];
      final cmSlot = base.plan.slots[slotIndex('CM')];
      // Для CM доступно dropDeep; holdPosition проверим на CB.
      final drop = profileOf(base.plan.withInstruction(cm.player.id, cmSlot, const PlayerInstruction(IndividualInstruction.dropDeep)));
      expect(drop.vulnerabilityLog, lessThan(baseProfile.vulnerabilityLog));
      expect(drop.attackLog, lessThan(baseProfile.attackLog));
      expect(drop.possessionLogit, greaterThan(baseProfile.possessionLogit));

      final cb = base.slots[slotIndex('CB')];
      final cbSlot = base.plan.slots[slotIndex('CB')];
      final hold = profileOf(base.plan.withInstruction(cb.player.id, cbSlot, const PlayerInstruction(IndividualInstruction.holdPosition)));
      expect(hold.vulnerabilityLog, lessThan(baseProfile.vulnerabilityLog));
      expect(hold.attackLog, lessThan(baseProfile.attackLog));
    });

    test('персональная опека снижает угрозу цели, но повышает риск карточек и не работает по отсутствующему игроку', () {
      final opponentProfile = TacticalModel.profile(opponent, opponent: base);
      final targetId = opponentProfile.attackImpact.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      final targetSlot = opponent.slotByPlayerId(targetId)!;
      expect(targetSlot.slot, anyOf('ST', 'AM', 'LW', 'RW'));

      final dm = base.slots[slotIndex('CM')];
      final dmSlot = base.plan.slots[slotIndex('CM')];
      final mark = profileOf(base.plan.withInstruction(dm.player.id, dmSlot, PlayerInstruction.manMark(targetId)));
      expect(mark.vulnerabilityLog, lessThan(baseProfile.vulnerabilityLog));
      expect(mark.cardRiskLog, greaterThan(baseProfile.cardRiskLog));
      expect(mark.manMarkCount, 1);

      final missing = profileOf(base.plan.withInstruction(dm.player.id, dmSlot, const PlayerInstruction.manMark('no-such-player')));
      expect(missing.vulnerabilityLog, closeTo(baseProfile.vulnerabilityLog, 1e-12));
      expect(missing.manMarkCount, 0);
    });

    test('агрессивный прессинг и осторожный отбор меняют риск карточек', () {
      final cm = base.slots[slotIndex('CM')];
      final cmSlot = base.plan.slots[slotIndex('CM')];
      final aggressive = profileOf(base.plan.withInstruction(cm.player.id, cmSlot, const PlayerInstruction(IndividualInstruction.pressAggressive)));
      expect(aggressive.pressLevel, greaterThan(baseProfile.pressLevel));
      expect(aggressive.staminaDrain, greaterThan(baseProfile.staminaDrain));
      expect(aggressive.cardRiskLog, greaterThan(baseProfile.cardRiskLog));

      final easy = profileOf(base.plan.withInstruction(cm.player.id, cmSlot, const PlayerInstruction(IndividualInstruction.easeOffTackle)));
      expect(easy.cardRiskLog, lessThan(baseProfile.cardRiskLog));
      expect(easy.vulnerabilityLog, greaterThan(baseProfile.vulnerabilityLog));
    });

    test('чаще бить: больше ударов при меньшем качестве удара и меньшем владении', () {
      final st = base.slots[slotIndex('ST')];
      final plan = base.plan.withInstruction(st.player.id, st.slot, const PlayerInstruction(IndividualInstruction.shootMore));
      final resolved = resolveUser(state, plan);
      final p = TacticalModel.profile(resolved, opponent: opponent);
      expect(p.shotsLog, greaterThan(baseProfile.shotsLog));
      expect(p.shotQualityLog, lessThan(baseProfile.shotQualityLog));
      expect(p.possessionLogit, lessThan(baseProfile.possessionLogit));
      expect(p.attackLog, greaterThan(baseProfile.attackLog));
      final baseExpected = TacticalModel.expected(home: base, away: opponent);
      final expected = TacticalModel.expected(home: resolved, away: opponent);
      expect(expected.home.shots, greaterThan(baseExpected.home.shots));
      expect(expected.home.xgPerShot, lessThan(baseExpected.home.xgPerShot));
    });

    test('навесы и обыгрыш зависят от соперника и меняют коридоры', () {
      // Слабейшая команда датасета для выраженного перевеса в воздухе и 1-в-1.
      final weakest = data.clubs.reduce((a, b) => a.squadOverall <= b.squadOverall ? a : b);
      final weakOpponent = resolveOpponent(state, clubId: weakest.id);
      final baseWeak = profileOf(base.plan, opp: weakOpponent);

      final wb = base.slots[slotIndex('RB')];
      final wbSlot = base.plan.slots[slotIndex('RB')];
      final crossResolved = resolveUser(
        state,
        base.plan.withInstruction(wb.player.id, wbSlot, const PlayerInstruction(IndividualInstruction.crossMore)),
      );
      final cross = TacticalModel.profile(crossResolved, opponent: weakOpponent);
      final wideShare = cross.corridorShares[0] + cross.corridorShares[2];
      final baseWideShare = baseWeak.corridorShares[0] + baseWeak.corridorShares[2];
      expect(wideShare, greaterThan(baseWideShare));
      expect(cross.possessionLogit, lessThan(baseWeak.possessionLogit));
      expect(cross.attackLog, greaterThan(baseWeak.attackLog));

      final lw = base.slots[slotIndex('LW')];
      final lwSlot = base.plan.slots[slotIndex('LW')];
      final dribbleResolved = resolveUser(
        state,
        base.plan.withInstruction(lw.player.id, lwSlot, const PlayerInstruction(IndividualInstruction.dribbleMore)),
      );
      final dribble = TacticalModel.profile(dribbleResolved, opponent: weakOpponent);
      expect(dribble.possessionLogit, lessThan(baseWeak.possessionLogit));
      expect(dribble.attackLog, greaterThan(baseWeak.attackLog));
    });

    test('ввод вратаря: длинный помогает против высокого прессинга, короткий — сохраняет владение', () {
      final gk = base.slots[slotIndex('GK')];
      final gkSlot = base.plan.slots[slotIndex('GK')];
      final longResolved = resolveUser(
        state,
        base.plan.withInstruction(gk.player.id, gkSlot, const PlayerInstruction.gkDistribution('long')),
      );
      final shortResolved = resolveUser(
        state,
        base.plan.withInstruction(gk.player.id, gkSlot, const PlayerInstruction.gkDistribution('short')),
      );

      final city = data.clubById(cityId)!;
      final highPressOpp = resolveOpponent(state, plan: OpponentPlanBuilder.forClub(city).copyWith(pressing: 2));
      final lowPressOpp = resolveOpponent(state, plan: OpponentPlanBuilder.forClub(city).copyWith(pressing: 0));

      final longGainHigh = TacticalModel.profile(longResolved, opponent: highPressOpp).attackLog -
          TacticalModel.profile(base, opponent: highPressOpp).attackLog;
      final longGainLow = TacticalModel.profile(longResolved, opponent: lowPressOpp).attackLog -
          TacticalModel.profile(base, opponent: lowPressOpp).attackLog;
      expect(longGainHigh, greaterThan(longGainLow + 0.01));
      expect(TacticalModel.profile(longResolved, opponent: highPressOpp).possessionLogit,
          lessThan(TacticalModel.profile(base, opponent: highPressOpp).possessionLogit));

      final shortVsHigh = TacticalModel.profile(shortResolved, opponent: highPressOpp);
      final baseVsHigh = TacticalModel.profile(base, opponent: highPressOpp);
      expect(shortVsHigh.possessionLogit, greaterThan(baseVsHigh.possessionLogit));
      expect(shortVsHigh.attackLog, lessThan(baseVsHigh.attackLog));
      expect(shortResolved.slots[slotIndex('GK')].instructions.single.value, 'short');
    });

    test('все указания каталога допустимы хотя бы для одного слота и имеют эффект', () {
      for (final type in IndividualInstruction.values) {
        final allowed = formationSlots['4-3-3']!.where(type.isAllowedForSlot).toList();
        expect(allowed, isNotEmpty, reason: type.key);
      }
      final gk = base.slots[slotIndex('GK')];
      final gkPlan = base.plan.withInstruction(gk.player.id, gk.slot, const PlayerInstruction.gkDistribution('long'));
      expect(gkPlan.instructionsFor(gk.player.id), hasLength(1));
      // Вратарю доступно только одно указание.
      final two = gkPlan.withInstruction(gk.player.id, gk.slot, const PlayerInstruction.gkDistribution('short'));
      expect(two.instructionsFor(gk.player.id), hasLength(1));
    });

    test('травмированный в явном составе не заменяется автоподбором', () {
      final state = newCareer();
      final auto = resolveUser(state, state.tacticalPlan).plan;
      final starterId = auto.lineup.first;
      state.players[starterId]!.injuryWeeks = 2;
      final check = ResolvedTacticalPlan.validateUserLineup(
        data: data,
        state: state,
        plan: auto,
      );
      expect(check.isValid, isFalse);
      expect(check.hasUnavailable, isTrue);
      expect(check.unavailableStarterIds, contains(starterId));
      final resolved = resolveUser(state, auto);
      expect(resolved.autoFilled, isFalse);
      expect(resolved.hasUnavailablePlayers, isTrue);
      expect(resolved.slots.first.player.id, starterId);
    });
  });
}
