import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';

/// Необязательная возможность контроллера: отдавать полный кадр для рендера
/// в метрах (непрерывный движок). Легаси-матч и повтор могут её не иметь.
abstract class MatchFrameProvider {
  MatchRenderFrame? get renderFrame;

  /// Interpolated frame for live rendering; replays already interpolate and
  /// keep the default identity implementation.
  MatchRenderFrame? renderFrameAt(double alpha) => renderFrame;

  /// Fixed-step accumulator fraction for [renderFrameAt] (0..1).
  double get renderAlpha => 1.0;
}

/// Общий интерфейс для живого матча и повтора: всё, что нужно полю и HUD.
abstract class MatchPlayback implements Listenable {
  MatchBeat? get currentBeat;
  double get progress;
  ValueListenable<double> get progressListenable;
  MatchSnapshot get snapshot;
  MatchPhase get phase;
  Club get userClub;
}

/// Один сохранённый такт для повтора матча.
class MatchReplayFrame {
  const MatchReplayFrame({
    required this.beat,
    required this.snapshotBefore,
    required this.phaseAfter,
    this.renderTrack,
  });

  final MatchBeat beat;
  final MatchSnapshot snapshotBefore;
  final MatchPhase phaseAfter;

  /// Плотная временная шкала кадров рендера для 3D-повтора (если есть).
  final ReplayRenderTrack? renderTrack;
}

