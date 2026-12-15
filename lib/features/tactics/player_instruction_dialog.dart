import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Результат редактирования карточки игрока в конструкторе тактики.
class PlayerEdits {
  const PlayerEdits({
    required this.duty,
    required this.instructions,
    this.setHeld = false,
  });

  final PlayerDuty duty;
  final List<PlayerInstruction> instructions;

  /// Если true — диалог не меняет указания, а включает режим перестановки игрока.
  final bool setHeld;
}

/// Карточка игрока на поле: роль и индивидуальные указания в рамках слота.
class PlayerInstructionsDialog extends StatefulWidget {
  const PlayerInstructionsDialog({
    super.key,
    required this.player,
    required this.slot,
    required this.initialDuty,
    required this.initialInstructions,
    required this.familiarity,
    this.opponentPlayers = const [],
    this.targetNames = const {},
  });

  final Player player;
  final String slot;
  final PlayerDuty initialDuty;
  final List<PlayerInstruction> initialInstructions;
  final double familiarity;
  final List<Player> opponentPlayers;
  final Map<String, String> targetNames;

  @override
  State<PlayerInstructionsDialog> createState() => _PlayerInstructionsDialogState();
}

class _PlayerInstructionsDialogState extends State<PlayerInstructionsDialog> {
  late PlayerDuty _duty;
  late List<PlayerInstruction> _instructions;
  String? _message;

  int get _limit => instructionLimitForSlot(widget.slot);

  @override
  void initState() {
    super.initState();
    _duty = widget.initialDuty;
    _instructions = List<PlayerInstruction>.of(widget.initialInstructions);
  }

  List<IndividualInstruction> get _availableTypes => IndividualInstruction.values
      .where((type) => type.isAllowedForSlot(widget.slot))
      .toList(growable: false);

  bool _hasType(IndividualInstruction type) => _instructions.any((i) => i.type == type);

  PlayerInstruction? _instructionOf(IndividualInstruction type) {
    for (final i in _instructions) {
      if (i.type == type) return i;
    }
    return null;
  }

  void _toggleSimple(IndividualInstruction type) {
    setState(() {
      _message = null;
      if (_hasType(type)) {
        _instructions.removeWhere((i) => i.type == type);
        return;
      }
      if (_instructions.length >= _limit) {
        _message = _limit == 1
            ? 'Вратарю доступно одно указание.'
            : 'Можно выбрать не больше двух указаний. Снимите одно из активных.';
        return;
      }
      _instructions.add(PlayerInstruction(type));
    });
  }

  void _setGk(String value) {
    setState(() {
      _message = null;
      final existing = _instructionOf(IndividualInstruction.gkDistribution);
      if (existing?.value == value) {
        _instructions.removeWhere((i) => i.type == IndividualInstruction.gkDistribution);
      } else {
        _instructions.removeWhere((i) => i.type == IndividualInstruction.gkDistribution);
        _instructions.add(PlayerInstruction.gkDistribution(value));
      }
    });
  }

