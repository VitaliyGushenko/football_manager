import 'dart:async';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/broadcast_widgets.dart';
import '../common/format.dart';
import '../common/widgets.dart';

import '../../l10n/arb_consts.dart';
part 'transfer_buy_dialog.dart';
part 'transfer_swap_dialog.dart';
part 'transfer_loan_dialog.dart';
part 'transfer_counter_offer_dialog.dart';
part 'transfer_dialog_widgets.dart';

/// Ручной ввод денежной суммы: поддерживает пробелы, €, а также сокращения
/// «млн»/«m» и «к»/«k» (например, «25 000 000» или «25,5 млн»).
int? parseMoneyInput(String raw) {
  var text = raw.trim().toLowerCase().replaceAll('\u00a0', '').replaceAll(' ', '');
  if (text.isEmpty) return null;
  text = text.replaceAll('€', '').replaceAll('_', '');
  var multiplier = 1.0;
  if (text.endsWith(ArbStrings.ui_761) || text.endsWith('m')) {
    multiplier = 1000000;
    text = text.endsWith(ArbStrings.ui_761) ? text.substring(0, text.length - 3) : text.substring(0, text.length - 1);
  } else if (text.endsWith(ArbStrings.ui_762) || text.endsWith('k')) {
    multiplier = 1000;
    text = text.endsWith(ArbStrings.ui_762) ? text.substring(0, text.length - 3) : text.substring(0, text.length - 1);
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
