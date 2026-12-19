import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:footballmanager/l10n/arb_consts.dart';

void main() {
  test('локализация: русские строки вынесены в ARB, генератор актуален', () {
    final arbFile = File('${Directory.current.path}/lib/l10n/app_ru.arb');
    final arb = (jsonDecode(arbFile.readAsStringSync()) as Map).cast<String, dynamic>();
    expect(arb.length, greaterThan(1500));
    expect(arb['close'], 'Закрыть');
    expect(arb['ui_1261'], '{p0} · {p1} · {p2}');
    expect(ArbStrings.close, 'Закрыть');
    expect(ArbStrings.ui_1261('A', 'B', 'C'), 'A · B · C');
    expect(ArbStrings.ui_1260('1', '2'), contains('пен. 1:2'));
  });

  test('локализация: в lib вне l10n нет русских строковых литералов', () {
    final root = Directory('${Directory.current.path}/lib');
    final offenders = <String>[];
    final cyrillicString = RegExp("'[^'\\n]*[А-Яа-яЁё][^'\\n]*'");
    final cyrillicDouble = RegExp('"[^"\\n]*[А-Яа-яЁё][^"\\n]*"');
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final normalized = entity.path.replaceAll('\\', '/');
      if (normalized.contains('/lib/l10n/')) continue;
      var text = entity.readAsStringSync();
      text = text.replaceAll(RegExp(r'//[^\n]*'), '');
      text = text.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
      // Вложенные строки внутри интерполяций всё равно содержат кавычки,
      // поэтому простой поиск по исходнику достаточен: вне ARB их быть не должно.
      if (cyrillicString.hasMatch(text) || cyrillicDouble.hasMatch(text)) {
        offenders.add(entity.path);
      }
    }
    expect(offenders, isEmpty, reason: 'Русские литералы остались в: $offenders');
  });
}
