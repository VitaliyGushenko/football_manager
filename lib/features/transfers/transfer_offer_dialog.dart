import 'dart:async';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';

Future<bool?> showBuyPlayerDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String playerId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _BuyPlayerDialog(
      data: data,
      career: career,
      playerId: playerId,
      onChanged: onChanged,
    ),
  );
}

Future<bool?> showLoanPlayerDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String playerId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _LoanPlayerDialog(
      data: data,
      career: career,
      playerId: playerId,
      onChanged: onChanged,
    ),
  );
}

class _BuyPlayerDialog extends StatefulWidget {
  const _BuyPlayerDialog({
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
  State<_BuyPlayerDialog> createState() => _BuyPlayerDialogState();
}

class _BuyPlayerDialogState extends State<_BuyPlayerDialog> {
  late int _asking;
  late int _demand;
  late int _fee;
  late int _wage;
  late int _years;
  String _role = 'first_team';
  String? _message;
  bool _messageGood = false;
  bool _accepted = false;

  @override
  void initState() {
    super.initState();
    _asking = TransferEngine.askingPrice(widget.data, widget.career, widget.playerId);
    _demand = TransferEngine.wageDemand(widget.data, widget.career, widget.playerId, widget.career.clubId);
    _fee = _asking;
    _wage = _demand;
    _years = PlayerTalks.preferredContractYears(widget.data, widget.playerId);
  }

  int get _feeStep {
    if (_asking >= 20000000) return 1000000;
    if (_asking >= 2000000) return 100000;
    return 10000;
  }

  int get _wageStep => math.max(500, ((_demand * 0.05) / 500).round() * 500);

  void _submit() {
    final result = TransferEngine.bidForPlayer(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      feeEur: _fee,
      wageEur: _wage,
      years: _years,
      rolePromise: _role,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) {
        _accepted = true;
      }
      if (result.nextFeeEur != null) _fee = result.nextFeeEur!;
      if (result.nextWageEur != null) _wage = result.nextWageEur!;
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
    if (player == null || ps == null) return const SizedBox.shrink();
    final seller = ps.clubId == null ? null : widget.data.clubById(ps.clubId!);
    final buyingState = widget.career.clubState(widget.career.clubId);
    final wageRoom = math.max(
      0,
      (buyingState?.wageBudgetEurPerWeek ?? 0) - TransferEngine.wageBill(widget.career, widget.career.clubId),
    );
    final isFree = ps.clubId == null;

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 430),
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
                        isFree ? 'Свободный агент · ${player.shortName}' : 'Трансфер · ${player.shortName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(_accepted),
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    MetricPill(label: 'Клуб', value: seller?.name ?? 'Свободный агент'),
                    MetricPill(label: 'Позиция', value: positionLabel(player.primaryPosition)),
                    MetricPill(label: 'Рейтинг', value: '${player.overall}', valueColor: ratingColor(player.overall)),
                    if (!isFree)
                      MetricPill(label: 'Цена', value: formatEuro(_asking), valueColor: AppColors.warning),
                    MetricPill(label: 'Запрос', value: formatWage(_demand), valueColor: AppColors.teal),
                    MetricPill(label: 'Бюджет', value: formatEuro(buyingState?.transferBudgetEur ?? 0)),
                    MetricPill(label: 'Зарплата', value: 'свободно ${formatEuro(wageRoom)}/нед'),
                  ],
                ),
                if (!isFree) ...[
                  const SizedBox(height: 7),
                  const SectionTitle('Сумма трансфера', icon: Icons.payments_outlined),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      IconButton(
                        onPressed: !_accepted && _fee > _feeStep
                            ? () => setState(() => _fee = math.max(0, _fee - _feeStep))
                            : null,
                        tooltip: 'Уменьшить сумму',
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                      ),
                      Expanded(
                        child: Container(
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            formatEuro(_fee),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: !_accepted ? () => setState(() => _fee = _fee + _feeStep) : null,
                        tooltip: 'Увеличить сумму',
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                const SectionTitle('Зарплата', icon: Icons.account_balance_wallet_outlined),
                const SizedBox(height: 4),
                Row(
                  children: [
                    IconButton(
                      onPressed: !_accepted && _wage > 500
                          ? () => setState(() => _wage = math.max(500, _wage - _wageStep))
                          : null,
                      tooltip: 'Уменьшить зарплату',
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                    ),
                    Expanded(
                      child: Container(
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          formatWage(_wage),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: !_accepted ? () => setState(() => _wage = _wage + _wageStep) : null,
                      tooltip: 'Увеличить зарплату',
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                    ),
                  ],
                ),
                if (!_accepted) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: _DropdownBox<int>(
                          value: _years,
                          items: [for (var y = 1; y <= 5; y++) y],
                          labelOf: (y) => '$y лет',
                          onChanged: (value) => setState(() => _years = value),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 2,
                        child: _DropdownBox<String>(
                          value: _role,
                          items: squadRoleLabelsRu.keys.toList(),
                          labelOf: (key) => 'Роль: ${squadRoleLabelsRu[key] ?? key}',
                          onChanged: (value) => setState(() => _role = value),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 6),
                  _MessageBox(message: _message!, good: _messageGood),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (!_accepted) ...[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Отмена'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.send_rounded, size: 15),
                        label: Text(isFree ? 'Подписать контракт' : 'Предложить'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('Готово'),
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

class _LoanPlayerDialog extends StatefulWidget {
  const _LoanPlayerDialog({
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
  State<_LoanPlayerDialog> createState() => _LoanPlayerDialogState();
}

class _LoanPlayerDialogState extends State<_LoanPlayerDialog> {
  int _share = 50;
  String _role = 'first_team';
  String? _message;
  bool _messageGood = false;
  bool _accepted = false;

  void _submit() {
    final result = TransferEngine.loanRequest(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      loanWageSharePct: _share,
      rolePromise: _role,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) _accepted = true;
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
    if (player == null || ps == null) return const SizedBox.shrink();
    final seller = ps.clubId == null ? null : widget.data.clubById(ps.clubId!);
    final shareWage = (ps.weeklyWageEur * _share / 100).round();
    final wageRoom = math.max(
      0,
      (widget.career.clubState(widget.career.clubId)?.wageBudgetEurPerWeek ?? 0) -
          TransferEngine.wageBill(widget.career, widget.career.clubId),
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 430),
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
                        'Аренда · ${player.shortName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(_accepted),
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    MetricPill(label: 'Клуб', value: seller?.name ?? '—'),
                    MetricPill(label: 'Позиция', value: positionLabel(player.primaryPosition)),
                    MetricPill(label: 'Возраст', value: ageText(player.age)),
                    MetricPill(label: 'Зарплата игрока', value: formatWage(ps.weeklyWageEur)),
                    MetricPill(label: 'Ваша доля', value: '${formatWage(shareWage)}/нед', valueColor: AppColors.accent),
                    MetricPill(label: 'Свободно', value: '${formatEuro(wageRoom)}/нед'),
                  ],
                ),
                const SizedBox(height: 8),
                const SectionTitle('Доля зарплаты', icon: Icons.percent_rounded),
                const SizedBox(height: 5),
                Row(
                  children: [
                    for (final value in const [50, 75, 100]) ...[
                      if (value != 50) const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          selected: _share == value,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          selectedColor: AppColors.accent.withValues(alpha: 0.15),
                          backgroundColor: AppColors.surfaceHigh,
                          side: BorderSide(
                            color: _share == value ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              '$value%',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _share == value ? FontWeight.w800 : FontWeight.w600,
                                color: _share == value ? AppColors.accent : AppColors.textMuted,
                              ),
                            ),
                          ),
                          onSelected: _accepted ? null : (_) => setState(() => _share = value),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                if (!_accepted)
                  _DropdownBox<String>(
                    value: _role,
                    items: squadRoleLabelsRu.keys.toList(),
                    labelOf: (key) => 'Роль: ${squadRoleLabelsRu[key] ?? key}',
                    onChanged: (value) => setState(() => _role = value),
                  ),
                if (_message != null) ...[
                  const SizedBox(height: 6),
                  _MessageBox(message: _message!, good: _messageGood),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (!_accepted) ...[
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Отмена'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        onPressed: _submit,
                        icon: const Icon(Icons.send_rounded, size: 15),
                        label: const Text('Запросить аренду'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('Готово'),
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

class _DropdownBox<T> extends StatelessWidget {
  const _DropdownBox({
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          dropdownColor: AppColors.surfaceHigh,
          icon: const Icon(Icons.expand_more, size: 15, color: AppColors.textMuted),
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.text),
          items: [
            for (final item in items)
              DropdownMenuItem<T>(
                value: item,
                child: Text(labelOf(item), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.message, required this.good});

  final String message;
  final bool good;

  @override
  Widget build(BuildContext context) {
    final color = good ? AppColors.teal : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color, height: 1.25),
      ),
    );
  }
}
