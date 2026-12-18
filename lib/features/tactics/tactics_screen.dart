import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/widgets.dart';
import 'player_instruction_dialog.dart';
import 'tactical_board.dart';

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
    name: 'Сбалансированный',
    mentality: 'balanced',
    pressing: 1,
    tempo: 1,
    width: 1,
    passingStyle: 1,
    defensiveLine: 1,
    attackFocus: 'balanced',
  ),
  _Preset(
    name: 'Высокий прессинг',
    mentality: 'positive',
    pressing: 2,
    tempo: 2,
    width: 1,
    passingStyle: 1,
    defensiveLine: 2,
    attackFocus: 'balanced',
  ),
  _Preset(
    name: 'Низкий блок',
    mentality: 'cautious',
    pressing: 0,
    tempo: 0,
    width: 0,
    passingStyle: 2,
    defensiveLine: 0,
    attackFocus: 'balanced',
  ),
  _Preset(
    name: 'Быстрый фланговый футбол',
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
  final Map<String, PlayerDuty> _duties = {};
  final Map<String, List<PlayerInstruction>> _instructions = {};

  String? _heldPlayerId;
  String? _message;
  int _tab = 0; // 0 — состав, 1 — установки, 2 — штаб, 3 — сравнение
  String _filter = 'ALL';
  bool _showArrows = true;
  bool _showLinks = true;
  bool _savedPlansDirty = false;
  String? _compareSavedId;
  String? _advisorKey;
  TacticsReport? _advisorReport;
  String? _comparisonKey;
  TacticalComparison? _comparisonResult;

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

    final resolved = ResolvedTacticalPlan.resolve(
      data: widget.data,
      state: career,
      clubId: career.clubId,
      plan: plan.copyWith(formation: _formation),
      useUserSelection: true,
    );
    _lineup = List<String?>.filled(11, null);
    for (final slot in resolved.slots) {
      if (slot.index >= 0 && slot.index < 11) _lineup[slot.index] = slot.player.id;
    }
    _bench = List<String?>.filled(7, null);
    for (var i = 0; i < 7 && i < resolved.bench.length; i++) {
      _bench[i] = resolved.bench[i].id;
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
  }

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

  void _sanitizeAll() {
    final starters = _lineup.whereType<String>().toSet();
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
      _message = '${player?.shortName ?? 'Игрок'}: выберите слот на поле или на скамейке.';
    });
  }

  void _onSlotTap(int index) {
    final held = _heldPlayerId;
    if (held != null) {
      _place(held, _Target.lineup(index));
      return;
    }
    final id = _lineup[index];
    if (id == null) {
      setState(() => _message = 'Выберите игрока из запаса или резерва, чтобы занять слот.');
      return;
    }
    _openPlayerDialog(id, index);
  }

  void _onBenchTap(int index) {
    final held = _heldPlayerId;
    if (held != null) {
      _place(held, _Target.bench(index));
      return;
    }
    final id = _bench[index];
    if (id == null) {
      setState(() => _message = 'Выберите игрока из списка справа, чтобы поставить его на скамейку.');
      return;
    }
    _tapNonStarter(id);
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
              failure = 'Нельзя оставить стартовый состав из 10 игроков: нет доступной замены.';
            } else {
              lineup[oldLine] = replacement.id;
              bench[target.index] = playerId;
            }
          } else {
            bench[target.index] = playerId;
            lineup[oldLine] = displaced;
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
          bench[oldBench] = displaced;
        } else {
          lineup[index] = playerId;
          if (displaced != null) {
            final freeBench = bench.indexOf(null);
            if (freeBench >= 0) bench[freeBench] = displaced;
            // Если скамейка заполнена, вытесненный игрок просто уходит в резерв.
          }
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
    final currentIndex = _lineup.indexOf(playerId);
    setState(() {
      if (edits.setHeld) {
        _heldPlayerId = playerId;
        _message = '${player.shortName}: выберите слот на поле или на скамейке.';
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
    final byId = {for (final p in available) p.id: p};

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
      _message = 'Состав подобран автоматически с учётом пригодности и свежести.';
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
    );
    return plan;
  }

  Future<void> _save() async {
    if (_lineup.length != 11 || _lineup.any((id) => id == null)) {
      setState(() => _message = 'Заполните стартовый состав: нужно 11 игроков.');
      return;
    }
    final lineupIds = _lineup.whereType<String>().toList();
    final benchIds = _bench.whereType<String>().toList();
    if (lineupIds.toSet().length != 11 || benchIds.toSet().length != benchIds.length) {
      setState(() => _message = 'В составе или на скамейке есть повторяющиеся игроки.');
      return;
    }
    if (benchIds.any(lineupIds.contains)) {
      setState(() => _message = 'Игрок не может быть одновременно в составе и на скамейке.');
      return;
    }
    for (final id in [...lineupIds, ...benchIds]) {
      final player = _playerById(id);
      if (player == null || !_isAvailable(player)) {
        setState(() => _message = 'Уберите травмированных или дисквалифицированных игроков.');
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
      setState(() => _message = 'Тактика сохранена.');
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
      _message = 'Пресет «${preset.name}» применён к установкам.';
    });
  }

  // ---------------------------------------------------------------------------
  // Интерфейс
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(),
        const SizedBox(height: 4),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 56, child: _buildPitchPanel()),
              const SizedBox(width: 7),
              Expanded(flex: 44, child: _buildRightPanel()),
            ],
          ),
        ),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 5),
          child: body,
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final club = _club;
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          if (!widget.embedded) ...[
            _iconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Назад',
              onTap: _handleBack,
            ),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Тактика', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, height: 1.05)),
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
            child: _message == null
                ? const SizedBox.shrink()
                : Text(
                    _message!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 8.8, fontWeight: FontWeight.w700, color: AppColors.warning, height: 1.15),
                  ),
          ),
          const SizedBox(width: 6),
          _iconButton(
            icon: Icons.auto_fix_high_rounded,
            tooltip: 'Автоподбор состава',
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
              label: Text(widget.editDraft ? 'Применить к матчу' : 'Сохранить', style: const TextStyle(fontSize: 11.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconButton({required IconData icon, required String tooltip, required VoidCallback onTap}) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.text),
        ),
      ),
    );
  }

  Widget _layerChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: active ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.2,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildPitchPanel() {
    final benchCount = _bench.whereType<String>().length;
    final held = _playerById(_heldPlayerId);
    final board = TacticalBoardData.buildFromLineup(
      data: widget.data,
      state: _career,
      plan: _draftPlan(),
      lineup: _lineup,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // На узких экранах колонка запаса компактнее, на широких — шире,
        // чтобы имена читались, а поле получало максимум высоты.
        final railWidth = constraints.maxWidth < 360 ? 72.0 : 92.0;
        const boardGap = 5.0;
        const fieldAspect = 68 / 105;
        final innerWidth = math.max(1.0, constraints.maxWidth - 10);
        final boardAreaHeight = math.max(1.0, constraints.maxHeight - 6 - 20);
        final maxFieldWidth = math.max(1.0, innerWidth - railWidth - boardGap - 4);
        final fieldHeight = math.min(
          math.max(1.0, boardAreaHeight - 4),
          maxFieldWidth / fieldAspect,
        );
        final fieldWidth = fieldHeight * fieldAspect;
        return Container(
          padding: const EdgeInsets.fromLTRB(5, 3, 5, 3),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 18,
                child: Row(
                  children: [
                    Text(
                      'АТАКА ↑',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _layerChip('Стрелки', _showArrows, () => setState(() => _showArrows = !_showArrows)),
                    const SizedBox(width: 4),
                    _layerChip('Связи', _showLinks, () => setState(() => _showLinks = !_showLinks)),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        'Сыгранность ${(board.averageCohesion * 100).round()}%',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: AppColors.teal),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: fieldWidth + 4,
                      height: fieldHeight + 4,
                      child: TacticalBoardPitch(
                        data: board,
                        onSlotTap: _onSlotTap,
                        onDropOnSlot: _onDropSlot,
                        heldPlayerId: _heldPlayerId,
                        showArrows: _showArrows,
                        showLinks: _showLinks,
                      ),
                    ),
                    const SizedBox(width: boardGap),
                    SizedBox(
                      width: railWidth,
                      height: boardAreaHeight,
                      child: _buildBenchRail(benchCount, held),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBenchRail(int benchCount, Player? held) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'СКАМЕЙКА · $benchCount/7',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 7.8, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.textMuted),
        ),
        const SizedBox(height: 1),
        SizedBox(
          height: 11,
          child: Text(
            held != null ? 'Выбран: ${held.shortName}' : 'Перетащите или нажмите',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 7.2,
              fontWeight: held != null ? FontWeight.w800 : FontWeight.w400,
              color: held != null ? AppColors.accent : AppColors.textDim,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: Column(
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(height: 2),
                Expanded(child: _benchSlot(i)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _benchSlot(int index) {
    final id = _bench[index];
    final player = _playerById(id);
    final held = player != null && _heldPlayerId == player.id;
    final label = player == null ? '+' : _shortName(player.shortName);

    Widget content = Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: held
            ? AppColors.accent.withValues(alpha: 0.18)
            : (player == null ? AppColors.surfaceHigh.withValues(alpha: 0.5) : AppColors.surfaceHigh),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: held ? AppColors.accent.withValues(alpha: 0.8) : AppColors.border,
          width: held ? 1.4 : 1,
        ),
      ),
      child: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: player == null ? 11 : 8.2,
          height: 1.05,
          fontWeight: player == null ? FontWeight.w500 : FontWeight.w700,
          color: player == null ? AppColors.textDim : (held ? AppColors.accent : AppColors.text),
        ),
      ),
    );

    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => _onDropBench(index, details.data),
      builder: (context, candidate, rejected) {
        final hovered = candidate.isNotEmpty;
        final child = player == null
            ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _onBenchTap(index), child: content)
            : Draggable<String>(
                data: player.id,
                feedback: Material(color: Colors.transparent, child: _benchDragFeedback(player.shortName)),
                childWhenDragging: Opacity(opacity: 0.3, child: content),
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _onBenchTap(index), child: content),
              );
        return AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            boxShadow: hovered
                ? [BoxShadow(color: AppColors.accent.withValues(alpha: 0.5), blurRadius: 8, spreadRadius: 1)]
                : null,
          ),
          child: child,
        );
      },
    );
  }

  Widget _benchDragFeedback(String name) {
    return Container(
      width: 56,
      height: 30,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6)],
      ),
      child: Text(
        _shortName(name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.onAccent),
      ),
    );
  }

  Widget _buildRightPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _tabButton('Состав', 0),
              const SizedBox(width: 3),
              _tabButton('Установки', 1),
              const SizedBox(width: 3),
              _tabButton('Штаб', 2),
              const SizedBox(width: 3),
              _tabButton('Сравнение', 3),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: _tab == 0
                ? _buildSquadTab()
                : (_tab == 1
                    ? _buildSettingsTab()
                    : (_tab == 2 ? _buildAdvisorTab() : _buildComparisonTab())),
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
    final nonStarters = _nonStarters;
    final filtered = _filter == 'ALL'
        ? nonStarters
        : nonStarters.where((entry) => entry.player.positionGroup == _filter).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'СТАРТОВЫЙ СОСТАВ',
                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
              ),
            ),
            Text(
              '$_formation · 11',
              style: TextStyle(fontSize: 8.8, fontWeight: FontWeight.w800, color: AppColors.accent),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Нажмите на игрока на поле — откроется карточка с ролью и указаниями. Перетаскивайте игроков или выбирайте их нажатием.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 8.5, color: AppColors.textDim, height: 1.2),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in const [('ALL', 'Все'), ('GK', 'Вр'), ('DEF', 'Защ'), ('MID', 'Пз'), ('FWD', 'Нап')])
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: _smallFilterChip(entry.$2, _filter == entry.$1, () => setState(() => _filter = entry.$1)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'Все доступные игроки — в стартовом составе.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final entry = filtered[index];
                    final p = entry.player;
                    final held = _heldPlayerId == p.id;
                    final content = Container(
                      margin: const EdgeInsets.only(bottom: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: held ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: held ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              positionLabel(p.primaryPosition),
                              style: TextStyle(fontSize: 7.4, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              p.shortName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: held ? AppColors.accent : AppColors.text,
                              ),
                            ),
                          ),
                          Text(
                            '${p.overall}',
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: AppColors.text),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 34,
                            child: Text(
                              entry.onBench ? 'скам.' : 'запас',
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 7.6, color: AppColors.textDim),
                            ),
                          ),
                        ],
                      ),
                    );
                    return Draggable<String>(
                      data: p.id,
                      feedback: Material(color: Colors.transparent, child: _benchDragFeedback(p.shortName)),
                      childWhenDragging: Opacity(opacity: 0.3, child: content),
                      child: GestureDetector(
                        key: ValueKey('squad-player-${p.id}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _tapNonStarter(p.id),
                        child: content,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _smallFilterChip(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.8,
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
            title: 'Разбор штаба: ${report.planLabel}',
            icon: Icons.support_agent_rounded,
            color: AppColors.teal,
            evidence: [
              'Оценка против ${report.opponentName}'
                  '${report.againstNextOpponent ? ' (ближайший матч)' : ' (типичный соперник лиги)'}.',
              'Прогноз: xG ${formatMetricNumber(report.userXg)} — ${formatMetricNumber(report.opponentXg)}, '
                  'владение ${(report.possession * 100).round()}%, победа ${(report.winProbability * 100).round()}%.',
              for (final strength in report.strengths.take(2)) 'Сильно: $strength',
              for (final weakness in report.weaknesses.take(2)) 'Слабо: $weakness',
              for (final warning in report.fitWarnings.take(4)) warning,
            ],
            conclusion: suggestions.isEmpty
                ? 'Модель не нашла заметных улучшений для текущего плана.'
                : 'Рекомендации ниже проверены тактической моделью — состав и установки можно применить сразу.',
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
                if (suggestions[i].changes.isNotEmpty) 'Изменения: ${suggestions[i].changes.take(4).join('; ')}',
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
                  label: const Text('Применить вариант'),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (suggestions.isEmpty && report.fitWarnings.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Тактика соответствует составу: критичных несоответствий ролей и качеств нет.',
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
              ),
            ),
        ],
      ),
    );
  }

  void _applyAdvisorPlan(TacticalPlan plan, String title) {
    _loadPlanIntoDraft(plan, 'Применён вариант штаба: $title. Нажмите «Сохранить», чтобы закрепить.');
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
      _heldPlayerId = null;
      _message = message;
    });
  }

  void _handleBack() {
    if (_savedPlansDirty) {
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _saveVariantDialog() async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _SavePlanVariantDialog(
        initialName: 'Вариант ${_career.savedPlans.length + 1}',
      ),
    );
    if (name == null || !mounted) return;
    setState(() {
      _career.addSavedPlan(name, _draftPlan());
      _savedPlansDirty = true;
    });
    if (widget.embedded) await widget.onSaved?.call();
  }

  void _deleteSavedPlan(String id) {
    setState(() {
      _career.removeSavedPlan(id);
      if (_compareSavedId == id) _compareSavedId = null;
      _savedPlansDirty = true;
    });
    if (widget.embedded) widget.onSaved?.call();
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
    final baseTitle = selectedSaved == null ? 'сейчас' : '«${selectedSaved.name}»';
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
    final baseWord = selectedSaved == null ? 'текущей тактики' : 'варианта «${selectedSaved.name}»';
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Сравнение тактик: $baseTitle → черновик', icon: Icons.compare_arrows_rounded),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _compareChip(
                'Текущая тактика',
                _compareSavedId == null,
                () => setState(() => _compareSavedId = null),
              ),
              for (final saved in _career.savedPlans)
                _compareChip(
                  saved.name,
                  _compareSavedId == saved.id,
                  () => setState(() => _compareSavedId = saved.id),
                ),
              if (!widget.editDraft)
                _compareChip(
                  '+ Сохранить черновик',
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
                            '${saved.plan.formation} · ${mentalityLabelsRu[saved.plan.mentality] ?? saved.plan.mentality} · '
                            'прессинг: ${pressingLabelsRu[saved.plan.pressing.clamp(0, 2)]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 8.5, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    _savedPlanButton(
                      'Загрузить',
                      key: ValueKey('load-saved-plan-${saved.id}'),
                      onTap: () => _loadPlanIntoDraft(saved.plan, 'Загружен вариант «${saved.name}» в черновик.'),
                    ),
                    if (!widget.editDraft) ...[
                      const SizedBox(width: 3),
                      _savedPlanButton(
                        'Удалить',
                        key: ValueKey('delete-saved-plan-${saved.id}'),
                        color: AppColors.danger,
                        onTap: () => _deleteSavedPlan(saved.id),
                      ),
                    ],
                  ],
                ),
              ),
          ],
          const SizedBox(height: 4),
          _comparisonRow('Схема', base.formation, candidate.formation),
          _comparisonRow(
            'Ментальность',
            mentalityLabelsRu[base.mentality] ?? base.mentality,
            mentalityLabelsRu[candidate.mentality] ?? candidate.mentality,
          ),
          _comparisonRow(
            'Прессинг',
            pressingLabelsRu[base.pressing.clamp(0, 2)],
            pressingLabelsRu[candidate.pressing.clamp(0, 2)],
          ),
          _comparisonRow(
            'Темп',
            tempoLabelsRu[base.tempo.clamp(0, 2)],
            tempoLabelsRu[candidate.tempo.clamp(0, 2)],
          ),
          _comparisonRow(
            'Ширина',
            widthLabelsRu[base.width.clamp(0, 2)],
            widthLabelsRu[candidate.width.clamp(0, 2)],
          ),
          _comparisonRow(
            'Стиль паса',
            passingStyleLabelsRu[base.passingStyle.clamp(0, 2)],
            passingStyleLabelsRu[candidate.passingStyle.clamp(0, 2)],
          ),
          _comparisonRow(
            'Линия обороны',
            defensiveLineLabelsRu[base.defensiveLine.clamp(0, 2)],
            defensiveLineLabelsRu[candidate.defensiveLine.clamp(0, 2)],
          ),
          _comparisonRow(
            'Акцент атаки',
            attackFocusLabelsRu[base.attackFocus] ?? base.attackFocus,
            attackFocusLabelsRu[candidate.attackFocus] ?? candidate.attackFocus,
          ),
          const SizedBox(height: 5),
          _comparisonMetric('xG за матч', comparison.baseXg, comparison.candidateXg, comparison.deltaXg, higherBetter: true),
          _comparisonMetric(
            'xG соперника',
            comparison.baseOpponentXg,
            comparison.candidateOpponentXg,
            comparison.deltaOpponentXg,
            higherBetter: false,
          ),
          _comparisonMetric(
            'Владение, %',
            comparison.basePossession * 100,
            comparison.candidatePossession * 100,
            comparison.deltaPossession * 100,
            higherBetter: true,
            digits: 0,
          ),
          _comparisonMetric(
            'Шанс победы, %',
            comparison.baseWinProbability * 100,
            comparison.candidateWinProbability * 100,
            comparison.deltaWinProbability * 100,
            higherBetter: true,
            digits: 0,
          ),
          _comparisonMetric(
            'Знакомство с тактикой, %',
            comparison.baseFamiliarity * 100,
            comparison.candidateFamiliarity * 100,
            comparison.deltaFamiliarity * 100,
            higherBetter: true,
            digits: 0,
          ),
          const SizedBox(height: 6),
          ExplainCard(
            title: comparison.improves
                ? 'Модель: черновик лучше $baseWord'
                : (comparison.worsens
                    ? 'Модель: черновик хуже $baseWord'
                    : 'Модель: разница в пределах погрешности'),
            icon: Icons.insights_rounded,
            color: verdictColor,
            evidence: [
              'Разница xG: ${comparison.deltaXgDiff >= 0 ? '+' : ''}${formatMetricNumber(comparison.deltaXgDiff)} '
                  'в пользу ${comparison.deltaXgDiff >= 0 ? 'черновика' : baseWord}.',
              for (final warning in comparison.warnings.take(3)) warning,
              for (final strength in comparison.strengths.take(2)) 'Плюс: $strength',
              for (final weakness in comparison.weaknesses.take(2)) 'Минус: $weakness',
            ],
            actions: [
              OutlinedButton.icon(
                key: const ValueKey('reset-draft-to-current'),
                onPressed: () => _loadPlanIntoDraft(currentPlan, 'Черновик сброшен к текущей тактике.'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
                icon: const Icon(Icons.restart_alt_rounded, size: 14),
                label: const Text('Сбросить к текущей'),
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
                label: const Text('Сохранить как основную'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _comparisonRow(String label, String base, String candidate) {
    final changed = base != candidate;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
      child: Row(
        children: [
          SizedBox(
            width: 86,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.2, color: AppColors.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              base,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 3),
            child: Icon(Icons.arrow_forward_rounded, size: 11, color: AppColors.textDim),
          ),
          Expanded(
            child: Text(
              candidate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5, horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              formatMetricNumber(base, digits: digits),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 3),
            child: Icon(Icons.arrow_forward_rounded, size: 11, color: AppColors.textDim),
          ),
          SizedBox(
            width: 40,
            child: Text(
              formatMetricNumber(candidate, digits: digits),
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              deltaText,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 9.2, fontWeight: FontWeight.w800, color: color),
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
          _settingGroup('ПРЕСЕТЫ', [
            for (final preset in _presets)
              _settingChip(preset.name, false, () => _applyPreset(preset), fontSize: 9),
          ]),
          _settingGroup('СХЕМА', [
            for (final f in formationNames) _settingChip(f, _formation == f, () => _changeFormation(f)),
          ]),
          _settingGroup('МЕНТАЛЬНОСТЬ', [
            for (final key in mentalityKeys)
              _settingChip(mentalityLabelsRu[key] ?? key, _mentality == key, () => setState(() => _mentality = key)),
          ]),
          _settingGroup('ЛИНИЯ ОБОРОНЫ', [
            for (var i = 0; i < defensiveLineLabelsRu.length; i++)
              _settingChip(defensiveLineLabelsRu[i], _defensiveLine == i, () => setState(() => _defensiveLine = i)),
          ]),
          _settingGroup('АКЦЕНТ АТАКИ', [
            for (final key in attackFocusKeys)
              _settingChip(attackFocusLabelsRu[key] ?? key, _attackFocus == key, () => setState(() => _attackFocus = key)),
          ]),
          _settingGroup('ПРЕССИНГ', [
            for (var i = 0; i < pressingLabelsRu.length; i++)
              _settingChip(pressingLabelsRu[i], _pressing == i, () => setState(() => _pressing = i)),
          ]),
          _settingGroup('ТЕМП', [
            for (var i = 0; i < tempoLabelsRu.length; i++)
              _settingChip(tempoLabelsRu[i], _tempo == i, () => setState(() => _tempo = i)),
          ]),
          _settingGroup('ШИРИНА', [
            for (var i = 0; i < widthLabelsRu.length; i++)
              _settingChip(widthLabelsRu[i], _width == i, () => setState(() => _width = i)),
          ]),
          _settingGroup('СТИЛЬ ПАСА', [
            for (var i = 0; i < passingStyleLabelsRu.length; i++)
              _settingChip(passingStyleLabelsRu[i], _passingStyle == i, () => setState(() => _passingStyle = i)),
          ]),
        ],
      ),
    );
  }

  Widget _settingGroup(String title, List<Widget> chips) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 8.1, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
          ),
          const SizedBox(height: 3),
          Wrap(spacing: 4, runSpacing: 4, children: chips),
        ],
      ),
    );
  }

  Widget _settingChip(String label, bool selected, VoidCallback onTap, {double fontSize = 10}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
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
      title: const Text('Сохранить вариант тактики', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: const TextStyle(fontSize: 12.5),
        decoration: const InputDecoration(hintText: 'Название варианта'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          key: const ValueKey('confirm-save-plan-variant'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Сохранить вариант'),
        ),
      ],
    );
  }
}
