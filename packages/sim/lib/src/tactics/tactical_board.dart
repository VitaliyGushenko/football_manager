import 'dart:math';

import '../engine/cohesion_engine.dart';
import '../models/career_state.dart';
import '../models/formations.dart';
import '../models/game_data.dart';
import '../models/player.dart';
import 'player_instructions.dart';
import 'pitch_zones.dart';
import 'tactical_plan.dart';
import 'tactical_resolver.dart';

/// Узел тактической доски: игрок на слоте с ролью, свежестью и сыгранностью.
class BoardNode {
  const BoardNode({
    required this.index,
    required this.slotIndex,
    required this.slot,
    required this.player,
    required this.playerId,
    required this.shortName,
    required this.duty,
    required this.familiarity,
    required this.energy,
    required this.yellowCards,
    required this.instructions,
    required this.arrow,
  });

  /// Индекс в списке узлов доски.
  final int index;

  /// Индекс слота в формации (0..10), по нему берётся координата на поле.
  final int slotIndex;
  final String slot;
  final Player player;
  final String playerId;
  final String shortName;
  final PlayerDuty duty;

  /// Пригодность позиции 0..1 (1.0 — естественная позиция).
  final double familiarity;

  /// Свежесть/запас сил 0..1 (для матча — энергия игрока на поле).
  final double energy;
  final int yellowCards;
  final List<PlayerInstruction> instructions;
  final BoardArrow arrow;

  bool get isNatural => familiarity >= 0.99;
  int get instructionCount => instructions.length;
}

/// Направление и сила движения игрока на доске (dy > 0 — вперёд к чужим воротам).
class BoardArrow {
  const BoardArrow({required this.dx, required this.dy, required this.label});

  final double dx;
  final double dy;
  final String label;

  double get magnitude => sqrt(dx * dx + dy * dy);
  bool get active => magnitude >= 0.12;
}

/// Связь между двумя игроками: структурная близость и сыгранность пары.
class BoardLink {
  const BoardLink({
    required this.from,
    required this.to,
    required this.structural,
    required this.cohesion,
    required this.strength,
  });

  final int from;
  final int to;
  final double structural;
  final double cohesion;
  final double strength;
}

/// Данные для отрисовки тактической доски: узлы, стрелки атаки и линии связей.
class TacticalBoardData {
  const TacticalBoardData({
    required this.formation,
    required this.nodes,
    required this.links,
    required this.averageCohesion,
  });

  final String formation;
  final List<BoardNode> nodes;
  final List<BoardLink> links;
  final double averageCohesion;

  BoardNode? nodeAtSlot(int slotIndex) {
    for (final node in nodes) {
      if (node.slotIndex == slotIndex) return node;
    }
    return null;
  }

  /// Строит доску по плану, разрешая состав (автоподбор, если состав не задан).
  static TacticalBoardData build({
    required GameData data,
    required CareerState state,
    required String clubId,
    required TacticalPlan plan,
    bool useUserSelection = true,
  }) {
    final resolved = ResolvedTacticalPlan.resolve(
      data: data,
      state: state,
      clubId: clubId,
      plan: plan,
      useUserSelection: useUserSelection,
    );
    final lineup = List<String?>.filled(11, null);
    for (final slot in resolved.slots) {
      if (slot.index >= 0 && slot.index < 11) lineup[slot.index] = slot.player.id;
    }
    return buildFromLineup(
      data: data,
      state: state,
      plan: resolved.plan,
      lineup: lineup,
    );
  }

