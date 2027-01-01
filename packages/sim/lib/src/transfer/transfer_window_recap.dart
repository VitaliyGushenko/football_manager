import '../models/career_state.dart';
import 'transfer_calendar.dart';
import 'transfer_models.dart';

/// Итоги закрывшегося трансферного окна: самые дорогие сделки по стоимости.
class TransferWindowRecap {
  const TransferWindowRecap({
    required this.windowKey,
    required this.startYear,
    required this.season,
    required this.window,
    required this.startDate,
    required this.endDate,
    required this.transfers,
  });

  final String windowKey;
  final int startYear;
  final String season;
  final TransferWindow window;
  final DateTime startDate;
  final DateTime endDate;
  final List<TransferRecord> transfers;

  bool get isSummer => window == TransferWindow.summer;

  /// Стоимость сделки для сортировки: для аренды — комиссия за аренду.
  static int effectiveFeeEur(TransferRecord record) =>
      record.isLoan ? record.loanFeeEur : record.feeEur;

  /// Собирает топ сделок закрытого окна [windowKey] из истории карьеры.
  /// Возвращает null, если ключ некорректен или окно ещё не закрывалось.
  static TransferWindowRecap? forKey(
    CareerState state,
    String windowKey, {
    int limit = 15,
  }) {
    final parsed = TransferCalendar.parseClosedWindowKey(windowKey);
    if (parsed == null) return null;
    final startYear = parsed.startYear;
    final window = parsed.window;
    final DateTime startDate;
    final DateTime endDate;
    if (window == TransferWindow.summer) {
      startDate = DateTime(startYear, 7, 1);
      endDate = DateTime(startYear, 8, 31);
    } else {
      startDate = DateTime(startYear + 1, 1, 1);
      endDate = DateTime(startYear + 1, 2, 1);
    }
    final transfers = <TransferRecord>[];
    for (final record in state.transferHistory) {
      final date = DateTime.tryParse(record.date);
      if (date == null) continue;
      if (date.isBefore(startDate) || date.isAfter(endDate)) continue;
      transfers.add(record);
    }
    transfers.sort((a, b) {
      final byFee = effectiveFeeEur(b).compareTo(effectiveFeeEur(a));
      if (byFee != 0) return byFee;
      final byDate = b.date.compareTo(a.date);
      if (byDate != 0) return byDate;
      return b.id.compareTo(a.id);
    });
    final top = limit > 0 && transfers.length > limit
        ? transfers.sublist(0, limit)
        : transfers;
    return TransferWindowRecap(
      windowKey: windowKey,
      startYear: startYear,
      season: parsed.season,
      window: window,
      startDate: startDate,
      endDate: endDate,
      transfers: List<TransferRecord>.unmodifiable(top),
    );
  }
}
