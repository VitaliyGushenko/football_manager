/// Единые подписи, округления и пояснения метрик для движка и интерфейса.
library;

const String xgTermExplanation =
    'xG — ожидаемые голы: качество создаваемых моментов (0 — почти ничего, 1 — примерно один гол).';
const String corridorTermExplanation =
    'Коридор — направление атаки: левый фланг, центр или правый фланг.';
const String possessionTermExplanation =
    'Владение — доля времени, когда мяч контролирует команда.';

const Map<String, String> metricTermExplanations = {
    'xG': xgTermExplanation,
    'Владение': possessionTermExplanation,
    'Коридор': corridorTermExplanation,
};

String formatMetricNumber(double value, {int digits = 2}) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

String formatMetricSigned(double value, {int digits = 1}) =>
    '${value >= 0 ? '+' : '−'}${value.abs().toStringAsFixed(digits).replaceAll('.', ',')}';

String formatMetricPercent(double probability) => '${(probability * 100).round()}%';

String pluralRu(int n, String one, String few, String many) {
  final n10 = n % 10;
  final n100 = n % 100;
  if (n10 == 1 && n100 != 11) return one;
  if (n10 >= 2 && n10 <= 4 && (n100 < 12 || n100 > 14)) return few;
  return many;
}

/// Русское название коридора по индексу 0..2.
String corridorLabelRu(int corridor) => switch (corridor) {
      0 => 'левый коридор',
      2 => 'правый коридор',
      _ => 'центр',
    };

String corridorShortRu(int corridor) => switch (corridor) {
      0 => 'левый',
      2 => 'правый',
      _ => 'центр',
    };

String metricHeadingRu(String title) => title.toUpperCase();
