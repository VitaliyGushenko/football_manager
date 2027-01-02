import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/l10n.dart';
import '../common/widgets.dart';
import 'player_comparison_dialog.dart';
import 'player_instruction_dialog.dart';
import 'player_retrain_dialog.dart';
import 'tactical_board.dart';

import '../../l10n/arb_consts.dart';
part 'tactics_widgets.dart';

class _Target {
  const _Target.lineup(this.index) : bench = false;
  const _Target.bench(this.index) : bench = true;

  final bool bench;
  final int index;
}

class _Preset {
  const _Preset({
    required this.name,
    required this.mentality,
    required this.pressing,
    required this.tempo,
    required this.width,
    required this.passingStyle,
    required this.defensiveLine,
    required this.attackFocus,
  });

  final String name;
  final String mentality;
  final int pressing;
  final int tempo;
  final int width;
  final int passingStyle;
  final int defensiveLine;
  final String attackFocus;
}

const List<_Preset> _presets = [
  _Preset(
    name: ArbStrings.ui_608,
    mentality: 'balanced',
    pressing: 1,
    tempo: 1,
    width: 1,
    passingStyle: 1,
    defensiveLine: 1,
    attackFocus: 'balanced',
  ),
  _Preset(
    name: ArbStrings.ui_609,
    mentality: 'positive',
    pressing: 2,
    tempo: 2,
    width: 1,
    passingStyle: 1,
    defensiveLine: 2,
    attackFocus: 'balanced',
  ),
  _Preset(
    name: ArbStrings.ui_610,
    mentality: 'cautious',
    pressing: 0,
    tempo: 0,
    width: 0,
    passingStyle: 2,
    defensiveLine: 0,
    attackFocus: 'balanced',
  ),
  _Preset(
    name: ArbStrings.ui_611,
    mentality: 'positive',
    pressing: 1,
    tempo: 2,
    width: 2,
    passingStyle: 2,
    defensiveLine: 1,
    attackFocus: 'balanced',
  ),
];

/// Конструктор тактики на поле: состав, схема, роли, индивидуальные указания
/// и командные установки. Сохраняет изменения в [CareerState] по кнопке.
class TacticsScreen extends StatefulWidget {
  const TacticsScreen({
    super.key,
    required this.data,
    required this.career,
    this.initialPlan,
    this.editDraft = false,
    this.embedded = false,
    this.onSaved,
  });

  final GameData data;
  final CareerState career;

  /// Начальный план (например, текущий план на конкретный матч из подготовки).
  final TacticalPlan? initialPlan;

  /// Режим черновика: изменения не сохраняются в карьеру, а возвращаются
  /// через Navigator.pop(plan) для плана на матч.
  final bool editDraft;

  /// Встроенный режим: без собственного Scaffold, шапки и кнопки «Назад».
  final bool embedded;

  /// Вызывается после сохранения тактики во встроенном режиме.
  final Future<void> Function()? onSaved;

  @override
  State<TacticsScreen> createState() => _TacticsScreenState();
}

class _TacticsScreenState extends State<TacticsScreen> {
  late String _formation;
  late String _mentality;
  late String _attackFocus;
  late int _pressing;
  late int _tempo;
  late int _width;
  late int _passingStyle;
  late int _defensiveLine;

  late List<String?> _lineup;
  late List<String?> _bench;
  late List<PlannedSubstitution> _plannedSubs;
  final Map<String, PlayerDuty> _duties = {};
  final Map<String, List<PlayerInstruction>> _instructions = {};

  String? _heldPlayerId;
  String? _compareFirstId;
  bool _careerChanged = false;
  String? _message;
  int _tab = 0; // 0 — состав, 1 — установки, 2 — штаб, 3 — сравнение
  int _mobileTab = -1; // на телефоне: -1 — поле, 0..3 — вкладки правой панели
  String _filter = 'ALL';
  bool _showArrows = true;
  bool _showLinks = true;
  bool _savedPlansDirty = false;
  String? _compareSavedId;
  String? _advisorKey;
  TacticsReport? _advisorReport;
  String? _comparisonKey;
  TacticalComparison? _comparisonResult;
  late final String _initialSignature;

  CareerState get _career => widget.career;
  Club? get _club => widget.data.clubById(_career.clubId);
  List<String> get _slots => formationSlots[_formation] ?? formationSlots['4-3-3']!;

  @override
  void initState() {
    super.initState();
    final career = _career;
    final plan = widget.initialPlan ?? career.tacticalPlan;
    _formation = formationSlots.containsKey(plan.formation) ? plan.formation : '4-3-3';
    _mentality = mentalityKeys.contains(plan.mentality) ? plan.mentality : 'balanced';
    _pressing = plan.pressing.clamp(0, 2);
    _tempo = plan.tempo.clamp(0, 2);
    _width = plan.width.clamp(0, 2);
    _passingStyle = plan.passingStyle.clamp(0, 2);
    _defensiveLine = plan.defensiveLine.clamp(0, 2);
    _attackFocus = attackFocusKeys.contains(plan.attackFocus) ? plan.attackFocus : 'balanced';

    _lineup = List<String?>.filled(11, null);
    _bench = List<String?>.filled(7, null);
    final explicitLineup = plan.lineup.length == 11 &&
        plan.lineup.toSet().length == 11 &&
        plan.lineup.every((id) => _playerById(id) != null);
    if (explicitLineup) {
      // Загружаем состав пользователя как есть: недоступные игроки остаются
      // в слотах и требуют ручной замены, а не автоподбора.
      for (var i = 0; i < 11; i++) {
        _lineup[i] = plan.lineup[i];
      }
      final explicitUsed = <String>{..._lineup.whereType<String>()};
      for (var i = 0; i < 7 && i < plan.bench.length; i++) {
        final id = plan.bench[i];
        if (_playerById(id) == null || explicitUsed.contains(id)) continue;
        _bench[i] = id;
        explicitUsed.add(id);
      }
      final rest = _squad
          .where((p) => _isAvailable(p) && !explicitUsed.contains(p.id))
          .toList()
        ..sort((a, b) => b.overall.compareTo(a.overall));
      var restIndex = 0;
      for (var i = 0; i < 7; i++) {
        if (_bench[i] != null) continue;
        if (restIndex >= rest.length) break;
        _bench[i] = rest[restIndex++].id;
      }
    } else {
      final resolved = ResolvedTacticalPlan.resolve(
        data: widget.data,
        state: career,
        clubId: career.clubId,
        plan: plan.copyWith(formation: _formation),
        useUserSelection: true,
      );
      for (final slot in resolved.slots) {
        if (slot.index >= 0 && slot.index < 11) _lineup[slot.index] = slot.player.id;
      }
      for (var i = 0; i < 7 && i < resolved.bench.length; i++) {
        _bench[i] = resolved.bench[i].id;
      }
    }
    final starterIds = _lineup.whereType<String>().toSet();
    for (var i = 0; i < 11; i++) {
      final id = _lineup[i];
      if (id == null) continue;
      final slot = _slots[i];
      if (plan.playerDuties.containsKey(id)) {
        _duties[id] = plan.playerDuties[id]!;
      }
      final instructions = _filterInstructions(plan.playerInstructions[id], slot);
      if (instructions.isNotEmpty) _instructions[id] = instructions;
    }
    _duties.removeWhere((id, _) => !starterIds.contains(id));
    _instructions.removeWhere((id, _) => !starterIds.contains(id));
    _plannedSubs = List<PlannedSubstitution>.of(plan.plannedSubstitutions);
    _sanitizePlannedSubs();
    // Отпечаток исходного черновика: нужен, чтобы предупреждать о потере
    // несохранённых изменений только тогда, когда пользователь реально
    // что-то поменял.
    _initialSignature = _planSignature(_draftPlan());
  }

  bool _isDraftDirty() => _planSignature(_draftPlan()) != _initialSignature;

  // ---------------------------------------------------------------------------
  // Состав, запас и резерв
  // ---------------------------------------------------------------------------

