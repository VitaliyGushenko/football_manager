import 'dart:async';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../common/format.dart';
import '../common/widgets.dart';

/// Ручной ввод денежной суммы: поддерживает пробелы, €, а также сокращения
/// «млн»/«m» и «к»/«k» (например, «25 000 000» или «25,5 млн»).
int? parseMoneyInput(String raw) {
  var text = raw.trim().toLowerCase().replaceAll('\u00a0', '').replaceAll(' ', '');
  if (text.isEmpty) return null;
  text = text.replaceAll('€', '').replaceAll('_', '');
  var multiplier = 1.0;
  if (text.endsWith('млн') || text.endsWith('m')) {
    multiplier = 1000000;
    text = text.endsWith('млн') ? text.substring(0, text.length - 3) : text.substring(0, text.length - 1);
  } else if (text.endsWith('тыс') || text.endsWith('k')) {
    multiplier = 1000;
    text = text.endsWith('тыс') ? text.substring(0, text.length - 3) : text.substring(0, text.length - 1);
  }
  text = text.replaceAll(',', '.');
  final parsed = double.tryParse(text);
  if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed < 0) return null;
  final value = (parsed * multiplier).round();
  return value < 0 ? null : value;
}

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
  late final TextEditingController _feeController;
  late final TextEditingController _wageController;
  int _negotiationRound = 0;
  bool _feeValid = true;
  bool _wageValid = true;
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
    _feeController = TextEditingController(text: formatNumber(_fee));
    _wageController = TextEditingController(text: formatNumber(_wage));
  }

  @override
  void dispose() {
    _feeController.dispose();
    _wageController.dispose();
    super.dispose();
  }

  int get _feeStep {
    if (_asking >= 20000000) return 1000000;
    if (_asking >= 2000000) return 100000;
    return 10000;
  }

  int get _wageStep => math.max(500, ((_demand * 0.05) / 500).round() * 500);

  void _setFee(int value) {
    _fee = value < 0 ? 0 : value;
    _feeValid = true;
    _feeController.text = formatNumber(_fee);
  }

  void _setWage(int value) {
    _wage = value < 0 ? 0 : value;
    _wageValid = true;
    _wageController.text = formatNumber(_wage);
  }

  void _submit() {
    final feeParsed = parseMoneyInput(_feeController.text);
    final wageParsed = parseMoneyInput(_wageController.text);
    if (feeParsed == null || wageParsed == null) {
      setState(() {
        _feeValid = feeParsed != null;
        _wageValid = wageParsed != null;
        _message = 'Введите корректную сумму и зарплату цифрами.';
        _messageGood = false;
      });
      return;
    }
    _fee = feeParsed;
    _wage = wageParsed;
    final result = TransferEngine.bidForPlayer(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      feeEur: _fee,
      wageEur: _wage,
      years: _years,
      rolePromise: _role,
      negotiationRound: _negotiationRound,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) {
        _accepted = true;
      } else if (result.countered || result.nextFeeEur != null) {
        _negotiationRound++;
      }
      if (result.nextFeeEur != null) _setFee(result.nextFeeEur!);
      if (result.nextWageEur != null) _setWage(result.nextWageEur!);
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
    final interest = TransferEngine.playerInterest(
      data: widget.data,
      state: widget.career,
      playerId: widget.playerId,
      buyingClubId: widget.career.clubId,
      offeredWageEur: _wage,
      rolePromise: _role,
    );
    final interestColor = interest.wantsMove
        ? AppColors.teal
        : (interest.refuses ? AppColors.danger : AppColors.warning);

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
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('transfer-interest'),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: interestColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: interestColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        interest.wantsMove
                            ? Icons.thumb_up_alt_outlined
                            : (interest.refuses ? Icons.thumb_down_alt_outlined : Icons.help_outline_rounded),
                        size: 15,
                        color: interestColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Игрок: ${interest.headline}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: interestColor,
                              ),
                            ),
                            if (interest.reasons.isNotEmpty)
                              Text(
                                interest.reasons.join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textMuted,
                                  height: 1.2,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isFree) ...[
                  const SizedBox(height: 7),
                  const SectionTitle('Сумма трансфера', icon: Icons.payments_outlined),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      IconButton(
                        onPressed: !_accepted && _fee > _feeStep
                            ? () => setState(() => _setFee(_fee - _feeStep))
                            : null,
                        tooltip: 'Уменьшить сумму',
                        icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('transfer-fee-input'),
                          controller: _feeController,
                          enabled: !_accepted,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.center,
                          onChanged: (value) {
                            final parsed = parseMoneyInput(value);
                            setState(() {
                              _feeValid = parsed != null;
                              if (parsed != null) _fee = parsed;
                            });
                          },
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                          decoration: InputDecoration(
                            hintText: 'Сумма',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: _feeValid ? AppColors.border : AppColors.danger),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: _feeValid ? AppColors.accent : AppColors.danger, width: 1.4),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: !_accepted ? () => setState(() => _setFee(_fee + _feeStep)) : null,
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
                          ? () => setState(() => _setWage(_wage - _wageStep))
                          : null,
                      tooltip: 'Уменьшить зарплату',
                      icon: const Icon(Icons.remove_circle_outline_rounded, size: 22),
                    ),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('transfer-wage-input'),
                        controller: _wageController,
                        enabled: !_accepted,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.center,
                        onChanged: (value) {
                          final parsed = parseMoneyInput(value);
                          setState(() {
                            _wageValid = parsed != null;
                            if (parsed != null) _wage = parsed;
                          });
                        },
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.accent),
                        decoration: InputDecoration(
                          hintText: 'Зарплата в неделю',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: _wageValid ? AppColors.border : AppColors.danger),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: _wageValid ? AppColors.accent : AppColors.danger, width: 1.4),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: !_accepted ? () => setState(() => _setWage(_wage + _wageStep)) : null,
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

