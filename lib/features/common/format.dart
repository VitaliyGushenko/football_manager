import '../../l10n/arb_consts.dart';
const Map<String, String> _countryNamesRu = {
  'ENG': ArbStrings.ui_102,
  'ESP': ArbStrings.ui_103,
  'GER': ArbStrings.ui_104,
  'FRA': ArbStrings.ui_105,
  'ITA': ArbStrings.ui_106,
  'POR': ArbStrings.ui_107,
  'NED': ArbStrings.ui_108,
  'BEL': ArbStrings.ui_109,
  'TUR': ArbStrings.ui_110,
  'AUT': ArbStrings.ui_111,
  'SCO': ArbStrings.ui_112,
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

String formatWage(int weeklyEur) => ArbStrings.ui_933((formatEuro(weeklyEur)));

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
  ArbStrings.ui_113, ArbStrings.ui_114, ArbStrings.ui_115, ArbStrings.ui_116, ArbStrings.ui_117, ArbStrings.ui_118, ArbStrings.ui_119, ArbStrings.ui_120, ArbStrings.ui_121, ArbStrings.ui_122, ArbStrings.ui_123, ArbStrings.ui_124,
];

const List<String> _monthsRuFull = [
  ArbStrings.ui_125, ArbStrings.ui_126, ArbStrings.ui_127, ArbStrings.ui_128, ArbStrings.ui_117, ArbStrings.ui_129,
  ArbStrings.ui_130, ArbStrings.ui_131, ArbStrings.ui_132, ArbStrings.ui_133, ArbStrings.ui_134, ArbStrings.ui_135,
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

String formatHeight(int cm) => cm <= 0 ? '—' : ArbStrings.ui_939((cm));

String _pluralRu(int count, String one, String few, String many) {
  final n = count.abs();
  final mod10 = n % 10;
  final mod100 = n % 100;
  if (mod10 == 1 && mod100 != 11) return one;
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return few;
  return many;
}

String formatCountRu(int count, String one, String few, String many) =>
    '$count ${_pluralRu(count, one, few, many)}';

String ageText(int age) => formatCountRu(age, ArbStrings.ui_136, ArbStrings.ui_137, ArbStrings.ui_138);

String formatFoot(String foot) {
  switch (foot) {
    case 'left':
      return ArbStrings.ui_139;
    case 'right':
      return ArbStrings.ui_140;
    default:
      return ArbStrings.ui_141;
  }
}

String moraleText(double morale) {
  if (morale >= 80) return ArbStrings.ui_142;
  if (morale >= 65) return ArbStrings.ui_143;
  if (morale >= 50) return ArbStrings.ui_144;
  if (morale >= 35) return ArbStrings.ui_145;
  return ArbStrings.ui_146;
}

String formText(double form) {
  if (form >= 0.5) return ArbStrings.ui_147;
  if (form >= 0.15) return ArbStrings.ui_148;
  if (form > -0.15) return ArbStrings.ui_149;
  if (form > -0.5) return ArbStrings.ui_150;
  return ArbStrings.ui_151;
}