  List<Player> get _squad {
    final result = <Player>[];
    for (final entry in _career.players.entries) {
      if (entry.value.clubId != _career.clubId) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    result.sort((a, b) => b.overall.compareTo(a.overall));
    return result;
  }

  bool _isAvailable(Player player) => _career.playerState(player.id)?.isAvailable ?? true;

  List<Player> _unavailableIn(List<String?> ids) {
    final result = <Player>[];
    final seen = <String>{};
    for (final id in ids.whereType<String>()) {
      if (!seen.add(id)) continue;
      final player = _playerById(id);
      if (player != null && !_isAvailable(player)) result.add(player);
    }
    return result;
  }

  List<Player> get _unavailableLineupPlayers => _unavailableIn(_lineup);
  List<Player> get _unavailableBenchPlayers => _unavailableIn(_bench);

  bool get _lineupIncomplete =>
      _lineup.length != 11 ||
      _lineup.any((id) => id == null) ||
      _lineup.whereType<String>().toSet().length != 11;

  List<String> get _lineupProblemNames {
    final names = <String>[];
    for (final player in [
      ..._unavailableLineupPlayers,
      ..._unavailableBenchPlayers,
    ]) {
      if (!names.contains(player.shortName)) names.add(player.shortName);
    }
    return names;
  }

  String? get _lineupProblemText {
    if (_lineupIncomplete) return ArbStrings.ui_616;
    final names = _lineupProblemNames;
    if (names.isNotEmpty) return '${ArbStrings.ui_619} ${names.join(', ')}';
    return null;
  }

  Player? _playerById(String? id) => id == null ? null : widget.data.playerById(id);

  List<PlayerInstruction> _filterInstructions(List<PlayerInstruction>? raw, String slot) {
    if (raw == null) return const [];
    final limit = instructionLimitForSlot(slot);
    final result = <PlayerInstruction>[];
    final seen = <String>{};
    for (final item in raw) {
      if (result.length >= limit) break;
      if (!item.isValid || !item.type.isAllowedForSlot(slot)) continue;
      final signature = '${item.type.key}|${item.targetPlayerId ?? ''}|${item.value ?? ''}';
      if (seen.add(signature)) result.add(item);
    }
    return result;
  }

  List<PlayerInstruction> _cleanFor(String playerId) {
    final index = _lineup.indexOf(playerId);
    if (index < 0) return const [];
    return _filterInstructions(_instructions[playerId], _slots[index]);
  }

  void _sanitizePlannedSubs() {
    final starters = _lineup.whereType<String>().toSet();
    final benchIds = _bench.whereType<String>().toSet();
    final usedIn = <String>{};
    final usedOut = <String>{};
    final kept = <PlannedSubstitution>[];
    for (final sub in _plannedSubs) {
      if (kept.length >= 5) break;
      if (!starters.contains(sub.outPlayerId) ||
          !benchIds.contains(sub.inPlayerId) ||
          sub.outPlayerId == sub.inPlayerId) {
        continue;
      }
      if (!usedIn.add(sub.inPlayerId)) continue;
      if (!usedOut.add(sub.outPlayerId)) continue;
      kept.add(sub.copyWith(minute: sub.minute.clamp(1, 120)));
    }
    _plannedSubs = kept;
  }

  void _sanitizeAll() {
    final starters = _lineup.whereType<String>().toSet();
    _sanitizePlannedSubs();
    _duties.removeWhere((id, _) => !starters.contains(id));
    final cleanedMap = <String, List<PlayerInstruction>>{};
    for (var i = 0; i < _lineup.length; i++) {
      final id = _lineup[i];
      if (id == null) continue;
      final cleaned = _filterInstructions(_instructions[id], _slots[i]);
      if (cleaned.isNotEmpty) cleanedMap[id] = cleaned;
    }
    _instructions
      ..clear()
      ..addAll(cleanedMap);
  }

  /// Все игроки вне стартового состава: сначала скамейка, затем резерв.
  List<({Player player, bool onBench})> get _nonStarters {
    final starters = _lineup.whereType<String>().toSet();
    final benchIds = _bench.whereType<String>().toSet();
    final result = <({Player player, bool onBench})>[];
    final added = <String>{};
    for (final id in _bench) {
      if (id == null) continue;
      final p = _playerById(id);
      if (p == null || starters.contains(id) || !_isAvailable(p)) continue;
      result.add((player: p, onBench: true));
      added.add(id);
    }
    final reserves = _squad
        .where((p) => _isAvailable(p) && !starters.contains(p.id) && !benchIds.contains(p.id) && !added.contains(p.id))
        .toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    for (final p in reserves) {
      result.add((player: p, onBench: false));
    }
    return result;
  }

  void _tapNonStarter(String playerId) {
    if (_heldPlayerId == playerId) {
      setState(() {
        _heldPlayerId = null;
        _message = null;
      });
      return;
    }
    final player = _playerById(playerId);
    setState(() {
      _heldPlayerId = playerId;
      _message = ArbStrings.ui_1067((player?.shortName ?? ArbStrings.ui_531));
      // На телефоне после выбора игрока сразу показываем поле: остаётся
      // коснуться нужной позиции. Отменить выбор можно кнопкой на поле.
      if (_phone) _mobileTab = -1;
    });
  }

  void _onSlotTap(int index) {
    if (_compareFirstId != null) {
      final id = _lineup[index];
      if (id == null) {
        setState(() => _message = ArbStrings.ui_1309);
        return;
      }
      _completeComparison(id);
      return;
    }
    final held = _heldPlayerId;
    if (held != null) {
      _place(held, _Target.lineup(index));
      return;
    }
    final id = _lineup[index];
    if (id == null) {
      setState(() => _message = ArbStrings.ui_612);
      return;
    }
    _openPlayerDialog(id, index);
  }

  void _onBenchTap(int index) {
    if (_compareFirstId != null) {
      final id = _bench[index];
      if (id == null) {
        setState(() => _message = ArbStrings.ui_1310);
        return;
      }
      _completeComparison(id);
      return;
    }
    final held = _heldPlayerId;
    if (held != null) {
      _place(held, _Target.bench(index));
      return;
    }
    final id = _bench[index];
    if (id == null) {
      setState(() => _message = ArbStrings.ui_613);
      return;
    }
    _tapNonStarter(id);
  }

  String? _slotForPlayer(String? playerId) {
    if (playerId == null) return null;
    final index = _lineup.indexOf(playerId);
    return index >= 0 && index < _slots.length ? _slots[index] : null;
  }

  void _startCompare(String playerId) {
    final player = _playerById(playerId);
    if (player == null) return;
    setState(() {
      _compareFirstId = playerId;
      _heldPlayerId = null;
      _message = ArbStrings.ui_1311((player.shortName));
    });
  }

  void _cancelCompare() {
    setState(() {
      _compareFirstId = null;
      _message = null;
    });
  }

  Future<void> _completeComparison(String secondId) async {
    final firstId = _compareFirstId;
    if (firstId == null) return;
    if (firstId == secondId) {
      setState(() => _message = ArbStrings.ui_1312);
      return;
    }
    final first = _playerById(firstId);
    final second = _playerById(secondId);
    if (first == null || second == null) return;
    final position = _slotForPlayer(firstId) ?? _slotForPlayer(secondId) ?? first.primaryPosition;
    setState(() {
      _compareFirstId = null;
      _heldPlayerId = null;
      _message = null;
    });
    await showDialog<void>(
      context: context,
      builder: (_) => PlayerComparisonDialog(
        data: widget.data,
        career: _career,
        firstId: firstId,
        secondId: secondId,
        initialPosition: position,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openRetrainDialog(String playerId) async {
    final player = _playerById(playerId);
    if (player == null) return;
    final message = await showDialog<String>(
      context: context,
      builder: (_) => PlayerRetrainDialog(
        data: widget.data,
        career: _career,
        playerId: playerId,
      ),
    );
    if (!mounted || message == null) return;
    setState(() {
      _message = message;
      _heldPlayerId = null;
      _compareFirstId = null;
      _careerChanged = true;
    });
    await widget.onSaved?.call();
    if (mounted) setState(() {});
  }

  void _onDropSlot(int index, String playerId) => _place(playerId, _Target.lineup(index));

  void _onDropBench(int index, String playerId) => _place(playerId, _Target.bench(index));

  Player? _bestReplacementForSlot(int slotIndex) {
    final used = <String>{..._lineup.whereType<String>(), ..._bench.whereType<String>()};
    final slot = _slots[slotIndex];
    Player? best;
    var bestScore = double.negativeInfinity;
    for (final p in _squad) {
      if (used.contains(p.id) || !_isAvailable(p)) continue;
      final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slot);
      final score = familiarity * 100.0 + ratingForSlot(p, slot) * 0.45 + p.overall * 0.2;
      if (score > bestScore) {
        bestScore = score;
        best = p;
      }
    }
    return best;
  }

  void _place(String playerId, _Target target) {
    final player = _playerById(playerId);
    if (player == null) {
      setState(() => _heldPlayerId = null);
      return;
    }
    final lineup = List<String?>.of(_lineup);
    final bench = List<String?>.of(_bench);
    final oldLine = lineup.indexOf(playerId);
    final oldBench = bench.indexOf(playerId);

    String? failure;
    if (target.bench) {
      if (oldBench == target.index) {
        // Игрок уже на этой позиции скамейки.
      } else {
        final displaced = bench[target.index];
        if (oldLine >= 0) {
          if (displaced == null) {
            final replacement = _bestReplacementForSlot(oldLine);
            if (replacement == null) {
              failure = ArbStrings.ui_614;
            } else {
              lineup[oldLine] = replacement.id;
              bench[target.index] = playerId;
            }
          } else {
            final displacedPlayer = _playerById(displaced);
            bench[target.index] = playerId;
            lineup[oldLine] =
                displacedPlayer != null && _isAvailable(displacedPlayer)
                    ? displaced
                    : null;
          }
        } else if (oldBench >= 0) {
          bench[oldBench] = displaced;
          bench[target.index] = playerId;
        } else {
          bench[target.index] = playerId;
        }
      }
    } else {
      final index = target.index;
      if (oldLine == index) {
        // Уже в этом слоте.
      } else {
        final displaced = lineup[index];
        if (oldLine >= 0) {
          lineup[oldLine] = displaced;
          lineup[index] = playerId;
        } else if (oldBench >= 0) {
          lineup[index] = playerId;
          final displacedPlayer = _playerById(displaced);
          bench[oldBench] =
              displacedPlayer != null && _isAvailable(displacedPlayer)
                  ? displaced
                  : null;
        } else {
          lineup[index] = playerId;
          final displacedPlayer = _playerById(displaced);
          if (displaced != null &&
              displacedPlayer != null &&
              _isAvailable(displacedPlayer)) {
            final freeBench = bench.indexOf(null);
            if (freeBench >= 0) bench[freeBench] = displaced;
          }
          // Если скамейка заполнена или вытесненный игрок недоступен,
          // он просто уходит в резерв.
        }
      }
    }

    if (failure != null) {
      setState(() {
        _message = failure;
        _heldPlayerId = null;
      });
      return;
    }
    setState(() {
      _lineup = lineup;
      _bench = bench;
      _heldPlayerId = null;
      _message = null;
      _sanitizeAll();
    });
  }

  Future<void> _openPlayerDialog(String playerId, int slotIndex) async {
    final player = _playerById(playerId);
    if (player == null) return;
    final slot = _slots[slotIndex];
    final opponent = _nextOpponentPlayers();
    final targetNames = {for (final p in opponent) p.id: p.shortName};
    final edits = await showDialog<PlayerEdits>(
      context: context,
      builder: (_) => PlayerInstructionsDialog(
        player: player,
        slot: slot,
        initialDuty: _duties[playerId] ?? defaultDutyForSlot(slot),
        initialInstructions: _cleanFor(playerId),
        familiarity: slotFamiliarity(positions: player.positions, primaryPosition: player.primaryPosition, slot: slot),
        opponentPlayers: opponent,
        targetNames: targetNames,
      ),
    );
    if (!mounted || edits == null) return;
    if (edits.compare) {
      _startCompare(playerId);
      return;
    }
    if (edits.retrain) {
      await _openRetrainDialog(playerId);
      return;
    }
    final currentIndex = _lineup.indexOf(playerId);
    setState(() {
      if (edits.setHeld) {
        _heldPlayerId = playerId;
        _message = ArbStrings.ui_1067((player.shortName));
        return;
      }
      if (currentIndex < 0) return;
      _duties[playerId] = edits.duty;
      final cleaned = _filterInstructions(edits.instructions, _slots[currentIndex]);
      if (cleaned.isEmpty) {
        _instructions.remove(playerId);
      } else {
        _instructions[playerId] = cleaned;
      }
      _message = null;
    });
  }

  List<Player> _nextOpponentPlayers() {
    final today = isoDate(_career.date);
    final fixtures = widget.data
        .fixturesOfClub(_career.clubId)
        .where((f) => !_career.results.containsKey(f.id) && f.date.compareTo(today) >= 0)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    if (fixtures.isEmpty) return const [];
    final fixture = fixtures.first;
    final opponentId = fixture.homeClubId == _career.clubId ? fixture.awayClubId : fixture.homeClubId;
    final players = widget.data
        .playersOfClub(opponentId)
        .where((p) => _career.playerState(p.id)?.isAvailable ?? true)
        .toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    return players.take(18).toList(growable: false);
  }

  void _changeFormation(String newFormation) {
    if (newFormation == _formation || !formationSlots.containsKey(newFormation)) return;
    final newSlots = formationSlots[newFormation]!;
    final available = _squad.where(_isAvailable).toList();
    final byId = {for (final p in _squad) p.id: p};

    final candidates = _lineup.whereType<String>().where(byId.containsKey).toList();
    final used = <String>{};
    final newLineup = List<String?>.filled(11, null);
    for (var i = 0; i < 11; i++) {
      final slot = newSlots[i];
      Player? best;
      var bestScore = double.negativeInfinity;
      for (final id in candidates) {
        if (used.contains(id)) continue;
        final p = byId[id]!;
        final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slot);
        final score = familiarity * 100.0 + ratingForSlot(p, slot) * 0.35 + (p.positions.contains(slot) ? 6.0 : 0.0);
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
      if (best == null) {
        for (final p in available) {
          if (used.contains(p.id)) continue;
          final familiarity = slotFamiliarity(positions: p.positions, primaryPosition: p.primaryPosition, slot: slot);
          final score = familiarity * 100.0 + ratingForSlot(p, slot) * 0.35;
          if (score > bestScore) {
            bestScore = score;
            best = p;
          }
        }
      }
      if (best != null) {
        used.add(best.id);
        newLineup[i] = best.id;
      }
    }

    final newBench = List<String?>.filled(7, null);
    var benchIndex = 0;
    for (final id in _bench) {
      if (benchIndex >= 7 || id == null) break;
      if (used.contains(id) || !byId.containsKey(id)) continue;
      newBench[benchIndex++] = id;
      used.add(id);
    }
    final rest = available.where((p) => !used.contains(p.id)).toList()..sort((a, b) => b.overall.compareTo(a.overall));
    for (final p in rest) {
      if (benchIndex >= 7) break;
      newBench[benchIndex++] = p.id;
      used.add(p.id);
    }

    setState(() {
      _formation = newFormation;
      _lineup = newLineup;
      _bench = newBench;
      _heldPlayerId = null;
      _message = null;
      _sanitizeAll();
    });
  }

  void _autoPick() {
    final plan = _draftPlan().copyWith(
      lineup: const [],
      bench: const [],
      playerDuties: const {},
      playerInstructions: const {},
    );
    final resolved = ResolvedTacticalPlan.resolve(
      data: widget.data,
      state: _career,
      clubId: _career.clubId,
      plan: plan,
      useUserSelection: true,
    );
    final lineup = List<String?>.filled(11, null);
    for (final slot in resolved.slots) {
      if (slot.index >= 0 && slot.index < 11) lineup[slot.index] = slot.player.id;
    }
    final bench = List<String?>.filled(7, null);
    for (var i = 0; i < 7 && i < resolved.bench.length; i++) {
      bench[i] = resolved.bench[i].id;
    }
    setState(() {
      _lineup = lineup;
      _bench = bench;
      _duties.clear();
      _instructions.clear();
      _heldPlayerId = null;
      _message = ArbStrings.ui_615;
    });
  }

  // ---------------------------------------------------------------------------
  // Сохранение
  // ---------------------------------------------------------------------------

  String _planSignature(TacticalPlan plan) {
    final duties = plan.playerDuties.entries.map((entry) => '${entry.key}=${entry.value.key}').toList()..sort();
    final instructions = plan.playerInstructions.entries
        .map((entry) => '${entry.key}:${entry.value.map((item) => '${item.type.key}:${item.targetPlayerId ?? ''}:${item.value ?? ''}').join(',')}')
        .toList()
      ..sort();
    return '${plan.formation}|${plan.mentality}|${plan.pressing}|${plan.tempo}|${plan.width}|'
        '${plan.passingStyle}|${plan.defensiveLine}|${plan.attackFocus}|${plan.lineup.join(',')}|'
        '${plan.bench.join(',')}|${duties.join(';')}|${instructions.join(';')}';
  }

  TacticalPlan _draftPlan() {
    final lineupIds = _lineup.whereType<String>().toList();
    final benchIds = _bench.whereType<String>().toList();
    final starters = lineupIds.toSet();
    final plan = TacticalPlan(
      formation: _formation,
      lineup: lineupIds,
      bench: benchIds,
      mentality: _mentality,
      pressing: _pressing,
      tempo: _tempo,
      width: _width,
      passingStyle: _passingStyle,
      defensiveLine: _defensiveLine,
      attackFocus: _attackFocus,
      playerDuties: {
        for (final entry in _duties.entries)
          if (starters.contains(entry.key)) entry.key: entry.value,
      },
      playerInstructions: {
        for (final entry in _instructions.entries)
          if (starters.contains(entry.key) && entry.value.isNotEmpty) entry.key: entry.value,
      },
      plannedSubstitutions: _plannedSubs,
    );
    return plan;
  }

  Future<void> _save() async {
    if (_lineup.length != 11 || _lineup.any((id) => id == null)) {
      setState(() => _message = ArbStrings.ui_616);
      return;
    }
    final lineupIds = _lineup.whereType<String>().toList();
    final benchIds = _bench.whereType<String>().toList();
    if (lineupIds.toSet().length != 11 || benchIds.toSet().length != benchIds.length) {
      setState(() => _message = ArbStrings.ui_617);
      return;
    }
    if (benchIds.any(lineupIds.contains)) {
      setState(() => _message = ArbStrings.ui_618);
      return;
    }
    for (final id in [...lineupIds, ...benchIds]) {
      final player = _playerById(id);
      if (player == null || !_isAvailable(player)) {
        setState(() => _message = ArbStrings.ui_619);
        return;
      }
    }
    _sanitizeAll();
    final plan = _draftPlan();
    final issues = plan.validate().where((issue) => issue.isError).toList();
    if (issues.isNotEmpty) {
      setState(() => _message = issues.first.message);
      return;
    }
    if (widget.editDraft) {
      Navigator.of(context).pop(plan);
      return;
    }
    _career.applyTacticalPlan(plan);
    if (widget.embedded) {
      setState(() => _message = ArbStrings.ui_620);
      await widget.onSaved?.call();
      return;
    }
    Navigator.of(context).pop(true);
  }

  void _applyPreset(_Preset preset) {
    setState(() {
      _mentality = preset.mentality;
      _pressing = preset.pressing;
      _tempo = preset.tempo;
      _width = preset.width;
      _passingStyle = preset.passingStyle;
      _defensiveLine = preset.defensiveLine;
      _attackFocus = preset.attackFocus;
      _message = ArbStrings.ui_1068((preset.name));
    });
  }

  // ---------------------------------------------------------------------------
  // Интерфейс
  // ---------------------------------------------------------------------------

  void _rebuild(VoidCallback fn) => setState(fn);

  bool get _phone => usePhoneLayout(context);
  bool get _phonePortrait => usePhonePortraitLayout(context);
  bool get _phoneLandscape => usePhoneLandscapeLayout(context);

  void _selectMobileTab(int tab) {
    setState(() {
      _mobileTab = tab;
      if (tab == 0) _tab = 0;
      if (tab == 1) _tab = 1;
      if (tab == 2) _tab = 2;
      if (tab == 3) _tab = 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final phone = _phone;
    final portrait = _phonePortrait;
    final landscape = _phoneLandscape;
    final smallLandscape = landscape && MediaQuery.sizeOf(context).width < 760;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(),
        SizedBox(height: phone ? (landscape ? 2 : 3) : 4),
        Expanded(
          child: portrait
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _mobileTab < 0 ? _buildPitchPanel() : _buildRightPanel(),
                    ),
                    const SizedBox(height: 4),
                    _buildMobileNav(),
                  ],
                )
              : (smallLandscape
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _mobileTab < 0 ? _buildPitchPanel() : _buildRightPanel(),
                        ),
                        const SizedBox(width: 4),
                        _buildLandscapeSideNav(),
                      ],
                    )
                  : AdaptiveRow(
                      breakpoint: 760,
                      children: [
                        Expanded(flex: landscape ? 60 : 56, child: _buildPitchPanel()),
                        SizedBox(width: landscape ? 5 : 7),
                        Expanded(flex: landscape ? 40 : 44, child: _buildRightPanel()),
                      ],
                    )),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 5 : 8, 4, phone ? 5 : 8, 5),
          child: body,
        ),
      ),
    );
  }

  Widget _buildMobileNav() {
    final items = <(IconData, String, int)>[
      (Icons.sports_soccer_rounded, ArbStrings.ui_1275, -1),
      (Icons.groups_2_outlined, ArbStrings.ui_284, 0),
      (Icons.tune_rounded, ArbStrings.ui_623, 1),
      (Icons.support_agent_rounded, ArbStrings.ui_624, 2),
      (Icons.compare_arrows_rounded, ArbStrings.ui_625, 3),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: InkWell(
                  key: ValueKey('tactics-mobile-tab-${item.$3}'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => _selectMobileTab(item.$3),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: _mobileTab == item.$3
                          ? AppColors.accent.withValues(alpha: 0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: _mobileTab == item.$3
                            ? AppColors.accent.withValues(alpha: 0.55)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.$1,
                          size: 17,
                          color: _mobileTab == item.$3 ? AppColors.accent : AppColors.textMuted,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: _mobileTab == item.$3 ? FontWeight.w800 : FontWeight.w600,
                            color: _mobileTab == item.$3 ? AppColors.accent : AppColors.textMuted,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Узкая боковая навигация для ландшафтного телефона: не отнимает высоту
  /// у поля и позволяет переключать поле/состав/установки/штаб/сравнение.
  Widget _buildLandscapeSideNav() {
    const items = <(IconData, String, int)>[
      (Icons.sports_soccer_rounded, ArbStrings.ui_1275, -1),
      (Icons.groups_2_outlined, ArbStrings.ui_284, 0),
      (Icons.tune_rounded, ArbStrings.ui_623, 1),
      (Icons.support_agent_rounded, ArbStrings.ui_624, 2),
      (Icons.compare_arrows_rounded, ArbStrings.ui_625, 3),
    ];
    return Container(
      width: 42,
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (final item in items)
            Expanded(
              child: Tooltip(
                message: item.$2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: InkWell(
                    key: ValueKey('tactics-landscape-tab-${item.$3}'),
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => _selectMobileTab(item.$3),
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: _mobileTab == item.$3
                            ? AppColors.accent.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: _mobileTab == item.$3
                              ? AppColors.accent.withValues(alpha: 0.55)
                              : Colors.transparent,
                        ),
                      ),
                      child: Icon(
                        item.$1,
                        size: 18,
                        color: _mobileTab == item.$3 ? AppColors.accent : AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final club = _club;
    final status = _lineupProblemText ?? _message;
    if (_phone) {
      final label = widget.editDraft ? ArbStrings.ui_622 : ArbStrings.saveButton;
      return SizedBox(
        height: _phoneLandscape ? 34 : 36,
        child: Row(
          children: [
            if (!widget.embedded) ...[
              _iconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: ArbStrings.back,
                onTap: _handleBack,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ArbStrings.ui_280,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, height: 1.05),
                  ),
                  Text(
                    status ?? club?.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: status == null ? FontWeight.w400 : FontWeight.w700,
                      color: status == null ? AppColors.textMuted : AppColors.warning,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 5),
            _iconButton(
              icon: Icons.auto_fix_high_rounded,
              tooltip: ArbStrings.ui_621,
              onTap: _autoPick,
            ),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: SizedBox(
                height: 34,
                child: FilledButton(
                  key: const ValueKey('save-tactics'),
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_rounded, size: 15),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          if (!widget.embedded) ...[
            _iconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: ArbStrings.back,
              onTap: _handleBack,
            ),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(ArbStrings.ui_280, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, height: 1.05)),
                Text(
                  club?.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.1),
                ),
              ],
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: status == null
                ? const SizedBox.shrink()
                : Text(
                    status,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 8.8, fontWeight: FontWeight.w700, color: AppColors.warning, height: 1.15),
                  ),
          ),
          const SizedBox(width: 6),
          _iconButton(
            icon: Icons.auto_fix_high_rounded,
            tooltip: ArbStrings.ui_621,
            onTap: _autoPick,
          ),
          const SizedBox(width: 5),
          SizedBox(
            height: 32,
            child: FilledButton.icon(
              key: const ValueKey('save-tactics'),
              onPressed: _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.check_rounded, size: 15),
              label: Text(widget.editDraft ? ArbStrings.ui_622 : ArbStrings.saveButton, style: const TextStyle(fontSize: 11.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightPanel() {
    final phone = _phone;
    final portrait = _phonePortrait;
    final landscape = _phoneLandscape;
    final tab = portrait ? math.max(0, _mobileTab) : _tab;
    return Container(
      padding: EdgeInsets.fromLTRB(
        phone ? (landscape ? 7 : 9) : 8,
        phone ? (landscape ? 5 : 8) : 6,
        phone ? (landscape ? 7 : 9) : 8,
        phone ? (landscape ? 5 : 6) : 6,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!portrait) ...[
            Row(
              children: [
                _tabButton(ArbStrings.ui_284, 0),
                const SizedBox(width: 3),
                _tabButton(ArbStrings.ui_623, 1),
                const SizedBox(width: 3),
                _tabButton(ArbStrings.ui_624, 2),
                const SizedBox(width: 3),
                _tabButton(ArbStrings.ui_625, 3),
              ],
            ),
            SizedBox(height: landscape ? 3 : 5),
          ],
          Expanded(
            child: tab == 0
                ? _buildSquadTab()
                : (tab == 1
                    ? _buildSettingsTab()
                    : (tab == 2 ? _buildAdvisorTab() : _buildComparisonTab())),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final selected = _tab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = index),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 25,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
              color: selected ? AppColors.accent : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSquadTab() {
    final phone = _phone;
    final short = phone && useShortLayout(context);
    final nonStarters = _nonStarters;
    final filtered = _filter == 'ALL'
        ? nonStarters
        : nonStarters.where((entry) => entry.player.positionGroup == _filter).toList();
    final lineIssue = _lineupProblemText;
    return LayoutBuilder(
      builder: (context, constraints) {
        // В очень низкой встроенной панели (например, ландшафт 640×360 внутри
        // экрана клуба) оставляем заголовок и прокручиваемый список, чтобы
        // фиксированная шапка вкладки не переполняла колонку.
        final tight = constraints.maxHeight < 140;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (lineIssue != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
            ),
            child: Text(
              lineIssue,
              maxLines: short ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: phone ? 9.5 : 8.5,
                fontWeight: FontWeight.w700,
                color: AppColors.warning,
                height: 1.2,
              ),
            ),
          ),
          SizedBox(height: short ? 3 : 4),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                ArbStrings.ui_626,
                style: TextStyle(
                  fontSize: phone ? 11.5 : 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            Text(
              '$_formation · 11',
              style: TextStyle(fontSize: phone ? 11.5 : 8.8, fontWeight: FontWeight.w800, color: AppColors.accent),
            ),
          ],
        ),
            if (!tight) ...[
              SizedBox(height: short ? 1 : 2),
              Text(
                ArbStrings.ui_627,
                maxLines: short ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: short ? 9.5 : (phone ? 10.5 : 8.5), color: AppColors.textDim, height: 1.25),
              ),
              SizedBox(height: short ? 4 : (phone ? 7 : 4)),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [('ALL', ArbStrings.ui_407), ('GK', ArbStrings.ui_628), ('DEF', ArbStrings.ui_605), ('MID', ArbStrings.ui_629), ('FWD', ArbStrings.ui_630)])
                      Padding(
                        padding: EdgeInsets.only(right: phone ? 5 : 3),
                        child: _smallFilterChip(entry.$2, _filter == entry.$1, () => setState(() => _filter = entry.$1)),
                      ),
                  ],
                ),
              ),
              SizedBox(height: short ? 4 : (phone ? 7 : 4)),
              _buildSavedLineupsBar(),
              SizedBox(height: short ? 3 : (phone ? 5 : 3)),
            ] else
              const SizedBox(height: 2),
            Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    ArbStrings.ui_631,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: phone ? 12 : 10, color: AppColors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final entry = filtered[index];
                    final p = entry.player;
                    final held = _heldPlayerId == p.id;
                    final ps = _career.playerState(p.id);
                    final retraining = ps?.isRetraining ?? false;
                    final content = Container(
                      margin: EdgeInsets.only(bottom: short ? 3 : (phone ? 5 : 3)),
                      padding: EdgeInsets.symmetric(
                        horizontal: phone ? 8 : 6,
                        vertical: short ? 5 : (phone ? 8 : 3),
                      ),
                      decoration: BoxDecoration(
                        color: held ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(phone ? 10 : 7),
                        border: Border.all(
                          color: held ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: phone ? 38 : 30,
                            alignment: Alignment.center,
                            padding: EdgeInsets.symmetric(vertical: phone ? 3 : 1.5),
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              positionLabel(p.primaryPosition),
                              style: TextStyle(
                                fontSize: phone ? 10 : 7.4,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          SizedBox(width: phone ? 8 : 5),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  p.shortName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: phone ? 13.5 : 10,
                                    fontWeight: FontWeight.w700,
                                    color: held ? AppColors.accent : AppColors.text,
                                  ),
                                ),
                                if (retraining)
                                  Text(
                                    ArbStrings.ui_1313((positionLabel(ps!.retrainPosition!)), (ps.retrainDaysLeft)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: phone ? 9 : 7.4,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.info,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            '${p.overall}',
                            style: TextStyle(
                              fontSize: phone ? 12.5 : 9.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.text,
                            ),
                          ),
                          SizedBox(width: phone ? 8 : 4),
                          SizedBox(
                            width: phone ? 46 : 34,
                            child: Text(
                              entry.onBench ? ArbStrings.ui_632 : ArbStrings.ui_633,
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: phone ? 9.5 : 7.6, color: AppColors.textDim),
                            ),
                          ),
                        ],
                      ),
                    );
                    // Долгое нажатие для перетаскивания, чтобы обычный свайп
                    // прокручивал список игроков, а не запускал drag-and-drop.
                    return LongPressDraggable<String>(
                      data: p.id,
                      feedback: Material(color: Colors.transparent, child: _benchDragFeedback(p.shortName)),
                      childWhenDragging: Opacity(opacity: 0.3, child: content),
                      child: GestureDetector(
                        key: ValueKey('squad-player-${p.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_compareFirstId != null) {
                            _completeComparison(p.id);
                          } else {
                            _tapNonStarter(p.id);
                          }
                        },
                        child: content,
                      ),
                    );
                  },
                ),
          ),
        ],
        );
      },
    );
  }

  Widget _buildSavedLineupsBar() {
    final phone = _phone;
    final saved = _career.savedPlans;
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(
                  ArbStrings.ui_1316,
                  style: TextStyle(
                    fontSize: phone ? 10 : 8.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 4),
                for (final plan in saved)
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: InkWell(
                      key: ValueKey('squad-preset-${plan.id}'),
                      borderRadius: BorderRadius.circular(7),
                      onTap: () => _loadPlanIntoDraft(
                        plan.plan,
                        ArbStrings.ui_1077((plan.name)),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          plan.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: phone ? 9.5 : 8.2,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
        InkWell(
          key: const ValueKey('save-squad-preset'),
          borderRadius: BorderRadius.circular(7),
          onTap: _saveVariantDialog,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
            ),
            child: Text(
              '+ ${ArbStrings.ui_1317}',
              style: TextStyle(
                fontSize: phone ? 9 : 8,
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _smallFilterChip(String label, bool selected, VoidCallback onTap) {
    final phone = _phone;
    final short = phone && useShortLayout(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: short ? 8 : (phone ? 10 : 7),
          vertical: short ? 4 : (phone ? 6 : 2.5),
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: phone ? 11.5 : 8.8,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildAdvisorTab() {
    final plan = _draftPlan();
    final key = '${_career.season}|${_career.isoDateValue}|${_career.results.length}|'
        '${_career.matchSummaries.length}|${_planSignature(plan)}';
    if (_advisorReport == null || _advisorKey != key) {
      _advisorReport = TacticsAdvisor.report(widget.data, _career, plan: plan);
      _advisorKey = key;
    }
    final report = _advisorReport!;
    final suggestions = report.suggestions.take(3).toList();
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExplainCard(
            title: ArbStrings.ui_1069((report.planLabel)),
            icon: Icons.support_agent_rounded,
            color: AppColors.teal,
            evidence: [
              ArbStrings.ui_922((report.opponentName), (report.againstNextOpponent ? ArbStrings.ui_1218 : ArbStrings.ui_1219)),
              ArbStrings.ui_1070((formatMetricNumber(report.userXg)), (formatMetricNumber(report.opponentXg)), ((report.possession * 100).round()), ((report.winProbability * 100).round())),
              for (final strength in report.strengths.take(2)) ArbStrings.ui_924((strength)),
              for (final weakness in report.weaknesses.take(2)) ArbStrings.ui_925((weakness)),
              for (final warning in report.fitWarnings.take(4)) warning,
            ],
            conclusion: suggestions.isEmpty
                ? ArbStrings.ui_634
                : ArbStrings.ui_635,
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < suggestions.length; i++) ...[
            ExplainCard(
              key: ValueKey('tactics-advisor-suggestion-$i'),
              title: '${i + 1}. ${suggestions[i].title}',
              icon: Icons.lightbulb_outline_rounded,
              evidence: [
                suggestions[i].rationale,
                suggestions[i].expectedEffect,
                suggestions[i].risk,
                if (suggestions[i].changes.isNotEmpty) ArbStrings.ui_1071((suggestions[i].changes.take(4).join('; '))),
              ],
              actions: [
                FilledButton.icon(
                  key: ValueKey('tactics-apply-suggestion-$i'),
                  onPressed: () => _applyAdvisorPlan(suggestions[i].plan, suggestions[i].title),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 14),
                  label: const Text(ArbStrings.ui_636),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (suggestions.isEmpty && report.fitWarnings.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                ArbStrings.ui_637,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
              ),
            ),
        ],
      ),
    );
  }

  void _applyAdvisorPlan(TacticalPlan plan, String title) {
    _loadPlanIntoDraft(plan, ArbStrings.ui_1072((title)));
  }

  void _loadPlanIntoDraft(TacticalPlan plan, String message) {
    final targetFormation = formationSlots.containsKey(plan.formation) ? plan.formation : _formation;
    final slots = formationSlots[targetFormation] ?? formationSlots['4-3-3']!;
    final lineupIds = plan.lineup.where((id) => _playerById(id) != null).toList();
    List<String?> newLineup;
    if (lineupIds.length == 11 && lineupIds.toSet().length == 11) {
      newLineup = List<String?>.filled(11, null);
      for (var i = 0; i < 11; i++) {
        newLineup[i] = lineupIds[i];
      }
    } else {
      // План без явного состава (например, текущая тактика карьеры с автоподбором):
      // подбираем состав под целевую схему.
      final resolved = ResolvedTacticalPlan.resolve(
        data: widget.data,
        state: _career,
        clubId: _career.clubId,
        plan: plan.copyWith(formation: targetFormation),
        useUserSelection: true,
      );
      newLineup = List<String?>.filled(slots.length, null);
      for (final slot in resolved.slots) {
        if (slot.index >= 0 && slot.index < newLineup.length) newLineup[slot.index] = slot.player.id;
      }
    }
    setState(() {
      _formation = targetFormation;
      _mentality = mentalityKeys.contains(plan.mentality) ? plan.mentality : _mentality;
      _attackFocus = attackFocusKeys.contains(plan.attackFocus) ? plan.attackFocus : _attackFocus;
      _pressing = plan.pressing.clamp(0, 2);
      _tempo = plan.tempo.clamp(0, 2);
      _width = plan.width.clamp(0, 2);
      _passingStyle = plan.passingStyle.clamp(0, 2);
      _defensiveLine = plan.defensiveLine.clamp(0, 2);
      _lineup = newLineup;
      _bench = List<String?>.filled(7, null);
      for (var i = 0; i < 7 && i < plan.bench.length; i++) {
        _bench[i] = plan.bench[i];
      }
      _duties
        ..clear()
        ..addAll(plan.playerDuties);
      _instructions
        ..clear()
        ..addAll({
          for (final entry in plan.playerInstructions.entries)
            entry.key: List<PlayerInstruction>.of(entry.value),
        });
      _plannedSubs = List<PlannedSubstitution>.of(plan.plannedSubstitutions);
      _sanitizePlannedSubs();
      _heldPlayerId = null;
      _message = message;
    });
  }

  Future<void> _handleBack() async {
    if (widget.editDraft) {
      Navigator.of(context).pop();
      return;
    }
    if (_isDraftDirty()) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            dialogContext.l10n.tacticsUnsavedTitle,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          content: Text(
            dialogContext.l10n.tacticsUnsavedBody,
            style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3),
          ),
          actions: [
            TextButton(
              key: const ValueKey('tactics-unsaved-stay'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(dialogContext.l10n.tacticsUnsavedStay),
            ),
            FilledButton(
              key: const ValueKey('tactics-unsaved-leave'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(dialogContext.l10n.tacticsUnsavedLeave),
            ),
          ],
        ),
      );
      if (leave != true || !mounted) return;
    }
    if (!mounted) return;
    if (_savedPlansDirty || _careerChanged) {
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _saveVariantDialog() async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _SavePlanVariantDialog(
        initialName: ArbStrings.ui_1073((_career.savedPlans.length + 1)),
      ),
    );
    if (name == null || !mounted) return;
    setState(() {
      _career.addSavedPlan(name, _draftPlan());
      _savedPlansDirty = true;
    });
    if (widget.onSaved != null) await widget.onSaved!.call();
  }

  Future<void> _deleteSavedPlan(String id) async {
    final name = _career.savedPlans
        .where((plan) => plan.id == id)
        .map((plan) => plan.name)
        .firstOrNull;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          dialogContext.l10n.tacticsDeletePlanTitle(name ?? ''),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: Text(
          dialogContext.l10n.tacticsDeletePlanBody,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3),
        ),
        actions: [
          TextButton(
            key: const ValueKey('tactics-delete-plan-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.l10n.cancel),
          ),
          FilledButton(
            key: const ValueKey('tactics-delete-plan-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.l10n.tacticsDeletePlanConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _career.removeSavedPlan(id);
      if (_compareSavedId == id) _compareSavedId = null;
      _savedPlansDirty = true;
    });
    if (widget.onSaved != null) widget.onSaved!.call();
  }

  Widget _compareChip(String label, bool selected, VoidCallback onTap, {Key? key, bool accent = false}) {
    final color = accent ? AppColors.teal : AppColors.accent;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? color.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.8,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? color : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _savedPlanButton(String label, {required VoidCallback onTap, Key? key, Color? color}) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigher,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: color ?? AppColors.accent),
        ),
      ),
    );
  }

  Widget _buildComparisonTab() {
    SavedTacticalPlan? selectedSaved;
    for (final saved in _career.savedPlans) {
      if (saved.id == _compareSavedId) selectedSaved = saved;
    }
    final currentPlan = _career.tacticalPlan;
    final base = selectedSaved?.plan ?? currentPlan;
    final baseTitle = selectedSaved == null ? ArbStrings.ui_638 : '«${selectedSaved.name}»';
    final candidate = _draftPlan();
    final comparisonKey = '${_career.season}|${_career.isoDateValue}|${_career.results.length}|'
        '${_career.matchSummaries.length}|${_planSignature(base)}|${_planSignature(candidate)}';
    if (_comparisonResult == null || _comparisonKey != comparisonKey) {
      _comparisonResult = TacticalComparison.compare(widget.data, _career, base: base, candidate: candidate);
      _comparisonKey = comparisonKey;
    }
    final comparison = _comparisonResult!;
    final verdictColor = comparison.improves
        ? AppColors.teal
        : (comparison.worsens ? AppColors.danger : AppColors.warning);
    final baseWord = selectedSaved == null ? ArbStrings.ui_639 : ArbStrings.ui_1074((selectedSaved.name));
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(ArbStrings.ui_1075((baseTitle)), icon: Icons.compare_arrows_rounded),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _compareChip(
                ArbStrings.ui_640,
                _compareSavedId == null,
                () => setState(() => _compareSavedId = null),
              ),
              for (final saved in _career.savedPlans)
                _compareChip(
                  saved.name,
                  _compareSavedId == saved.id,
                  () => setState(() => _compareSavedId = saved.id),
                ),
              _compareChip(
                ArbStrings.ui_641,
                false,
                _saveVariantDialog,
                key: const ValueKey('save-plan-variant'),
                accent: true,
              ),
            ],
          ),
          if (_career.savedPlans.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final saved in _career.savedPlans)
              Container(
                margin: const EdgeInsets.only(bottom: 3),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            saved.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            ArbStrings.ui_1076((saved.plan.formation), (mentalityLabelsRu[saved.plan.mentality] ?? saved.plan.mentality), (pressingLabelsRu[saved.plan.pressing.clamp(0, 2)])),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 8.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    _savedPlanButton(
                      ArbStrings.loadGame,
                      key: ValueKey('load-saved-plan-${saved.id}'),
                      onTap: () => _loadPlanIntoDraft(saved.plan, ArbStrings.ui_1077((saved.name))),
                    ),
                    const SizedBox(width: 3),
                    _savedPlanButton(
                      ArbStrings.ui_642,
                      key: ValueKey('delete-saved-plan-${saved.id}'),
                      color: AppColors.danger,
                      onTap: () => _deleteSavedPlan(saved.id),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 4),
          _comparisonRow(ArbStrings.ui_643, base.formation, candidate.formation),
          _comparisonRow(
            ArbStrings.ui_540,
            mentalityLabelsRu[base.mentality] ?? base.mentality,
            mentalityLabelsRu[candidate.mentality] ?? candidate.mentality,
          ),
          _comparisonRow(
            ArbStrings.ui_644,
            pressingLabelsRu[base.pressing.clamp(0, 2)],
            pressingLabelsRu[candidate.pressing.clamp(0, 2)],
          ),
          _comparisonRow(
            ArbStrings.ui_645,
            tempoLabelsRu[base.tempo.clamp(0, 2)],
            tempoLabelsRu[candidate.tempo.clamp(0, 2)],
          ),
          _comparisonRow(
            ArbStrings.ui_646,
            widthLabelsRu[base.width.clamp(0, 2)],
            widthLabelsRu[candidate.width.clamp(0, 2)],
          ),
          _comparisonRow(
            ArbStrings.ui_647,
            passingStyleLabelsRu[base.passingStyle.clamp(0, 2)],
            passingStyleLabelsRu[candidate.passingStyle.clamp(0, 2)],
          ),
          _comparisonRow(
            ArbStrings.ui_648,
            defensiveLineLabelsRu[base.defensiveLine.clamp(0, 2)],
            defensiveLineLabelsRu[candidate.defensiveLine.clamp(0, 2)],
          ),
          _comparisonRow(
            ArbStrings.ui_649,
            attackFocusLabelsRu[base.attackFocus] ?? base.attackFocus,
            attackFocusLabelsRu[candidate.attackFocus] ?? candidate.attackFocus,
          ),
          const SizedBox(height: 5),
          _comparisonMetric(ArbStrings.ui_650, comparison.baseXg, comparison.candidateXg, comparison.deltaXg, higherBetter: true),
          _comparisonMetric(
            ArbStrings.ui_651,
            comparison.baseOpponentXg,
            comparison.candidateOpponentXg,
            comparison.deltaOpponentXg,
            higherBetter: false,
          ),
          _comparisonMetric(
            ArbStrings.ui_652,
            comparison.basePossession * 100,
            comparison.candidatePossession * 100,
            comparison.deltaPossession * 100,
            higherBetter: true,
            digits: 0,
          ),
          _comparisonMetric(
            ArbStrings.ui_653,
            comparison.baseWinProbability * 100,
            comparison.candidateWinProbability * 100,
            comparison.deltaWinProbability * 100,
            higherBetter: true,
            digits: 0,
          ),
          _comparisonMetric(
            ArbStrings.ui_654,
            comparison.baseFamiliarity * 100,
            comparison.candidateFamiliarity * 100,
            comparison.deltaFamiliarity * 100,
            higherBetter: true,
            digits: 0,
          ),
          const SizedBox(height: 6),
          ExplainCard(
            title: comparison.improves
                ? ArbStrings.ui_1078((baseWord))
                : (comparison.worsens
                    ? ArbStrings.ui_1079((baseWord))
                    : ArbStrings.ui_655),
            icon: Icons.insights_rounded,
            color: verdictColor,
            evidence: [
              ArbStrings.ui_1080((comparison.deltaXgDiff >= 0 ? '+' : ''), (formatMetricNumber(comparison.deltaXgDiff)), (comparison.deltaXgDiff >= 0 ? ArbStrings.ui_1233 : baseWord)),
              for (final warning in comparison.warnings.take(3)) warning,
              for (final strength in comparison.strengths.take(2)) ArbStrings.ui_1081((strength)),
              for (final weakness in comparison.weaknesses.take(2)) ArbStrings.ui_1082((weakness)),
            ],
            actions: [
              OutlinedButton.icon(
                key: const ValueKey('reset-draft-to-current'),
                onPressed: () => _loadPlanIntoDraft(currentPlan, ArbStrings.ui_656),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
                icon: const Icon(Icons.restart_alt_rounded, size: 14),
                label: const Text(ArbStrings.ui_657),
              ),
              FilledButton.icon(
                key: const ValueKey('save-tactics-comparison'),
                onPressed: _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
                icon: const Icon(Icons.check_rounded, size: 14),
                label: const Text(ArbStrings.ui_658),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _comparisonRow(String label, String base, String candidate) {
    final changed = base != candidate;
    final phone = _phone;
    final fontSize = phone ? 11.5 : 9.5;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: phone ? 4 : 2, horizontal: 2),
      child: Row(
        children: [
          SizedBox(
            width: phone ? 104 : 86,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: phone ? 11 : 9.2, color: AppColors.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              base,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fontSize, color: AppColors.textMuted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Icon(Icons.arrow_forward_rounded, size: 11, color: AppColors.textDim),
          ),
          Expanded(
            child: Text(
              candidate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: changed ? FontWeight.w800 : FontWeight.w500,
                color: changed ? AppColors.accent : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _comparisonMetric(
    String label,
    double base,
    double candidate,
    double delta, {
    required bool higherBetter,
    int digits = 2,
  }) {
    final good = higherBetter ? delta > 0.005 : delta < -0.005;
    final bad = higherBetter ? delta < -0.005 : delta > 0.005;
    final color = good ? AppColors.teal : (bad ? AppColors.danger : AppColors.textMuted);
    final deltaText = '${delta >= 0 ? '+' : ''}${formatMetricNumber(delta, digits: digits)}';
    final phone = _phone;
    final fontSize = phone ? 11.5 : 9.5;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: phone ? 3.5 : 1.5, horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: phone ? 42 : 40,
            child: Text(
              formatMetricNumber(base, digits: digits),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: fontSize, color: AppColors.textMuted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Icon(Icons.arrow_forward_rounded, size: 11, color: AppColors.textDim),
          ),
          SizedBox(
            width: phone ? 42 : 40,
            child: Text(
              formatMetricNumber(candidate, digits: digits),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: phone ? 12 : 10, fontWeight: FontWeight.w900),
            ),
          ),
          SizedBox(
            width: phone ? 46 : 44,
            child: Text(
              deltaText,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: phone ? 11 : 9.2, fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _settingGroup(ArbStrings.ui_659, [
            for (final preset in _presets)
              _settingChip(preset.name, false, () => _applyPreset(preset), fontSize: 9),
          ]),
          _settingGroup(ArbStrings.ui_342, [
            for (final f in formationNames) _settingChip(f, _formation == f, () => _changeFormation(f)),
          ]),
          _settingGroup(ArbStrings.ui_343, [
            for (final key in mentalityKeys)
              _settingChip(mentalityLabelsRu[key] ?? key, _mentality == key, () => setState(() => _mentality = key)),
          ]),
          _settingGroup(ArbStrings.ui_344, [
            for (var i = 0; i < defensiveLineLabelsRu.length; i++)
              _settingChip(defensiveLineLabelsRu[i], _defensiveLine == i, () => setState(() => _defensiveLine = i)),
          ]),
          _settingGroup(ArbStrings.ui_345, [
            for (final key in attackFocusKeys)
              _settingChip(attackFocusLabelsRu[key] ?? key, _attackFocus == key, () => setState(() => _attackFocus = key)),
          ]),
          _settingGroup(ArbStrings.ui_346, [
            for (var i = 0; i < pressingLabelsRu.length; i++)
              _settingChip(pressingLabelsRu[i], _pressing == i, () => setState(() => _pressing = i)),
          ]),
          _settingGroup(ArbStrings.ui_347, [
            for (var i = 0; i < tempoLabelsRu.length; i++)
              _settingChip(tempoLabelsRu[i], _tempo == i, () => setState(() => _tempo = i)),
          ]),
          _settingGroup(ArbStrings.ui_348, [
            for (var i = 0; i < widthLabelsRu.length; i++)
              _settingChip(widthLabelsRu[i], _width == i, () => setState(() => _width = i)),
          ]),
          _settingGroup(ArbStrings.ui_349, [
            for (var i = 0; i < passingStyleLabelsRu.length; i++)
              _settingChip(passingStyleLabelsRu[i], _passingStyle == i, () => setState(() => _passingStyle = i)),
          ]),
          _buildPlannedSubsSection(),
        ],
      ),
    );
  }

  Widget _buildPlannedSubsSection() {
    final phone = _phone;
    final lineupIds = _lineup.whereType<String>().toList();
    final benchIds = _bench.whereType<String>().toList();
    final canAdd = _plannedSubs.length < 5 && lineupIds.isNotEmpty && benchIds.isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 9 : 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ArbStrings.ui_1340,
                  style: TextStyle(
                    fontSize: phone ? 10.5 : 8.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
              SizedBox(
                height: 26,
                child: OutlinedButton.icon(
                  key: const ValueKey('planned-sub-add'),
                  onPressed: canAdd ? () => _openPlannedSubDialog() : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    minimumSize: const Size(0, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: Text(ArbStrings.ui_1341, style: TextStyle(fontSize: phone ? 10 : 9)),
                ),
              ),
            ],
          ),
          SizedBox(height: phone ? 4 : 3),
          Text(
            ArbStrings.ui_1342,
            style: TextStyle(
              fontSize: phone ? 9.5 : 8.2,
              color: AppColors.textDim,
              height: 1.25,
            ),
          ),
          if (_plannedSubs.isEmpty) ...[
            SizedBox(height: phone ? 4 : 3),
            Text(
              ArbStrings.ui_1343,
              style: TextStyle(fontSize: phone ? 10 : 8.6, color: AppColors.textMuted),
            ),
          ] else ...[
            SizedBox(height: phone ? 5 : 4),
            for (var i = 0; i < _plannedSubs.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Container(
                  key: ValueKey('planned-sub-item-$i'),
                  padding: EdgeInsets.symmetric(horizontal: phone ? 8 : 6, vertical: phone ? 6 : 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          "${_plannedSubs[i].minute}'",
                          style: TextStyle(
                            fontSize: phone ? 10.5 : 9,
                            fontWeight: FontWeight.w900,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${_playerById(_plannedSubs[i].outPlayerId)?.shortName ?? '?'} → '
                          '${_playerById(_plannedSubs[i].inPlayerId)?.shortName ?? '?'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: phone ? 11 : 9, fontWeight: FontWeight.w700),
                        ),
                      ),
                      InkWell(
                        key: ValueKey('planned-sub-edit-$i'),
                        onTap: () => _openPlannedSubDialog(index: i),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.edit_rounded, size: 15, color: AppColors.textMuted),
                        ),
                      ),
                      InkWell(
                        key: ValueKey('planned-sub-delete-$i'),
                        onTap: () => setState(() => _plannedSubs.removeAt(i)),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.close_rounded, size: 15, color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openPlannedSubDialog({int? index}) async {
    final lineupIds = _lineup.whereType<String>().toList();
    final benchIds = _bench.whereType<String>().toList();
    if (lineupIds.isEmpty || benchIds.isEmpty) return;
    final editing = index != null && index >= 0 && index < _plannedSubs.length
        ? _plannedSubs[index]
        : null;
    final usedIn = <String>{
      for (var i = 0; i < _plannedSubs.length; i++)
        if (i != index) _plannedSubs[i].inPlayerId,
    };
    final usedOut = <String>{
      for (var i = 0; i < _plannedSubs.length; i++)
        if (i != index) _plannedSubs[i].outPlayerId,
    };
    final availableOut = lineupIds.where((id) => !usedOut.contains(id)).toList();
    final availableIn = benchIds.where((id) => !usedIn.contains(id)).toList();
    if (availableOut.isEmpty || availableIn.isEmpty) return;
    var minute = editing?.minute.clamp(1, 90) ?? 60;
    var outId = editing != null && availableOut.contains(editing.outPlayerId)
        ? editing.outPlayerId
        : availableOut.first;
    var inId = editing != null && availableIn.contains(editing.inPlayerId)
        ? editing.inPlayerId
        : availableIn.first;
    final result = await showDialog<PlannedSubstitution>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          String label(String id) {
            final p = _playerById(id);
            return p == null ? id : '${p.shortName} (${p.primaryPosition})';
          }

          Widget dropdown({
            required Key key,
            required int value,
            required List<int> values,
            required ValueChanged<int> onChanged,
            required String Function(int) labelBuilder,
          }) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  key: key,
                  value: value,
                  isExpanded: true,
                  dropdownColor: AppColors.surface,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text),
                  items: [
                    for (final v in values)
                      DropdownMenuItem<int>(value: v, child: Text(labelBuilder(v), overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => onChanged(v));
                  },
                ),
              ),
            );
          }

          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: Text(
              editing == null ? ArbStrings.ui_1344 : ArbStrings.ui_1345,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
            ),
            content: SizedBox(
              width: 360,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(ArbStrings.ui_1346, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    dropdown(
                      key: const ValueKey('planned-sub-minute'),
                      value: minute,
                      values: [for (var m = 1; m <= 90; m++) m],
                      onChanged: (v) => minute = v,
                      labelBuilder: (m) => "$m'",
                    ),
                    const SizedBox(height: 10),
                    const Text(ArbStrings.ui_1347, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    dropdown(
                      key: const ValueKey('planned-sub-out'),
                      value: availableOut.indexOf(outId),
                      values: [for (var i = 0; i < availableOut.length; i++) i],
                      onChanged: (v) => outId = availableOut[v],
                      labelBuilder: (i) => label(availableOut[i]),
                    ),
                    const SizedBox(height: 10),
                    const Text(ArbStrings.ui_1348, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    dropdown(
                      key: const ValueKey('planned-sub-in'),
                      value: availableIn.indexOf(inId),
                      values: [for (var i = 0; i < availableIn.length; i++) i],
                      onChanged: (v) => inId = availableIn[v],
                      labelBuilder: (i) => label(availableIn[i]),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ArbStrings.ui_1349,
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text(ArbStrings.cancel),
              ),
              FilledButton(
                key: const ValueKey('planned-sub-confirm'),
                onPressed: () => Navigator.of(dialogContext).pop(
                  PlannedSubstitution(minute: minute, outPlayerId: outId, inPlayerId: inId),
                ),
                child: const Text(ArbStrings.confirm),
              ),
            ],
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index != null && index >= 0 && index < _plannedSubs.length) {
        _plannedSubs[index] = result;
      } else {
        _plannedSubs.add(result);
      }
      _sanitizePlannedSubs();
    });
  }

  Widget _settingGroup(String title, List<Widget> chips) {
    final phone = _phone;
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 9 : 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: phone ? 10.5 : 8.1,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.textMuted,
            ),
          ),
          SizedBox(height: phone ? 5 : 3),
          Wrap(spacing: phone ? 6 : 4, runSpacing: phone ? 6 : 4, children: chips),
        ],
      ),
    );
  }

  Widget _settingChip(String label, bool selected, VoidCallback onTap, {double fontSize = 10}) {
    final phone = _phone;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(phone ? 9 : 7),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 8, vertical: phone ? 8 : 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(phone ? 9 : 7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: phone ? math.max(fontSize, 11.5) : fontSize,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.text,
          ),
        ),
      ),
    );
  }
}

String _shortName(String shortName) {
  final trimmed = shortName.trim();
  if (trimmed.isEmpty) return '?';
  final parts = trimmed.split(RegExp(r'\s+'));
  if (parts.length == 1) return parts.first;
  return parts.last;
}

class _SavePlanVariantDialog extends StatefulWidget {
  const _SavePlanVariantDialog({required this.initialName});

  final String initialName;

  @override
  State<_SavePlanVariantDialog> createState() => _SavePlanVariantDialogState();
}

class _SavePlanVariantDialogState extends State<_SavePlanVariantDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(ArbStrings.ui_660, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: const TextStyle(fontSize: 12.5),
        decoration: const InputDecoration(hintText: ArbStrings.ui_661),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(ArbStrings.cancel),
        ),
        FilledButton(
          key: const ValueKey('confirm-save-plan-variant'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text(ArbStrings.ui_662),
        ),
      ],
    );
  }
}
