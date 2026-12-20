import 'dart:async';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
Future<void> showPlayerActionsDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String playerId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _PlayerActionsDialog(
      data: data,
      career: career,
      playerId: playerId,
      onChanged: onChanged,
    ),
  );
}

Future<TalkOutcome?> showContractNegotiationDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String playerId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<TalkOutcome>(
    context: context,
    builder: (_) => _ContractNegotiationDialog(
      data: data,
      career: career,
      playerId: playerId,
      onChanged: onChanged,
    ),
  );
}

class _PlayerActionsDialog extends StatefulWidget {
  const _PlayerActionsDialog({
    required this.data,
    required this.career,
    required this.playerId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String playerId;
  final Future<void> Function()? onChanged;

  @override
  State<_PlayerActionsDialog> createState() => _PlayerActionsDialogState();
}

class _PlayerActionsDialogState extends State<_PlayerActionsDialog> {
  String? _message;
  bool _messageGood = true;

  Player? get _player => widget.data.playerById(widget.playerId);
  PlayerState? get _ps => widget.career.playerState(widget.playerId);

  void _notify() {
    final callback = widget.onChanged;
    if (callback != null) unawaited(callback());
  }

  void _applyTalk(TalkOutcome outcome) {
    setState(() {
      _message = outcome.message;
      _messageGood = outcome.changed && outcome.positive;
    });
    if (outcome.changed) _notify();
  }

  Future<void> _openNegotiation() async {
    final result = await showContractNegotiationDialog(
      context,
      data: widget.data,
      career: widget.career,
      playerId: widget.playerId,
      onChanged: widget.onChanged,
    );
    if (!mounted) return;
    if (result != null) {
      setState(() {
        _message = result.message;
        _messageGood = result.accepted;
      });
    }
  }

  Future<void> _terminate() async {
    final player = _player;
    final ps = _ps;
    if (player == null || ps == null) return;
    final end = parseIsoDate(ps.contractUntil);
    final current = DateTime(widget.career.date.year, widget.career.date.month, widget.career.date.day);
    final weeks = math.max(0, end.difference(current).inDays) / 7.0;
    final compensation = weeks <= 0 ? 0 : (ps.weeklyWageEur * weeks * 0.30 / 1000).round() * 1000;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(ArbStrings.ui_1046((player.shortName)), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: Text(
          ArbStrings.ui_1047((formatEuroShort(compensation))),
          style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(ArbStrings.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(ArbStrings.ui_492),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final outcome = PlayerTalks.terminateContract(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
    );
    if (outcome.changed) {
      _notify();
      if (mounted) Navigator.of(context).pop();
    } else {
      setState(() {
        _message = outcome.message;
        _messageGood = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    final ps = _ps;
    final club = widget.career.clubId;
    if (player == null || ps == null || ps.clubId != club) {
      return Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Panel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(ArbStrings.ui_493, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text(ArbStrings.close)),
              ],
            ),
          ),
        ),
      );
    }
    final currentClub = widget.data.clubById(club);
    final primary = colorFromHex(currentClub?.colors.primary ?? '#1B5E20');
    final secondary = colorFromHex(currentClub?.colors.secondary ?? '#FFFFFF');

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 430),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PlayerAvatar(seed: player.id, primary: primary, secondary: secondary, size: 38),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${player.shortName} · ${positionLabel(player.primaryPosition)} · ${ageText(player.age)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          ArbStrings.ui_494,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: ArbStrings.close,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  MetricPill(
                    label: ArbStrings.ui_495,
                    value: moraleText(ps.morale),
                    valueColor: moraleColor(ps.morale),
                  ),
                  MetricPill(label: ArbStrings.ui_265, value: formText(ps.form), valueColor: formColor(ps.form)),
                  MetricPill(label: ArbStrings.ui_496, value: formatWage(ps.weeklyWageEur)),
                  MetricPill(label: ArbStrings.ui_497, value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—'),
                  if (ps.promisedRole == 'starter')
                    MetricPill(label: ArbStrings.ui_498, value: ArbStrings.ui_499, valueColor: AppColors.accent),
                  if (ps.injuryWeeks > 0)
                    MetricPill(label: ArbStrings.ui_500, value: ArbStrings.ui_1048((ps.injuryWeeks)), valueColor: AppColors.danger),
                  if (ps.suspensionMatches > 0)
                    MetricPill(label: ArbStrings.ui_501, value: ArbStrings.ui_1049((ps.suspensionMatches)), valueColor: AppColors.danger),
                ],
              ),
              if (_message != null) ...[
                const SizedBox(height: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: (_messageGood ? AppColors.teal : AppColors.warning).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: (_messageGood ? AppColors.teal : AppColors.warning).withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _message!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _messageGood ? AppColors.teal : AppColors.warning,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SectionTitle(ArbStrings.ui_502, icon: Icons.chat_bubble_outline_rounded),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _ActionButton(
                            label: ArbStrings.ui_503,
                            icon: Icons.thumb_up_alt_outlined,
                            onTap: () => _applyTalk(PlayerTalks.praise(widget.data, widget.career, widget.playerId)),
                          ),
                          _ActionButton(
                            label: ArbStrings.ui_504,
                            icon: Icons.favorite_border_rounded,
                            onTap: () => _applyTalk(PlayerTalks.reassure(widget.data, widget.career, widget.playerId)),
                          ),
                          _ActionButton(
                            label: ArbStrings.ui_505,
                            icon: Icons.thumb_down_alt_outlined,
                            onTap: () => _applyTalk(PlayerTalks.criticize(widget.data, widget.career, widget.playerId)),
                          ),
                          _ActionButton(
                            label: ArbStrings.ui_506,
                            icon: Icons.star_border_rounded,
                            onTap: () => _applyTalk(PlayerTalks.promisePlayingTime(widget.data, widget.career, widget.playerId)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const SectionTitle(ArbStrings.ui_497, icon: Icons.description_outlined),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _ActionButton(
                            label: ArbStrings.ui_507,
                            icon: Icons.edit_note_rounded,
                            accent: true,
                            onTap: _openNegotiation,
                          ),
                          _ActionButton(
                            label: ArbStrings.ui_508,
                            icon: Icons.link_off_rounded,
                            danger: true,
                            onTap: _terminate,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ArbStrings.ui_509,
                        style: TextStyle(fontSize: 10, color: AppColors.textDim, height: 1.25),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.accent = false,
    this.danger = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool accent;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : (accent ? AppColors.accent : AppColors.text);
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: color.withValues(alpha: danger || accent ? 0.5 : 0.18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContractNegotiationDialog extends StatefulWidget {
  const _ContractNegotiationDialog({
    required this.data,
    required this.career,
    required this.playerId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String playerId;
  final Future<void> Function()? onChanged;

  @override
  State<_ContractNegotiationDialog> createState() => _ContractNegotiationDialogState();
}

class _ContractNegotiationDialogState extends State<_ContractNegotiationDialog> {
  late int _offer;
  late int _years;
  String? _message;
  bool _messageGood = false;
  bool _accepted = false;
  TalkOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    final demand = PlayerTalks.contractDemandWage(widget.data, widget.career, widget.playerId);
    _offer = demand > 0 ? demand : 1000;
    _years = PlayerTalks.preferredContractYears(widget.data, widget.playerId);
  }

  int get _demand => PlayerTalks.contractDemandWage(widget.data, widget.career, widget.playerId);

  int get _step => math.max(500, ((_demand * 0.05) / 500).round() * 500);

  void _propose() {
    final result = PlayerTalks.proposeContract(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      weeklyWageEur: _offer,
      years: _years,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) {
        _accepted = true;
        _outcome = result;
      } else if (result.countered && result.demandWageEur != null) {
        _offer = result.demandWageEur!;
      }
    });
    if (result.accepted) {
      final callback = widget.onChanged;
      if (callback != null) unawaited(callback());
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.data.playerById(widget.playerId);
    final ps = widget.career.playerState(widget.playerId);
    if (player == null || ps == null) {
      return const SizedBox.shrink();
    }
    final demand = _demand;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 420),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ArbStrings.ui_1050((player.shortName)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(_outcome),
                      tooltip: ArbStrings.close,
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    MetricPill(label: ArbStrings.ui_510, value: formatWage(ps.weeklyWageEur)),
                    MetricPill(
                      label: ArbStrings.ui_511,
                      value: ps.contractUntil.length >= 4 ? ps.contractUntil.substring(0, 4) : '—',
                    ),
                    MetricPill(
                      label: ArbStrings.ui_512,
                      value: formatWage(demand),
                      valueColor: AppColors.warning,
                    ),
                    MetricPill(
                      label: ArbStrings.ui_513,
                      value: ArbStrings.ui_1051((PlayerTalks.preferredContractYears(widget.data, widget.playerId))),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (!_accepted) ...[
                  const SectionTitle(ArbStrings.ui_514, icon: Icons.edit_note_rounded),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      IconButton(
                        onPressed: _offer > 500 ? () => setState(() => _offer = math.max(500, _offer - _step)) : null,
                        tooltip: ArbStrings.ui_515,
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                      ),
                      Expanded(
                        child: Container(
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            formatWage(_offer),
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.accent),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() => _offer = _offer + _step),
                        tooltip: ArbStrings.ui_516,
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _years,
                            isDense: true,
                            dropdownColor: AppColors.surfaceHigh,
                            icon: Icon(Icons.expand_more, size: 15, color: AppColors.textMuted),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text),
                            items: [
                              for (var y = 1; y <= 5; y++)
                                DropdownMenuItem<int>(value: y, child: Text(ArbStrings.ui_1051((y)))),
                            ],
                            onChanged: (value) {
                              if (value != null) setState(() => _years = value);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _offer = demand),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.teal,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(ArbStrings.ui_517, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: (_messageGood ? AppColors.teal : AppColors.warning).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: (_messageGood ? AppColors.teal : AppColors.warning).withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      _message!,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _messageGood ? AppColors.teal : AppColors.warning,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (!_accepted) ...[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(null),
                        child: const Text(ArbStrings.close),
                      ),
                      FilledButton.icon(
                        onPressed: _propose,
                        icon: const Icon(Icons.send_rounded, size: 15),
                        label: const Text(ArbStrings.ui_518),
                      ),
                    ] else
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(_outcome),
                        child: const Text(ArbStrings.ui_437),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
