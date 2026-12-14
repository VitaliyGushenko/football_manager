enum TransferWindow { closed, summer, winter }

class TransferCalendar {
  const TransferCalendar._();

  /// Лето: 1 июля — 31 августа. Зима: 1 января — 1 февраля.
  static TransferWindow windowFor(DateTime date) {
    final month = date.month;
    if (month == 7 || month == 8) return TransferWindow.summer;
    if (month == 1 || (month == 2 && date.day == 1)) return TransferWindow.winter;
    return TransferWindow.closed;
  }

  static bool isOpen(DateTime date) => windowFor(date) != TransferWindow.closed;

  static String labelRu(DateTime date) {
    switch (windowFor(date)) {
      case TransferWindow.summer:
        return 'Летнее окно открыто до 31 августа';
      case TransferWindow.winter:
        return 'Зимнее окно открыто до 1 февраля';
      case TransferWindow.closed:
        return 'Трансферное окно закрыто';
    }
  }

  static String shortLabelRu(DateTime date) {
    switch (windowFor(date)) {
      case TransferWindow.summer:
        return 'Летнее окно';
      case TransferWindow.winter:
        return 'Зимнее окно';
      case TransferWindow.closed:
        return 'Окно закрыто';
    }
  }

  static String closesRu(DateTime date) {
    switch (windowFor(date)) {
      case TransferWindow.summer:
        return '31 августа';
      case TransferWindow.winter:
        return '1 февраля';
      case TransferWindow.closed:
        return '—';
    }
  }

  static DateTime? windowStart(DateTime date) {
    switch (windowFor(date)) {
      case TransferWindow.summer:
        return DateTime(date.year, 7, 1);
      case TransferWindow.winter:
        return DateTime(date.year, 1, 1);
      case TransferWindow.closed:
        return null;
    }
  }

  static DateTime? windowEnd(DateTime date) {
    switch (windowFor(date)) {
      case TransferWindow.summer:
        return DateTime(date.year, 8, 31);
      case TransferWindow.winter:
        return DateTime(date.year, 2, 1);
      case TransferWindow.closed:
        return null;
    }
  }
}
