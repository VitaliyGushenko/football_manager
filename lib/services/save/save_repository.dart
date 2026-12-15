import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel, MissingPluginException, PlatformException;
import 'package:footballmanager_sim/coach_career_sim.dart';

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
  });

  final int slot;
  final String clubName;
  final String clubId;
  final String coachName;
  final String date;
  final String season;
  final DateTime savedAt;
  final bool isAutosave;
}

/// Локальные сохранения карьеры: JSON + gzip, атомарная запись, .bak и 4 слота.
/// Схема повторяет `SaveRepository` из geopolitic, но без Firebase и облака.
///
/// Наружу методы асинхронные, но файловые операции внутри синхронные:
/// так сейв гарантированно завершается за один микротаск и не зависит от
/// планировщика реального I/O (удобно для widget-тестов и маленьких файлов).
class SaveRepository {
  SaveRepository({this.directoryOverride, this.data});

  static const int autosaveSlot = 0;
  static const int manualSlots = 3;
  static const List<int> slots = [0, 1, 2, 3];
  static const MethodChannel _channel = MethodChannel('coachcareer/storage');

  final Directory? directoryOverride;
  final GameData? data;

  String? _lastError;
  Future<void> _writeChain = Future<void>.value();
  Directory? _cachedDirectory;

  String? get lastError => _lastError;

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

  Future<void> save(int slot, CareerState state) async {
    final encoded = SaveCodec.encode(state);
    final bytes = GZipCodec().encode(utf8.encode(encoded));
    final task = _writeChain.then((_) => _writeBytes(slot, bytes));
    _writeChain = task.catchError((_) {});
    return task;
  }

  Future<void> _writeBytes(int slot, List<int> bytes) async {
    final file = await _file(slot);
    final temp = File('${file.path}.$pid.tmp');
    temp.writeAsBytesSync(bytes, flush: true);
    if (file.existsSync()) {
      file.copySync('${file.path}.bak');
      file.deleteSync();
    }
    temp.renameSync(file.path);
  }

  Future<CareerState?> load(int slot) async {
    _lastError = null;
    final file = await _file(slot);
    final candidates = [file, File('${file.path}.bak')];
    for (final candidate in candidates) {
      if (!candidate.existsSync()) continue;
      try {
        final bytes = candidate.readAsBytesSync();
        final text = utf8.decode(GZipCodec().decode(bytes));
        final state = SaveCodec.decode(text);
        if (!identical(candidate, file)) {
          _lastError = 'Основной сейв повреждён, загружена резервная копия.';
        }
        return state;
      } catch (error) {
        _lastError = 'Не удалось прочитать сохранение: $error';
      }
    }
    return null;
  }

  Future<void> delete(int slot) async {
    final file = await _file(slot);
    for (final path in [file.path, '${file.path}.bak', '${file.path}.$pid.tmp']) {
      final target = File(path);
      if (target.existsSync()) target.deleteSync();
    }
  }

  Future<void> autosave(CareerState state) => save(autosaveSlot, state);

  Future<SaveSlotInfo?> info(int slot) async {
    final state = await load(slot);
    if (state == null) return null;
    final file = await _file(slot);
    DateTime savedAt;
    try {
      savedAt = file.lastModifiedSync();
    } catch (_) {
      savedAt = DateTime.now();
    }
    final clubName = state.clubId.isEmpty
        ? 'Без клуба'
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
    );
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
}
