const Map<String, String> _countryNamesRu = {
  'ENG': 'Англия',
  'ESP': 'Испания',
  'GER': 'Германия',
  'FRA': 'Франция',
  'ITA': 'Италия',
  'POR': 'Португалия',
  'NED': 'Нидерланды',
  'BEL': 'Бельгия',
  'TUR': 'Турция',
  'AUT': 'Австрия',
  'SCO': 'Шотландия',
};

String countryNameRu(String code) => _countryNamesRu[code] ?? code;

String formatEuro(int value) {
  final abs = value.abs();
  String compact(double v, String suffix) {
    final digits = v >= 100 ? 0 : (v >= 10 ? 0 : 1);
    var text = v.toStringAsFixed(digits);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'\.0+$'), '');
    }
    return '€$text$suffix';
  }

  final sign = value < 0 ? '-' : '';
  if (abs >= 1000000000) return '$sign${compact(abs / 1000000000, 'B')}';
  if (abs >= 1000000) return '$sign${compact(abs / 1000000, 'M')}';
  if (abs >= 1000) return '$sign${compact(abs / 1000, 'K')}';
  return '$sign€$abs';
}

String formatWage(int weeklyEur) => '${formatEuro(weeklyEur)}/нед';

String formatNumber(int value) {
  final text = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(text[i]);
  }
  return '${value < 0 ? '-' : ''}$buffer';
}

const List<String> _monthsRuShort = [
  'янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек',
];

const List<String> _monthsRuFull = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
];

String formatDateRu(String isoDate) {
  final date = DateTime.tryParse(isoDate);
  if (date == null) return isoDate;
  return '${date.day} ${_monthsRuShort[date.month - 1]} ${date.year}';
}

String formatDateLongRu(DateTime date) {
  return '${date.day} ${_monthsRuFull[date.month - 1]} ${date.year}';
}

String formatShortDate(DateTime date) {
  final dd = date.day.toString().padLeft(2, '0');
  final mm = date.month.toString().padLeft(2, '0');
  return '$dd.$mm.${date.year}';
}

String formatDateTimeShort(DateTime date) {
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  return '${formatShortDate(date)} $hh:$mm';
}

String formatHeight(int cm) => cm <= 0 ? '—' : '$cm см';

String ageText(int age) {
  final mod10 = age % 10;
  final mod100 = age % 100;
  if (mod10 == 1 && mod100 != 11) return '$age год';
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return '$age года';
  return '$age лет';
}

String formatFoot(String foot) {
  switch (foot) {
    case 'left':
      return 'Левая';
    case 'right':
      return 'Правая';
    default:
      return 'Обе';
  }
}

String moraleText(double morale) {
  if (morale >= 80) return 'Отличное';
  if (morale >= 65) return 'Хорошее';
  if (morale >= 50) return 'Нормальное';
  if (morale >= 35) return 'Плохое';
  return 'Критическое';
}

String formText(double form) {
  if (form >= 0.5) return 'Отличная';
  if (form >= 0.15) return 'Хорошая';
  if (form > -0.15) return 'Средняя';
  if (form > -0.5) return 'Плохая';
  return 'Очень плохая';
}