Future<bool?> showSwapPlayerDialog(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required String targetPlayerId,
  Future<void> Function()? onChanged,
}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _SwapPlayerDialog(
      data: data,
      career: career,
      targetPlayerId: targetPlayerId,
      onChanged: onChanged,
    ),
  );
}

class _SwapPlayerDialog extends StatefulWidget {
  const _SwapPlayerDialog({
    required this.data,
    required this.career,
    required this.targetPlayerId,
    this.onChanged,
  });

  final GameData data;
  final CareerState career;
  final String targetPlayerId;
  final Future<void> Function()? onChanged;

  @override
  State<_SwapPlayerDialog> createState() => _SwapPlayerDialogState();
}

class _SwapPlayerDialogState extends State<_SwapPlayerDialog> {
  String? _outgoingPlayerId;
  int _cashDirection = 0; // 1 — доплачивает пользователь, -1 — доплачивает клуб ИИ
  final TextEditingController _cashController = TextEditingController(text: '0');
  String _role = 'first_team';
  int _negotiationRound = 0;
  bool _cashValid = true;
  bool _accepted = false;
  String? _message;
  bool _messageGood = false;

  @override
  void dispose() {
    _cashController.dispose();
    super.dispose();
  }

  List<Player> get _squad {
    final result = <Player>[];
    for (final entry in widget.career.players.entries) {
      if (entry.value.clubId != widget.career.clubId) continue;
      if (entry.value.loanParentClubId != null) continue;
      final player = widget.data.playerById(entry.key);
      if (player != null) result.add(player);
    }
    result.sort((a, b) => b.overall.compareTo(a.overall));
    return result;
  }

  void _selectOutgoing(String? playerId) {
    setState(() {
      _outgoingPlayerId = playerId;
      if (playerId != null) {
        final targetAsking = TransferEngine.askingPrice(widget.data, widget.career, widget.targetPlayerId);
        final outgoingValue = TransferEngine.askingPrice(widget.data, widget.career, playerId);
        final diff = targetAsking - outgoingValue;
        if (diff > 0) {
          _cashDirection = 1;
          _cashController.text = formatNumber(diff);
        } else if (diff < 0) {
          _cashDirection = -1;
          _cashController.text = formatNumber(-diff);
        } else {
          _cashDirection = 0;
          _cashController.text = '0';
        }
        _cashValid = true;
        _message = null;
        _negotiationRound = 0;
      }
    });
  }