  Future<void> _pickManMarkTarget() async {
    if (_hasType(IndividualInstruction.manMark)) {
      setState(() {
        _instructions.removeWhere((i) => i.type == IndividualInstruction.manMark);
        _message = null;
      });
      return;
    }
    if (_instructions.length >= _limit) {
      setState(() => _message = 'Можно выбрать не больше двух указаний. Снимите одно из активных.');
      return;
    }
    if (widget.opponentPlayers.isEmpty) {
      setState(() => _message = 'Персональная опека настраивается перед конкретным матчем: соперник ещё не определён.');
      return;
    }
    final targetId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Кого персонально опекать?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        content: SizedBox(
          width: 290,
          height: 210,
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: widget.opponentPlayers.length,
            itemBuilder: (context, index) {
              final p = widget.opponentPlayers[index];
              return InkWell(
                key: ValueKey('mark-target-${p.id}'),
                onTap: () => Navigator.of(dialogContext).pop(p.id),
                borderRadius: BorderRadius.circular(7),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          positionLabel(p.primaryPosition),
                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          p.shortName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text('${p.overall}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.accent)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
    if (targetId == null || !mounted) return;
    setState(() {
      _message = null;
      _instructions.add(PlayerInstruction.manMark(targetId));
    });
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = math.min(screen.width - 24, 580.0);
    final height = math.min(screen.height * 0.90, 330.0);
    final isGk = widget.slot == 'GK';
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      widget.player.squadNumber?.toString() ?? positionLabel(widget.player.primaryPosition),
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.player.shortName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, height: 1.05),
                        ),
                        Text(
                          '${positionLabel(widget.slot)} · ${familiarityLabel(widget.familiarity)} · ${widget.player.overall}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: widget.familiarity >= 0.99
                                ? AppColors.textMuted
                                : widget.familiarity >= 0.80
                                    ? AppColors.warning
                                    : AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'открывает возможности и цену указаний',
                      style: TextStyle(fontSize: 8.2, color: AppColors.textMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isGk) ...[
                        const _DialogLabel('РОЛЬ В СХЕМЕ'),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final duty in PlayerDuty.values)
                              _chip(
                                key: ValueKey('duty-${duty.key}'),
                                label: duty.label,
                                selected: _duty == duty,
                                onTap: () => setState(() => _duty = duty),
                              ),
                          ],
                        ),
                        const SizedBox(height: 7),
                      ],
                      _DialogLabel('ИНДИВИДУАЛЬНЫЕ УКАЗАНИЯ · ${_instructions.length}/$_limit'),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final type in _availableTypes)
                            if (type == IndividualInstruction.gkDistribution) ...[
                              _chip(
                                key: const ValueKey('instruction-gk-short'),
                                label: 'Ввод: короткий',
                                selected: _instructionOf(type)?.value == 'short',
                                tooltip: '${type.effectSummary} Риск: ${type.riskSummary}',
                                onTap: () => _setGk('short'),
                              ),
                              _chip(
                                key: const ValueKey('instruction-gk-long'),
                                label: 'Ввод: длинный',
                                selected: _instructionOf(type)?.value == 'long',
                                tooltip: '${type.effectSummary} Риск: ${type.riskSummary}',
                                onTap: () => _setGk('long'),
                              ),
                            ] else if (type == IndividualInstruction.manMark)
                              _chip(
                                key: const ValueKey('instruction-manMark'),
                                label: _manMarkLabel(),
                                selected: _hasType(type),
                                tooltip: '${type.effectSummary} Риск: ${type.riskSummary}',
                                onTap: _pickManMarkTarget,
                              )
                            else
                              _chip(
                                key: ValueKey('instruction-${type.key}'),
                                label: type.label,
                                selected: _hasType(type),
                                tooltip: '${type.effectSummary} Риск: ${type.riskSummary}',
                                onTap: () => _toggleSimple(type),
                              ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Наведите на указание, чтобы увидеть эффект и цену. Активные указания отмечаются на поле.',
                        style: TextStyle(fontSize: 8.4, color: AppColors.textDim, height: 1.2),
                      ),
                    ],
                  ),
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 3),
                Text(
                  _message!,
                  style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.warning, height: 1.2),
                ),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  TextButton.icon(
                    key: const ValueKey('move-player'),
                    onPressed: () => Navigator.of(context).pop(PlayerEdits(
                      duty: _duty,
                      instructions: List<PlayerInstruction>.unmodifiable(_instructions),
                      setHeld: true,
                    )),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 14),
                    label: const Text('Переставить', style: TextStyle(fontSize: 10.5)),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Отмена', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    key: const ValueKey('done-player-edits'),
                    onPressed: () {
                      final limit = _limit;
                      final cleaned = <PlayerInstruction>[];
                      for (final item in _instructions) {
                        if (cleaned.length >= limit) break;
                        if (!item.isValid || !item.type.isAllowedForSlot(widget.slot)) continue;
                        cleaned.add(item);
                      }
                      Navigator.of(context).pop(PlayerEdits(
                        duty: _duty,
                        instructions: List<PlayerInstruction>.unmodifiable(cleaned),
                      ));
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      minimumSize: const Size(0, 30),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Готово', style: TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _manMarkLabel() {
    final existing = _instructionOf(IndividualInstruction.manMark);
    if (existing == null) return IndividualInstruction.manMark.label;
    final name = widget.targetNames[existing.targetPlayerId] ?? existing.targetPlayerId ?? '?';
    return 'Опека: $name';
  }

  Widget _chip({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final chip = InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check_rounded, size: 11, color: AppColors.accent),
              const SizedBox(width: 2),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? AppColors.accent : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
  }
}

class _DialogLabel extends StatelessWidget {
  const _DialogLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 8.1, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
    );
  }
}
