import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;
import 'package:footballmanager_sim/coach_career_sim.dart';

import '../../l10n/arb_consts.dart';
class SaveSlotInfo {
  const SaveSlotInfo({
    required this.slot,
    required this.clubName,
    required this.clubId,
    required this.coachName,
    required this.date,
    required this.season,
    required this.savedAt,
    required this.isAutosave,
    this.mode = CareerMode.coach,
  });

  final int slot;
  final String clubName;
  final String clubId;
  final String coachName;
  final String date;
  final String season;
  final DateTime savedAt;
  final bool isAutosave;
  final CareerMode mode;
}

/// Локальные сохранения карьеры: JSON + gzip, атомарная запись, .bak и 4 слота.
/// В реальном приложении сжатие и файловые операции выполняются в фоновом
/// изоляте (`useIsolate` по умолчанию включён без `directoryOverride`), чтобы
/// не блокировать UI-поток. В widget-тестах с `directoryOverride` используется
/// синхронное ядро под async-интерфейсом: так сейв детерминирован и не зависит
/// от планировщика реального I/O.
class SaveRepository {
  SaveRepository({this.directoryOverride, this.data, bool? useIsolate})
      : _useIsolateOverride = useIsolate;

  static const int autosaveSlot = 0;
  static const int manualSlots = 3;
  static const List<int> slots = [0, 1, 2, 3];
  static const String transferPrefix = 'CCSAVE1:';
  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  final Directory? directoryOverride;
  final GameData? data;
  final bool? _useIsolateOverride;

  String? _lastError;
  Future<void> _writeChain = Future<void>.value();
  Directory? _cachedDirectory;

  String? get lastError => _lastError;

  bool get _useIsolate => _useIsolateOverride ?? directoryOverride == null;

  Future<Directory> _directory() async {
    final cached = _cachedDirectory;
    if (cached != null) return cached;
    if (directoryOverride != null) {
      directoryOverride!.createSync(recursive: true);
      _cachedDirectory = directoryOverride;
      return directoryOverride!;
    }
    String? files;
    try {
      files = await _channel.invokeMethod<String>('getFilesDir');
    } on PlatformException {
      files = null;
    } on MissingPluginException {
      files = null;
    }
    final base = files ?? Directory.systemTemp.path;
    final directory = Directory('$base${Platform.pathSeparator}saves');
    directory.createSync(recursive: true);
    _cachedDirectory = directory;
    return directory;
  }

  Future<File> _file(int slot) async {
    final directory = await _directory();
    final name = slot == autosaveSlot ? 'autosave.json.gz' : 'slot_$slot.json.gz';
    return File('${directory.path}${Platform.pathSeparator}$name');
  }

  File _metaFile(File saveFile) => File('${saveFile.path}.meta.json');

  Map<String, dynamic> _metaFor(CareerState state, DateTime savedAt) {
    final clubId = state.clubId;
    final clubName = clubId.isEmpty ? ArbStrings.ui_79 : (data?.clubById(clubId)?.name ?? clubId);
    return {
      'clubName': clubName,
      'clubId': clubId,
      'coachName': state.coachName,
      'date': isoDate(state.date),
      'season': state.season,
      'mode': state.mode.name,
      'savedAt': savedAt.toIso8601String(),
    };
  }