  /// Строит доску из явного состава (черновик тактики или текущий состав в матче).
  static TacticalBoardData buildFromLineup({
    required GameData data,
    required CareerState state,
    required TacticalPlan plan,
    required List<String?> lineup,
    Map<String, double>? energyOverride,
    Map<String, int>? yellowOverride,
  }) {
    final formation = formationSlots.containsKey(plan.formation) ? plan.formation : '4-3-3';
    final slots = formationSlots[formation]!;
    final anchors = anchorsForFormation(formation);
    final normalizedPlan = plan.copyWith(formation: formation);
    final nodes = <BoardNode>[];
    for (var i = 0; i < slots.length && i < 11; i++) {
      final playerId = i < lineup.length ? lineup[i] : null;
      if (playerId == null) continue;
      final player = data.playerById(playerId);
      if (player == null) continue;
      final slot = slots[i];
      final duty = normalizedPlan.dutyFor(playerId, slot);
      final instructions = normalizedPlan.effectiveInstructions(playerId, slot);
      final familiarity = slotFamiliarity(
        positions: player.positions,
        primaryPosition: player.primaryPosition,
        slot: slot,
      );
      final ps = state.playerState(playerId);
      final energy = (energyOverride?[playerId] ?? (ps?.fitness ?? 100) / 100).clamp(0.0, 1.0);
      final yellowCards = yellowOverride?[playerId] ?? ps?.yellowCards ?? 0;
      final arrow = computeArrow(
        formation: formation,
        slotIndex: i,
        slot: slot,
        duty: duty,
        instructions: instructions,
        plan: normalizedPlan,
      );
      nodes.add(BoardNode(
        index: nodes.length,
        slotIndex: i,
        slot: slot,
        player: player,
        playerId: player.id,
        shortName: player.shortName,
        duty: duty,
        familiarity: familiarity,
        energy: energy.toDouble(),
        yellowCards: yellowCards,
        instructions: instructions,
        arrow: arrow,
      ));
    }

    final links = <BoardLink>[];
    for (var i = 0; i < nodes.length; i++) {
      final anchorA = i < anchors.length ? anchors[nodes[i].slotIndex] : null;
      if (anchorA == null) continue;
      for (var j = i + 1; j < nodes.length; j++) {
        final anchorB = nodes[j].slotIndex < anchors.length ? anchors[nodes[j].slotIndex] : null;
        if (anchorB == null) continue;
        final dx = anchorA.x - anchorB.x;
        final dy = anchorA.y - anchorB.y;
        final distance = sqrt(dx * dx + dy * dy);
        if (distance > 0.33) continue;
        final structural = (1.0 - distance / 0.36).clamp(0.25, 1.0);
        final cohesion = CohesionEngine.pairLevel(state, nodes[i].playerId, nodes[j].playerId);
        final strength = (structural * (0.35 + 0.65 * cohesion)).clamp(0.0, 1.0);
        links.add(BoardLink(
          from: i,
          to: j,
          structural: structural,
          cohesion: cohesion,
          strength: strength,
        ));
      }
    }

    final averageCohesion = CohesionEngine.teamCohesion(state, nodes.map((node) => node.playerId));
    return TacticalBoardData(
      formation: formation,
      nodes: List.unmodifiable(nodes),
      links: List.unmodifiable(links),
      averageCohesion: averageCohesion,
    );
  }

  /// Вычисляет стрелку направления движения игрока из роли, установок и указаний.
  static BoardArrow computeArrow({
    required String formation,
    required int slotIndex,
    required String slot,
    required PlayerDuty duty,
    required List<PlayerInstruction> instructions,
    required TacticalPlan plan,
  }) {
    if (slot == 'GK') {
      return const BoardArrow(dx: 0, dy: 0, label: 'Держит ворота');
    }
    var dy = switch (duty) {
      PlayerDuty.defend => -0.15,
      PlayerDuty.support => 0.3,
      PlayerDuty.attack => 0.7,
    };
    dy += switch (plan.mentality) {
      'defensive' => -0.25,
      'cautious' => -0.12,
      'positive' => 0.15,
      'attacking' => 0.3,
      _ => 0.0,
    };
    var dx = 0.0;
    final side = sideForSlot(formation, slotIndex);
    for (final instruction in instructions) {
      switch (instruction.type) {
        case IndividualInstruction.runsBehind:
          dy += 0.35;
          break;
        case IndividualInstruction.dropDeep:
          dy -= 0.4;
          break;
        case IndividualInstruction.holdPosition:
          dy = min(dy, 0.05);
          dx *= 0.3;
          break;
        case IndividualInstruction.stayWide:
          dx += side != 0 ? side * 0.6 : 0.0;
          break;
        case IndividualInstruction.cutInside:
          dx -= side != 0 ? side * 0.55 : 0.0;
          break;
        case IndividualInstruction.crossMore:
          dy += 0.12;
          break;
        case IndividualInstruction.shootMore:
          dy += 0.1;
          break;
        case IndividualInstruction.pressAggressive:
          dy += 0.08;
          break;
        case IndividualInstruction.dribbleMore:
        case IndividualInstruction.throughBalls:
        case IndividualInstruction.manMark:
        case IndividualInstruction.easeOffTackle:
        case IndividualInstruction.gkDistribution:
          break;
      }
    }
    if (plan.attackFocus == 'left') dx -= 0.12;
    if (plan.attackFocus == 'right') dx += 0.12;
    dy = dy.clamp(-0.85, 1.0);
    dx = dx.clamp(-1.0, 1.0);
    final magnitude = sqrt(dx * dx + dy * dy);
    if (magnitude < 0.12) {
      return const BoardArrow(dx: 0, dy: 0, label: 'Держит позицию');
    }
    String label;
    if (dy >= 0.15 && dx.abs() >= 0.25) {
      label = dx > 0 ? 'Вперёд и вправо' : 'Вперёд и влево';
    } else if (dy >= 0.15) {
      label = 'Вперёд';
    } else if (dy <= -0.15 && dx.abs() >= 0.25) {
      label = dx > 0 ? 'Назад и вправо' : 'Назад и влево';
    } else if (dy <= -0.15) {
      label = 'Назад';
    } else if (dx.abs() >= 0.25) {
      label = dx > 0 ? 'В ширину вправо' : 'В ширину влево';
    } else {
      label = 'Держит позицию';
    }
    return BoardArrow(dx: dx, dy: dy, label: label);
  }
}
