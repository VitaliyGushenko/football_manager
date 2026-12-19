import 'dart:async';
import 'dart:isolate';

import 'package:footballmanager_sim/coach_career_sim.dart';

/// Результат симуляции остатка сезона в отдельном изоляте.
class SeasonSimulationResult {
  const SeasonSimulationResult({
    required this.data,
    required this.state,
    required this.daysAdvanced,
  });

  final GameData data;
  final CareerState state;
  final int daysAdvanced;
}

class SeasonSimulationHandle {
  SeasonSimulationHandle(this.future, this._cancel);

  final Future<SeasonSimulationResult?> future;
  final void Function() _cancel;

  void cancel() => _cancel();
}

/// Запускает доигрывание сезона в фоновом изоляте с прогрессом и отменой.
SeasonSimulationHandle runSeasonSimulation({
  required GameData data,
  required CareerState state,
  void Function(int done, int total)? onProgress,
}) {
  final replyPort = ReceivePort();
  final progressPort = ReceivePort();
  final completer = Completer<SeasonSimulationResult?>();
  Isolate? isolate;
  var cancelled = false;
  var closed = false;

  void closePorts() {
    if (closed) return;
    closed = true;
    replyPort.close();
    progressPort.close();
  }

  void finish(SeasonSimulationResult? result) {
    if (!completer.isCompleted) completer.complete(result);
    closePorts();
  }

  progressPort.listen((message) {
    if (message is Map) {
      final done = (message['done'] as num?)?.toInt() ?? 0;
      final total = (message['total'] as num?)?.toInt() ?? 365;
      onProgress?.call(done, total);
    }
  });

  replyPort.listen((message) {
    if (message is SeasonSimulationResult) {
      finish(cancelled ? null : message);
    } else if (message is Map && message['error'] != null) {
      if (!completer.isCompleted) {
        completer.completeError(StateError(message['error'].toString()));
      }
      closePorts();
    } else {
      finish(null);
    }
  });

  Future<void> start() async {
    try {
      final spawned = await Isolate.spawn<List<Object?>>(
        _seasonWorker,
        [data, state, replyPort.sendPort, progressPort.sendPort],
        errorsAreFatal: false,
      );
      isolate = spawned;
      if (cancelled) spawned.kill(priority: Isolate.immediate);
    } catch (error, stack) {
      if (!completer.isCompleted) completer.completeError(error, stack);
      closePorts();
    }
  }

  unawaited(start());

  return SeasonSimulationHandle(completer.future, () {
    cancelled = true;
    isolate?.kill(priority: Isolate.immediate);
    finish(null);
  });
}

void _seasonWorker(List<Object?> args) {
  final data = args[0] as GameData;
  final state = args[1] as CareerState;
  final SendPort reply = args[2] as SendPort;
  final SendPort progress = args[3] as SendPort;
  try {
    // Оценка горизонта: от текущей даты до последнего матча сезона.
    final today = state.date.year * 10000 + state.date.month * 100 + state.date.day;
    var maxDate = today;
    for (final fixtures in data.fixturesByLeague.values) {
      for (final fixture in fixtures) {
        final parts = fixture.date.split('-');
        if (parts.length != 3) continue;
        final value = (int.tryParse(parts[0]) ?? 0) * 10000 +
            (int.tryParse(parts[1]) ?? 0) * 100 +
            (int.tryParse(parts[2]) ?? 0);
        if (value > maxDate) maxDate = value;
      }
    }
    final total = ((maxDate - today).clamp(30, 400)).toInt();
    var days = 0;
    progress.send({'done': 0, 'total': total});
    while (!CareerEngine.isSeasonFinished(data, state) && days < 400) {
      CareerEngine.advanceOneDay(data, state);
      days++;
      if (days % 1 == 0) {
        progress.send({'done': days.clamp(0, total), 'total': total});
      }
    }
    reply.send(SeasonSimulationResult(data: data, state: state, daysAdvanced: days));
  } catch (error) {
    reply.send({'error': error.toString()});
  }
}