  /// Выполняет операцию записи строго после предыдущих записей/удалений,
  /// чтобы автосейв, импорт и удаление не работали с одними и теми же файлами
  /// одновременно.
  Future<T> _serializedWrite<T>(Future<T> Function() action) {
    final task = _writeChain.then((_) => action());
    _writeChain = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Future<void> save(int slot, CareerState state) async {
    final encoded = SaveCodec.encode(state);
    final meta = _metaFor(state, DateTime.now());
    return _serializedWrite(() => _writeCompressed(slot, encoded, meta: meta));
  }

  Future<void> _writeCompressed(int slot, String encoded, {Map<String, dynamic>? meta}) async {
    final file = await _file(slot);
    final metaJson = meta == null ? null : jsonEncode(meta);
    if (_useIsolate) {
      final bytes = await _compressSaveTextAsync(encoded);
      await _writeSaveFileAsync({
        'path': file.path,
        'pid': pid,
        'bytes': bytes,
        'metaPath': '${file.path}.meta.json',
        'metaJson': metaJson,
      });
      return;
    }
    final bytes = Uint8List.fromList(GZipCodec().encode(utf8.encode(encoded)));
    _writeBytesSync(file, bytes, metaJson: metaJson);
  }

  Future<CareerState?> load(int slot) async {
    _lastError = null;
    final file = await _file(slot);
    if (_useIsolate) {
      final result = await _loadSaveFileAsync({
        'path': file.path,
        'pid': pid,
      });
      final text = result['text'] as String?;
      if (text == null) {
        if (result['error'] is String) _lastError = result['error'] as String;
        return null;
      }
      if (result['restored'] == true) {
        _lastError = ArbStrings.ui_889;
      }
      try {
        return SaveCodec.decode(text);
      } catch (error) {
        _lastError = ArbStrings.ui_1210((error));
        return null;
      }
    }
    final result = _loadSaveFileSync(file);
    final text = result['text'] as String?;
    if (text == null) {
      if (result['error'] is String) _lastError = result['error'] as String;
      return null;
    }
    if (result['restored'] == true) {
      _lastError = ArbStrings.ui_889;
    }
    try {
      return SaveCodec.decode(text);
    } catch (error) {
      _lastError = ArbStrings.ui_1210((error));
      return null;
    }
  }

  Future<void> delete(int slot) async {
    final file = await _file(slot);
    return _serializedWrite(() async {
      final paths = <String>[
        file.path,
        '${file.path}.bak',
        _metaFile(file).path,
      ];
      // Подчищаем и временные файлы прошлых версий/незавершённых записей.
      try {
        final directory = file.parent;
        if (directory.existsSync()) {
          final baseName = file.uri.pathSegments.last;
          for (final entity in directory.listSync(followLinks: false)) {
            if (entity is! File) continue;
            final name = entity.uri.pathSegments.last;
            if (name.startsWith('$baseName.') && name.endsWith('.tmp')) {
              paths.add(entity.path);
            }
          }
        }
      } catch (_) {
        // Подчистка временных файлов не критична для удаления слота.
      }
      if (_useIsolate) {
        await _deletePathsAsync(paths);
      } else {
        _deletePathsSync(paths);
      }
    });
  }

  Future<void> autosave(CareerState state) => save(autosaveSlot, state);

  Future<SaveSlotInfo?> info(int slot) async {
    final file = await _file(slot);
    final metaFile = _metaFile(file);
    if (metaFile.existsSync()) {
      try {
        final decoded = jsonDecode(metaFile.readAsStringSync());
        if (decoded is Map) {
          final savedAt =
              DateTime.tryParse(decoded['savedAt']?.toString() ?? '') ?? _modifiedAt(file);
          return SaveSlotInfo(
            slot: slot,
            clubName: decoded['clubName']?.toString() ?? ArbStrings.ui_79,
            clubId: decoded['clubId']?.toString() ?? '',
            coachName: decoded['coachName']?.toString() ?? '',
            date: decoded['date']?.toString() ?? '',
            season: decoded['season']?.toString() ?? '',
            savedAt: savedAt,
            isAutosave: slot == autosaveSlot,
            mode: decoded['mode'] == 'player' ? CareerMode.player : CareerMode.coach,
          );
        }
      } catch (_) {
        // Повреждённый кэш метаданных — падаем обратно на полный сейв.
      }
    }
    final state = await load(slot);
    if (state == null) return null;
    final savedAt = _modifiedAt(file);
    final clubName = state.clubId.isEmpty
        ? ArbStrings.ui_79
        : (data?.clubById(state.clubId)?.name ?? state.clubId);
    return SaveSlotInfo(
      slot: slot,
      clubName: clubName,
      clubId: state.clubId,
      coachName: state.coachName,
      date: isoDate(state.date),
      season: state.season,
      savedAt: savedAt,
      isAutosave: slot == autosaveSlot,
      mode: state.mode,
    );
  }

  DateTime _modifiedAt(File file) {
    try {
      return file.lastModifiedSync();
    } catch (_) {
      return DateTime.now();
    }
  }

  Future<List<SaveSlotInfo?>> listSlots() async {
    final result = <SaveSlotInfo?>[];
    for (final slot in slots) {
      result.add(await info(slot));
    }
    return result;
  }

  Future<bool> hasAutosave() async {
    final file = await _file(autosaveSlot);
    return file.existsSync();
  }

  /// Экспортирует слот в переносимый текстовый код (gzip + base64).
  Future<String?> exportSlot(int slot) async {
    final file = await _file(slot);
    if (_useIsolate) {
      final code = await _exportSaveFileAsync(file.path);
      if (code == null) {
        _lastError = ArbStrings.ui_890;
      } else {
        _lastError = null;
      }
      return code;
    }
    final result = _exportSaveFileSync(file.path);
    if (result == null) {
      _lastError = ArbStrings.ui_890;
    } else {
      _lastError = null;
    }
    return result;
  }

  /// Импортирует сохранение из кода [exportSlot] в указанный слот.
  Future<bool> importSlot(int slot, String data) async {
    _lastError = null;
    try {
      final rawInput = data.trim();
      if (_useIsolate) {
        final encoded = await _decodeTransferCodeAsync(rawInput);
        if (encoded == null) {
          _lastError = ArbStrings.ui_891;
          return false;
        }
        return await _serializedWrite(() async {
          await _writeCompressed(slot, encoded, meta: _metaFromEncoded(encoded));
          return true;
        });
      }
      final encoded = _decodeTransferCodeSync(rawInput);
      if (encoded == null) {
        _lastError = ArbStrings.ui_891;
        return false;
      }
      return await _serializedWrite(() async {
        await _writeCompressed(slot, encoded, meta: _metaFromEncoded(encoded));
        return true;
      });
    } catch (error) {
      _lastError ??= ArbStrings.ui_1211((error));
      return false;
    }
  }

  Map<String, dynamic>? _metaFromEncoded(String encoded) {
    try {
      return _metaFor(SaveCodec.decode(encoded), DateTime.now());
    } catch (_) {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// Изоляты (top-level функции, чтобы замыкания не захватывали this)
// ---------------------------------------------------------------------------

Future<Uint8List> _compressSaveTextAsync(String encoded) =>
    Isolate.run(() => _compressSaveText(encoded));

Future<Map<String, dynamic>> _writeSaveFileAsync(Map<String, dynamic> args) =>
    Isolate.run(() => _writeSaveFile(args));

Future<Map<String, dynamic>> _loadSaveFileAsync(Map<String, dynamic> args) =>
    Isolate.run(() => _loadSaveFile(args));

Future<void> _deletePathsAsync(List<String> paths) =>
    Isolate.run(() => _deletePaths(paths));

Future<String?> _exportSaveFileAsync(String path) =>
    Isolate.run(() => _exportSaveFile(path));

Future<String?> _decodeTransferCodeAsync(String input) =>
    Isolate.run(() => _decodeTransferCode(input));

// ---------------------------------------------------------------------------
// Синхронное ядро (также вызывается внутри isolate)
// ---------------------------------------------------------------------------

Uint8List _compressSaveText(String encoded) =>
    Uint8List.fromList(GZipCodec().encode(utf8.encode(encoded)));

bool _isValidSaveBytes(List<int> bytes) {
  try {
    final text = utf8.decode(GZipCodec().decode(bytes));
    SaveCodec.decode(text);
    return true;
  } catch (_) {
    return false;
  }
}

File _tempFileFor(File target) => File(
      '${target.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );

/// Атомарно заменяет [target] временным файлом [temp] без окна, в котором
/// основной файл отсутствует. `rename` поверх существующего файла поддерживается
/// и на POSIX, и на Windows; fallback нужен только для экзотических ФС.
void _replaceWithTemp(File temp, File target) {
  try {
    temp.renameSync(target.path);
  } catch (_) {
    if (target.existsSync()) target.deleteSync();
    temp.renameSync(target.path);
  }
}

void _writeBytesSync(File file, Uint8List bytes, {String? metaJson}) {
  final backup = File('${file.path}.bak');
  final temp = _tempFileFor(file);
  temp.writeAsBytesSync(bytes, flush: true);
  if (file.existsSync()) {
    // Резервную копию перезаписываем только из валидного основного файла,
    // иначе повреждённый main уничтожит последнюю хорошую копию.
    if (_isValidSaveBytes(file.readAsBytesSync())) {
      final backupTemp = _tempFileFor(backup);
      file.copySync(backupTemp.path);
      _replaceWithTemp(backupTemp, backup);
    }
  }
  _replaceWithTemp(temp, file);
  if (metaJson != null) {
    try {
      final metaFile = File('${file.path}.meta.json');
      final metaTemp = _tempFileFor(metaFile);
      metaTemp.writeAsStringSync(metaJson, flush: true);
      _replaceWithTemp(metaTemp, metaFile);
    } catch (_) {
      // Кэш метаданных не критичен: при отсутствии файла info() прочитает сейв.
    }
  }
}

Map<String, dynamic> _writeSaveFile(Map<String, dynamic> args) {
  final path = args['path'] as String;
  final bytes = Uint8List.fromList((args['bytes'] as List).cast<int>());
  final metaPath = args['metaPath'] as String?;
  final metaJson = args['metaJson'] as String?;
  final file = File(path);
  final backup = File('$path.bak');
  final temp = _tempFileFor(file);
  temp.writeAsBytesSync(bytes, flush: true);
  if (file.existsSync()) {
    if (_isValidSaveBytes(file.readAsBytesSync())) {
      final backupTemp = _tempFileFor(backup);
      file.copySync(backupTemp.path);
      _replaceWithTemp(backupTemp, backup);
    }
  }
  _replaceWithTemp(temp, file);
  if (metaPath != null && metaJson != null) {
    try {
      final metaFile = File(metaPath);
      final metaTemp = _tempFileFor(metaFile);
      metaTemp.writeAsStringSync(metaJson, flush: true);
      _replaceWithTemp(metaTemp, metaFile);
    } catch (_) {
      // Некритичный кэш метаданных.
    }
  }
  return const {'ok': true};
}

void _deletePaths(List<String> paths) {
  for (final path in paths) {
    final target = File(path);
    if (target.existsSync()) target.deleteSync();
  }
}

void _deletePathsSync(List<String> paths) => _deletePaths(paths);

Map<String, dynamic> _loadSaveFileSync(File file) {
  final candidates = [file, File('${file.path}.bak')];
  String? lastError;
  for (final candidate in candidates) {
    if (!candidate.existsSync()) continue;
    try {
      final bytes = candidate.readAsBytesSync();
      final text = utf8.decode(GZipCodec().decode(bytes));
      SaveCodec.decode(text);
      if (!identical(candidate, file)) {
        // Восстанавливаем основной файл из резервной копии, чтобы следующее
        // сохранение не приняло битый main за актуальную версию.
        try {
          final temp = _tempFileFor(file);
          temp.writeAsBytesSync(bytes, flush: true);
          _replaceWithTemp(temp, file);
        } catch (_) {
          // Даже если восстановить файл не удалось, загруженное состояние валидно.
        }
        return {'text': text, 'restored': true};
      }
      return {'text': text};
    } catch (error) {
      lastError = ArbStrings.ui_1210((error));
    }
  }
  return {'text': null, 'error': lastError};
}

Map<String, dynamic> _loadSaveFile(Map<String, dynamic> args) {
  final path = args['path'] as String;
  final file = File(path);
  final candidates = [file, File('$path.bak')];
  String? lastError;
  for (final candidate in candidates) {
    if (!candidate.existsSync()) continue;
    try {
      final bytes = candidate.readAsBytesSync();
      final text = utf8.decode(GZipCodec().decode(bytes));
      SaveCodec.decode(text);
      if (!identical(candidate, file)) {
        try {
          final temp = _tempFileFor(file);
          temp.writeAsBytesSync(bytes, flush: true);
          _replaceWithTemp(temp, file);
        } catch (_) {
          // Восстановление не критично для чтения.
        }
        return {'text': text, 'restored': true};
      }
      return {'text': text};
    } catch (error) {
      lastError = ArbStrings.ui_1210((error));
    }
  }
  return {'text': null, 'error': lastError};
}

String? _exportSaveFileSync(String path) {
  final result = _loadSaveFileSync(File(path));
  final text = result['text'] as String?;
  if (text == null) return null;
  final bytes = GZipCodec().encode(utf8.encode(text));
  return '${SaveRepository.transferPrefix}${base64Encode(bytes)}';
}

String? _exportSaveFile(String path) => _exportSaveFileSync(path);

String? _decodeTransferCodeSync(String input) {
  try {
    var raw = input.trim();
    if (raw.startsWith(SaveRepository.transferPrefix)) {
      raw = raw.substring(SaveRepository.transferPrefix.length);
    }
    raw = raw.replaceAll(RegExp(r'\s+'), '');
    if (raw.isEmpty) return null;
    final text = utf8.decode(GZipCodec().decode(base64Decode(raw)));
    SaveCodec.decode(text);
    return text;
  } catch (_) {
    return null;
  }
}

String? _decodeTransferCode(String input) => _decodeTransferCodeSync(input);