  void _submit() {
    final outgoingId = _outgoingPlayerId;
    if (outgoingId == null) {
      setState(() {
        _message = 'Выберите своего игрока для обмена.';
        _messageGood = false;
      });
      return;
    }
    final amount = parseMoneyInput(_cashController.text);
    if (amount == null) {
      setState(() {
        _cashValid = false;
        _message = 'Введите корректную сумму доплаты.';
        _messageGood = false;
      });
      return;
    }
    _cashValid = true;
    final result = TransferEngine.proposeSwap(
      data: widget.data,
      state: widget.career,
      targetPlayerId: widget.targetPlayerId,
      userPlayerId: outgoingId,
      cashAdjustmentEur: _cashDirection * amount,
      rolePromise: _role,
      negotiationRound: _negotiationRound,
    );
    setState(() {
      _message = result.message;
      _messageGood = result.accepted;
      if (result.accepted) {
        _accepted = true;
      } else if (result.countered || result.nextCashAdjustmentEur != null) {
        _negotiationRound++;
      }
      if (result.nextCashAdjustmentEur != null) {
        final next = result.nextCashAdjustmentEur!;
        if (next > 0) {
          _cashDirection = 1;
          _cashController.text = formatNumber(next);
        } else if (next < 0) {
          _cashDirection = -1;
          _cashController.text = formatNumber(-next);
        } else {
          _cashDirection = 0;
          _cashController.text = '0';
        }
      }
    });
    if (result.accepted) {
      final callback = widget.onChanged;
      if (callback != null) unawaited(callback());
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.data.playerById(widget.targetPlayerId);
    final targetPs = widget.career.playerState(widget.targetPlayerId);
    if (target == null || targetPs == null) return const SizedBox.shrink();
    final sellerId = targetPs.clubId;
    final seller = sellerId == null ? null : widget.data.clubById(sellerId);
    final squad = _squad;
    final outgoing = _outgoingPlayerId == null ? null : widget.data.playerById(_outgoingPlayerId!);
    final outgoingValue = _outgoingPlayerId == null
        ? 0
        : TransferEngine.askingPrice(widget.data, widget.career, _outgoingPlayerId!);
    final targetAsking = TransferEngine.askingPrice(widget.data, widget.career, widget.targetPlayerId);
    final targetInterest = TransferEngine.playerInterest(
      data: widget.data,
      state: widget.career,
      playerId: widget.targetPlayerId,
      buyingClubId: widget.career.clubId,
      offeredWageEur: TransferEngine.wageDemand(widget.data, widget.career, widget.targetPlayerId, widget.career.clubId),
      rolePromise: _role,
    );
    final outgoingInterest = _outgoingPlayerId == null || sellerId == null
        ? null
        : TransferEngine.playerInterest(
            data: widget.data,
            state: widget.career,
            playerId: _outgoingPlayerId!,
            buyingClubId: sellerId,
            rolePromise: 'first_team',
          );

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 520),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              key: const ValueKey('swap-player-dialog'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Обмен · ${target.shortName}',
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
                    MetricPill(label: 'Позиция', value: positionLabel(target.primaryPosition)),
                    MetricPill(label: 'Рейтинг', value: '${target.overall}', valueColor: ratingColor(target.overall)),
                    MetricPill(label: 'Цена клуба', value: formatEuro(targetAsking), valueColor: AppColors.warning),
                    MetricPill(label: 'Запросит', value: formatWage(TransferEngine.wageDemand(widget.data, widget.career, widget.targetPlayerId, widget.career.clubId)), valueColor: AppColors.teal),
                  ],
                ),
                const SizedBox(height: 7),
                _swapInterestLine(targetInterest),
                const SizedBox(height: 7),
                const SectionTitle('Ваш игрок на выход', icon: Icons.swap_horiz_rounded),
                const SizedBox(height: 4),
                Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const ValueKey('swap-outgoing-dropdown'),
                      value: _outgoingPlayerId,
                      isExpanded: true,
                      hint: Text(
                        squad.isEmpty ? 'В составе нет игроков для обмена' : 'Выберите игрока',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                      ),
                      dropdownColor: AppColors.surfaceHigh,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.text),
                      items: [
                        for (final player in squad)
                          DropdownMenuItem<String>(
                            value: player.id,
                            child: Text(
                              '${player.shortName} · ${positionLabel(player.primaryPosition)} · ${player.overall} · '
                              '${formatEuro(TransferEngine.askingPrice(widget.data, widget.career, player.id))}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _accepted ? null : _selectOutgoing,
                    ),
                  ),
                ),
                if (outgoing != null && outgoingInterest != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Ваш клуб отдаёт: ${outgoing.shortName} — оценка ${formatEuro(outgoingValue)}. '
                    'Мнение игрока: ${outgoingInterest.headline}.',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.2),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _DropdownBox<String>(
                        value: _role,
                        items: squadRoleLabelsRu.keys.toList(),
                        labelOf: (key) => 'Роль: ${squadRoleLabelsRu[key] ?? key}',
                        onChanged: (value) => setState(() => _role = value),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const SectionTitle('Доплата', icon: Icons.payments_outlined),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    _CashDirectionChip(
                      key: const ValueKey('swap-cash-pay'),
                      label: 'Доплачиваете вы',
                      selected: _cashDirection == 1,
                      onTap: _accepted ? null : () => setState(() => _cashDirection = 1),
                    ),
                    _CashDirectionChip(
                      key: const ValueKey('swap-cash-receive'),
                      label: 'Доплачивают вам',
                      selected: _cashDirection == -1,
                      onTap: _accepted ? null : () => setState(() => _cashDirection = -1),
                    ),
                    _CashDirectionChip(
                      key: const ValueKey('swap-cash-none'),
                      label: 'Без доплаты',
                      selected: _cashDirection == 0,
                      onTap: _accepted ? null : () => setState(() => _cashDirection = 0),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('swap-cash-input'),
                  controller: _cashController,
                  enabled: !_accepted && _cashDirection != 0,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.center,
                  onChanged: (value) {
                    final parsed = parseMoneyInput(value);
                    setState(() => _cashValid = parsed != null);
                  },
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
                  decoration: InputDecoration(
                    hintText: 'Сумма доплаты',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: _cashValid ? AppColors.border : AppColors.danger),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: _cashValid ? AppColors.accent : AppColors.danger, width: 1.4),
                    ),
                  ),
                ),
                if (_cashDirection != 0 && squad.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const ValueKey('swap-suggest-cash'),
                      onPressed: _accepted
                          ? null
                          : () {
                              final diff = targetAsking - outgoingValue;
                              setState(() {
                                if (diff > 0) {
                                  _cashDirection = 1;
                                  _cashController.text = formatNumber(diff);
                                } else if (diff < 0) {
                                  _cashDirection = -1;
                                  _cashController.text = formatNumber(-diff);
                                } else {
                                  _cashDirection = 0;
                                  _cashController.text = '0';
                                }
                                _cashValid = true;
                              });
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 24),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Рассчитать по стоимости игроков',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                    ),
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
                        key: const ValueKey('swap-submit'),
                        onPressed: _submit,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                        label: const Text('Предложить обмен'),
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

Widget _swapInterestLine(TransferInterest interest) {
  final color = interest.wantsMove
      ? AppColors.teal
      : (interest.refuses ? AppColors.danger : AppColors.warning);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          interest.wantsMove
              ? Icons.thumb_up_alt_outlined
              : (interest.refuses ? Icons.thumb_down_alt_outlined : Icons.help_outline_rounded),
          size: 15,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Игрок: ${interest.headline}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
              ),
              if (interest.reasons.isNotEmpty)
                Text(
                  interest.reasons.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted, height: 1.2),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _CashDirectionChip extends StatelessWidget {
  const _CashDirectionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: AppColors.accent.withValues(alpha: 0.15),
      backgroundColor: AppColors.surfaceHigh,
      side: BorderSide(color: selected ? AppColors.accent.withValues(alpha: 0.65) : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? AppColors.accent : AppColors.textMuted,
        ),
      ),
      onSelected: onTap == null ? null : (_) => onTap!(),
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
          icon: Icon(Icons.expand_more, size: 15, color: AppColors.textMuted),
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.text),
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
