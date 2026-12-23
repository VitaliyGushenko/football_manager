import 'dart:async';

import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;

/// Shared frame clock for the live match, replay and 3D view.
///
/// Production builds are driven by a [Ticker] (vsync aligned). Widget tests
/// keep using a periodic timer so `pumpAndSettle`-based tests do not hang on
/// a permanently scheduled ticker.
class MatchFrameClock {
  MatchFrameClock(this._onTick);

  final void Function(double elapsedMs) _onTick;

  Ticker? _ticker;
  Timer? _timer;
  DateTime _lastTimerTick = DateTime.now();
  Duration _lastTickerElapsed = Duration.zero;
  bool _hasTickerSample = false;
  bool _running = false;

  bool get isRunning => _running;

  static bool get _useTicker {
    try {
      final bindingName = SchedulerBinding.instance.runtimeType.toString();
      return !bindingName.contains('Test');
    } catch (_) {
      return false;
    }
  }

  void start() {
    if (_running) return;
    _running = true;
    if (_useTicker) {
      _lastTickerElapsed = Duration.zero;
      _hasTickerSample = false;
      _ticker ??= Ticker(_onTickerTick);
      _ticker!.start();
    } else {
      _lastTimerTick = DateTime.now();
      _timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
        if (!_running) return;
        final now = DateTime.now();
        final elapsedMs =
            now.difference(_lastTimerTick).inMicroseconds / 1000.0;
        _lastTimerTick = now;
        _onTick(elapsedMs);
      });
    }
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    _timer = null;
    _ticker?.stop();
  }

  void dispose() {
    stop();
    _ticker?.dispose();
    _ticker = null;
  }

  void _onTickerTick(Duration elapsed) {
    if (!_running) return;
    final elapsedMs = _hasTickerSample
        ? (elapsed - _lastTickerElapsed).inMicroseconds / 1000.0
        : 16.0;
    _hasTickerSample = true;
    _lastTickerElapsed = elapsed;
    _onTick(elapsedMs);
  }
}