/// Контроллер просмотра повтора: пауза, шаг по тактам, перемотка и замедление.
class MatchReplayController extends ChangeNotifier
    implements MatchPlayback, MatchFrameProvider {
  MatchReplayController({
    required this.frames,
    required this.userClub,
    required this.firstHalfEnd,
    this.secondsPerMatchMinute = 4.5,
    this.homeClubId,
    this.awayClubId,
  }) {
    _lastTick = DateTime.now();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
  }

  static const List<double> availableSpeeds = [0.25, 0.5, 1.0, 2.0];

  final List<MatchReplayFrame> frames;
  @override
  final Club userClub;
  final double secondsPerMatchMinute;
  final int firstHalfEnd;
  final String? homeClubId;
  final String? awayClubId;

  Timer? _timer;
  bool _disposed = false;
  DateTime _lastTick = DateTime.now();
  int _index = 0;
  double _progress = 0;
  bool _playing = false;
  double _speed = 1.0;
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0);

  @override
  ValueListenable<double> get progressListenable => _progressNotifier;

  @override
  MatchBeat? get currentBeat => frames.isEmpty ? null : frames[_index].beat;

  MatchReplayFrame? get currentFrame => frames.isEmpty ? null : frames[_index];

  @override
  double get progress => _progress;

  @override
  MatchSnapshot get snapshot => frames[_index].snapshotBefore;

  /// Interpolated 3D render frame for the current playback position.
  ///
  /// Derived only from the recorded chunk track and the current progress, so
  /// seeking is deterministic and repeatable.
  @override
  MatchRenderFrame? get renderFrame {
    final frame = currentFrame;
    if (frame == null) return null;
    final track = frame.renderTrack;
    if (track == null || track.sampleCount == 0) return null;
    final snap = frame.snapshotBefore;
    return track.frameAtProgress(
      _progress,
      homeClubId: homeClubId ?? userClub.id,
      awayClubId: awayClubId ?? userClub.id,
      phase: phase,
      homeScore: snap.homeScore,
      awayScore: snap.awayScore,
    );
  }

  @override
  MatchRenderFrame? renderFrameAt(double alpha) => renderFrame;

  @override
  double get renderAlpha => 1.0;

  @override
  MatchPhase get phase {
    final frame = currentFrame;
    if (frame == null) return MatchPhase.finished;
    if (frame.beat.kind == BeatKind.halftime) return MatchPhase.halfTime;
    if (frame.beat.kind == BeatKind.fulltime) return MatchPhase.finished;
    return frame.phaseAfter;
  }

  int get frameIndex => _index;
  int get frameCount => frames.length;
  bool get isPlaying => _playing;
  double get speed => _speed;
  double get beatRealDuration {
    final frame = currentFrame;
    if (frame == null) return 1.0;
    final beat = frame.beat;
    if (beat.kind == BeatKind.halftime || beat.kind == BeatKind.fulltime) return 1.0;
    final raw = beat.durationSeconds * secondsPerMatchMinute / 60.0;
    return raw < 0.9 ? 0.9 : raw;
  }

  String get clockLabel {
    final frame = currentFrame;
    if (frame == null) return '00:00';
    final beat = frame.beat;
    final second = (beat.startSecond + (beat.endSecond - beat.startSecond) * _progress).round();
    final secondHalf = beat.kind == BeatKind.fulltime ||
        frame.phaseAfter == MatchPhase.secondHalf ||
        frame.phaseAfter == MatchPhase.finished;
    return _clockLabel(second, secondHalf: secondHalf);
  }

  String _clockLabel(int second, {required bool secondHalf}) {
    String two(int value) => value.toString().padLeft(2, '0');
    String reg(int total) => '${two(total ~/ 60)}:${two(total % 60)}';
    if (!secondHalf) {
      if (second <= 45 * 60) return reg(second);
      final extra = second - 45 * 60;
      return '45+${two(extra ~/ 60)}:${two(extra % 60)}';
    }
    final halfElapsed = second - firstHalfEnd;
    if (halfElapsed <= 45 * 60) return reg(45 * 60 + halfElapsed);
    final extra = halfElapsed - 45 * 60;
    return '90+${two(extra ~/ 60)}:${two(extra % 60)}';
  }

  void _onTick() {
    if (_disposed || !_playing) return;
    final now = DateTime.now();
    final elapsedMs = now.difference(_lastTick).inMicroseconds / 1000.0;
    _lastTick = now;
    final effectiveMs = elapsedMs < 12.0 ? 16.0 : elapsedMs.clamp(0.0, 120.0);
    final deltaSeconds = effectiveMs / 1000.0 * _speed;
    final duration = beatRealDuration <= 0 ? 1.0 : beatRealDuration;
    _progress = (_progress + deltaSeconds / duration).clamp(0.0, 1.0).toDouble();
    if (_progress >= 1.0) {
      if (_index + 1 < frames.length) {
        _index++;
        _progress = 0.0;
      } else {
        _playing = false;
      }
    }
    _progressNotifier.value = _progress;
    notifyListeners();
  }

  void play() {
    if (frames.isEmpty) return;
    if (_index == frames.length - 1 && _progress >= 1.0) {
      _index = 0;
      _progress = 0.0;
      _progressNotifier.value = 0.0;
    }
    _playing = true;
    _lastTick = DateTime.now();
    notifyListeners();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    notifyListeners();
  }

  void togglePlay() {
    if (_playing) {
      pause();
    } else {
      play();
    }
  }

  void setSpeed(double value) {
    if (!availableSpeeds.contains(value)) return;
    _speed = value;
    notifyListeners();
  }

  void stepFrame(int delta) {
    if (frames.isEmpty) return;
    _playing = false;
    _index = (_index + delta).clamp(0, frames.length - 1);
    _progress = 0.0;
    _progressNotifier.value = 0.0;
    notifyListeners();
  }

  void seekToFrame(int index) {
    if (frames.isEmpty) return;
    _playing = false;
    _index = index.clamp(0, frames.length - 1);
    _progress = 0.0;
    _progressNotifier.value = 0.0;
    notifyListeners();
  }

  void seekProgress(double value) {
    if (frames.isEmpty) return;
    _playing = false;
    _progress = value.clamp(0.0, 1.0).toDouble();
    _progressNotifier.value = _progress;
    notifyListeners();
  }

  bool _isInteresting(MatchBeat beat) {
    if (beat.kind == BeatKind.shot ||
        beat.kind == BeatKind.goal ||
        beat.kind == BeatKind.foul) {
      return true;
    }
    const types = {
      BeatEventType.goal,
      BeatEventType.save,
      BeatEventType.block,
      BeatEventType.miss,
      BeatEventType.turnover,
      BeatEventType.entry,
      BeatEventType.foul,
      BeatEventType.yellowCard,
      BeatEventType.redCard,
      BeatEventType.substitution,
      BeatEventType.injury,
    };
    return beat.events.any((event) => types.contains(event.type));
  }

  void seekInteresting(int direction) {
    if (frames.isEmpty || direction == 0) return;
    final step = direction > 0 ? 1 : -1;
    var index = _index + step;
    while (index >= 0 && index < frames.length) {
      if (_isInteresting(frames[index].beat)) {
        seekToFrame(index);
        return;
      }
      index += step;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _progressNotifier.dispose();
    super.dispose();
  }
}
