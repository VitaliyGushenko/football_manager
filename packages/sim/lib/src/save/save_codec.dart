import 'dart:convert';

import '../models/career_state.dart';

class SaveCodec {
  const SaveCodec._();

  static const int currentVersion = CareerState.schemaVersion;

  static String encode(CareerState state) => jsonEncode(state.toJson());

  static CareerState decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('Некорректный формат сохранения');
    }
    return decodeMap(decoded.cast<String, dynamic>());
  }

  static CareerState decodeMap(Map<String, dynamic> map) {
    final version = (map['schemaVersion'] as num?)?.toInt() ?? 0;
    if (version <= 0) {
      throw const FormatException('В сохранении не указана версия схемы');
    }
    if (version > currentVersion) {
      throw FormatException('Сохранение создано более новой версией игры (v$version)');
    }
    // Миграции будущих версий добавляются сюда:
    // if (version < 2) { ... }
    return CareerState.fromJson(map);
  }
}
