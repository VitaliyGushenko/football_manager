import 'dart:async';
import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/match_view_settings_controller.dart';
import '../../../app/theme.dart';
import '../../../l10n/arb_consts.dart';
import '../../../services/audio/audio_service.dart';
import '../frame_clock.dart';
import '../match_flow_controller.dart';
import '../match_replay.dart';
import '../match_pitch_shared.dart'
    show LivePitchVisuals, MatchPlayerChip;
import 'camera_framing.dart';
import 'match_3d_frame.dart';
import 'match_camera.dart';
import 'math3d.dart';
import 'pitch3d_painter.dart';

part 'pitch3d_view_state.dart';

part 'pitch_kit_palette.dart';

/// 3D match view (broadcast camera).
///
/// Consumes the engine's render frame ([MatchFrameProvider.renderFrame]) in
/// pitch meters; falls back to the legacy [MatchPlayback] beat adapter when no
/// render frame is available. Derives animation poses and event flashes from
/// the render frame intent/flight data and the live event feed.
class Pitch3DView extends StatefulWidget {
  const Pitch3DView({
    super.key,
    required this.controller,
    required this.homeClub,
    required this.awayClub,
    this.showZones = false,
    this.cameraMode = Pitch3DCameraMode.auto,
    this.minimal = false,
    this.sceneSeed,
    this.showTactical = false,
    this.showDiagnostics = false,
    this.focusPlayerId,
    this.controlledId,
    this.manualControls = false,
    this.disableGestures = false,
  });

  final MatchPlayback controller;
  final Club homeClub;
  final Club awayClub;
  final bool showZones;
  final Pitch3DCameraMode cameraMode;

  /// Fullscreen mode: no possession label, selected tag/chip or tap select.
  final bool minimal;

  /// Fixture/stadium seed for deterministic weather and stadium styling.
  final String? sceneSeed;

  /// Show tactical hints on pause/replay for the selected player.
  final bool showTactical;

  /// Debug-only performance overlay (FPS and effect tier).
  final bool showDiagnostics;

  /// Режим карьеры игрока: камера следит за смесью персонажа и мяча, персонаж
  /// визуально выделен.
  final String? focusPlayerId;

  /// Управляемый игрок (для стрелки-маркера), отдельно от выбранного тапом.
  final String? controlledId;

  /// Включены ли нижние контролы ручного управления (учитываются в safe-rect
  /// камеры: нижняя граница кадра поднимается до 76% высоты).
  final bool manualControls;

  /// Отключить конфликтующие жесты поля (тап-выбор и пинч-зум), пока активно
  /// ручное управление джойстиком.
  final bool disableGestures;

  @override
  State<Pitch3DView> createState() => _Pitch3DViewState();
}

class _Pitch3DViewState extends State<Pitch3DView> {
  String? _selectedId;
  double _cameraX = Pitch3DCamera.fieldLength / 2;
  bool _cameraReady = false;
  double _cameraY = Pitch3DCamera.halfwayY;
  bool _cameraYReady = false;
  double _lastViewportWidth = 0;
  double _lastViewportHeight = 0;
  Size _viewportSize = const Size(320, 200);
  double _userZoom = 1.0;
  double _zoomAtScaleStart = 1.0;
  bool _zoomPersistPending = false;
  static const double _zoomStep = 0.25;
  double _ballVx = 0;
  final List<Vec3> _trail = <Vec3>[];
  final Map<String, _PlayerAnim> _anims = <String, _PlayerAnim>{};
  final Map<String, _ActionPoseSample> _actionPoses =
      <String, _ActionPoseSample>{};
  final Map<String, _PlayerAnim> _officialAnims = <String, _PlayerAnim>{};
  bool _officialsReady = false;
  double _refX = 52.5;
  double _refY = 34;
  double _refVx = 0;
  double _refVy = 0;
  double _linesX = 52.5;
  double _linesY = 70.5;
  double _linesVx = 0;
  double _linesVy = 0;
  double _lastOfficialBallX = 52.5;
  double _lastOfficialBallY = 34;
  final Map<String, double> _celebrateBlend = <String, double>{};
  MatchFrameClock? _frameClock;
  double _pendingRenderDt = 0;
  double _smoothedFrameMs = 16.0;
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);
  double _lastSimTime = -1;
  bool _sceneDirty = false;
  bool _skipRenderFrame = false;
  bool _wasPaused = false;
  double _tickReplayProgress = -1;
  int _tickReplayIndex = -1;
  Pitch3DCamera? _modeFromCamera;
  double _modeBlend = 1.0;
  Pitch3DCameraMode _directorMode = Pitch3DCameraMode.auto;
  int _behindGoalSide = 0;
  Pitch3DFrame? _lastFrame;
  Pitch3DCamera _lastCamera = const Pitch3DCamera(
    targetX: Pitch3DCamera.fieldLength / 2,
  );
  CameraFramingState _framingState = const CameraFramingState();
  bool _aimEngaged = false;
  bool _aimReleasing = false;
  double _aimMix = 0.0;
  double _aimRelease = 0.0;
  Pitch3DCamera? _aimFromCamera;
  Pitch3DCamera? _aimReleaseFromCamera;

  // Event/action effects (real-time timers, frozen while the match is paused).
  final Map<String, _PoseState> _poses = <String, _PoseState>{};
  final Set<String> _tackleLatched = <String>{};
  Pitch3DFlashType _flashType = Pitch3DFlashType.none;
  double _flashRemaining = 0;
  double _flashTotal = 1;
  double _celebrateRemaining = 0;
  double _celebrateTotal = 1;
  bool _celebrateIsHome = false;
  int _seenFeedCount = 0;
  RenderBallFlight _prevFlightKind = RenderBallFlight.none;
  String? _prevActorId;
  final Set<String> _kickWindupLatched = <String>{};
  final List<_ParticleState> _particles = <_ParticleState>[];
  double _ballSpin = 0;
  double _prevBallZ = 0;
  double _fxTime = 0;
  double _dangerBlend = 0;
  double _goalZoom = 0;
  double _goalShakeRemaining = 0;
  double _goalShakeTotal = 0.65;
  bool _autoLow = false;
  int _slowFpsWindows = 0;
  int _fastFpsWindows = 0;
  double _fpsAccum = 0;
  int _fpsFrames = 0;
  List<double>? _heatCache;
  String? _heatKey;
  final List<double> _heatAccum = List<double>.filled(48, 0.0);
  int _heatProcessedTracks = 0;
  double _heatMax = 0.0;
  String? _paletteCacheKey;
  _KitPalette? _paletteCache;

  bool get _lowEffects {
    final quality = MatchViewSettingsController.instance.effectQuality;
    return quality == MatchEffectQuality.low ||
        (quality == MatchEffectQuality.auto && _autoLow);
  }

  String? get _effectiveControlledId =>
      widget.controlledId ?? widget.focusPlayerId;

  bool get _tacticsPaused {
    final controller = widget.controller;
    if (controller is MatchFlowController) return controller.isPaused;
    if (controller is MatchReplayController) return !controller.isPlaying;
    return false;
  }

  // Replay-derived effects: deterministic from replay progress + beat events.
  Pitch3DFlashType _replayFlashType = Pitch3DFlashType.none;
  double _replayFlashIntensity = 0;
  double _replayFlashPhase = 0;
  bool _replayCelebrateActive = false;
  bool _replayCelebrateIsHome = false;
  double _replayCelebratePhase = 0;
  int _lastReplayFrameIndex = -1;
  double _lastReplayProgress = 0;

  late Pitch3DWeather _weather;

  @override
  void initState() {
    super.initState();
    final seed = widget.sceneSeed ?? '${widget.homeClub.id}|${widget.awayClub.id}';
    final hash = playerAppearanceSeed(seed);
    _weather = hash % 5 == 0
        ? Pitch3DWeather.rain
        : (hash % 3 == 0 ? Pitch3DWeather.evening : Pitch3DWeather.day);
    final controller = widget.controller;
    if (controller is MatchFlowController) {
      _seenFeedCount = controller.feedCount;
    }
    _userZoom = MatchViewSettingsController.instance.zoom
        .clamp(
          MatchViewSettingsController.minZoom,
          MatchViewSettingsController.maxZoom,
        )
        .toDouble();
    controller.addListener(_onControllerSignal);
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant Pitch3DView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cameraMode != widget.cameraMode) {
      _modeFromCamera = _lastCamera;
      _modeBlend = 0.0;
      _directorMode = widget.cameraMode;
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerSignal);
      widget.controller.addListener(_onControllerSignal);
      _lastFrame = null;
      _lastSimTime = -1;
      _cameraReady = false;
      _cameraYReady = false;
      _framingState = const CameraFramingState();
      _trail.clear();
      _anims.clear();
      _actionPoses.clear();
      _celebrateBlend.clear();
      _poses.clear();
      _officialsReady = false;
      _officialAnims.clear();
      _modeFromCamera = null;
      _modeBlend = 1.0;
      _directorMode = widget.cameraMode;
      _aimEngaged = false;
      _aimReleasing = false;
      _aimMix = 0.0;
      _aimRelease = 0.0;
      _aimFromCamera = null;
      _aimReleaseFromCamera = null;
      _sceneDirty = true;
      if (widget.controller is MatchFlowController) {
        _seenFeedCount =
            (widget.controller as MatchFlowController).feedCount;
      } else {
        _seenFeedCount = 0;
      }
      _tickReplayProgress = -1;
      _tickReplayIndex = -1;
      _syncTimer();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerSignal);
    _frameClock?.dispose();
    _frameClock = null;
    _frameTick.dispose();
    super.dispose();
  }

  void _setUserZoom(double value, {bool persist = false}) {
    final next = value
        .clamp(
          MatchViewSettingsController.minZoom,
          MatchViewSettingsController.maxZoom,
        )
        .toDouble();
    if ((next - _userZoom).abs() > 0.0001) {
      setState(() {
        _userZoom = next;
        _sceneDirty = true;
      });
    }
    if (persist) {
      unawaited(MatchViewSettingsController.instance.setZoom(next));
    }
  }

  void _syncTimer() {
    if (!mounted) return;
    final paused = _isPaused(widget.controller);
    if (paused) {
      _wasPaused = true;
      _frameClock?.stop();
    } else if (_frameClock == null || !_frameClock!.isRunning) {
      _pendingRenderDt = 0;
      _frameClock ??= MatchFrameClock(_onTimerTick);
      _frameClock!.start();
    }
  }

  void _onControllerSignal() {
    if (!mounted) return;
    final controller = widget.controller;
    if (_isPaused(controller) && controller is MatchReplayController) {
      if (controller.progress != _tickReplayProgress ||
          controller.frameIndex != _tickReplayIndex) {
        _tickReplayProgress = controller.progress;
        _tickReplayIndex = controller.frameIndex;
        _refreshScene(0.0, _viewportSize);
        _frameTick.value++;
        return;
      }
    } else if (!_isPaused(controller)) {
      _tickReplayProgress = -1;
      _tickReplayIndex = -1;
    }
    _syncTimer();
  }

  double _controllerSpeed(MatchPlayback controller) {
    if (controller is MatchFlowController) {
      return controller.speed * controller.playbackTimeScale;
    }
    if (controller is MatchReplayController) return controller.speed;
    return 1.0;
  }

  bool _isPaused(MatchPlayback controller) {
    if (controller is MatchFlowController) return controller.isPaused;
    if (controller is MatchReplayController) return !controller.isPlaying;
    return false;
  }

  void _onTimerTick(double elapsedMs) {
    if (!mounted) return;
    final effectiveMs = elapsedMs < 12.0 ? 16.0 : elapsedMs.clamp(0.0, 120.0);
    if (elapsedMs >= 4.0 && elapsedMs < 250.0) {
      _smoothedFrameMs = _smoothedFrameMs * 0.9 + elapsedMs * 0.1;
    }
    final dt = effectiveMs / 1000.0;
    final controller = widget.controller;
    if (_isPaused(controller)) {
      _wasPaused = true;
      return;
    }
    _pendingRenderDt += dt;
    if (_wasPaused) {
      _wasPaused = false;
      _pendingRenderDt = 0;
    }
    if (_lowEffects) {
      _skipRenderFrame = !_skipRenderFrame;
      if (_skipRenderFrame) return;
    }
    final realDt = _pendingRenderDt.clamp(0.0, 0.1).toDouble();
    _pendingRenderDt = 0;
    _refreshScene(realDt, _viewportSize);
    _frameTick.value++;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final beat = controller.currentBeat;
        final snapshot = controller.snapshot;
        final activeIds = <String>{
          ...snapshot.homePlayers.map((p) => p.playerId),
          ...snapshot.awayPlayers.map((p) => p.playerId),
        };
        if (_selectedId != null && !activeIds.contains(_selectedId) &&
            controller is! MatchReplayController) {
          _selectedId = null;
        }
        final effectiveSelectedId = widget.minimal ? null : _selectedId;
        MatchPlayerInfo? selected;
        if (effectiveSelectedId != null) {
          for (final p in [...snapshot.homePlayers, ...snapshot.awayPlayers]) {
            if (p.playerId == effectiveSelectedId) {
              selected = p;
              break;
            }
          }
        }
        final label = LivePitchVisuals.possessionLabel(
          beat: beat,
          userClubId: controller.userClub.id,
          phase: controller.phase,
        );
        final isReplay = controller is MatchReplayController;
        final flashType = isReplay ? _replayFlashType : _activeFlashType;
        final flashIntensity = isReplay
            ? _replayFlashIntensity
            : _flashIntensity;
        final flashPhase = isReplay ? _replayFlashPhase : _flashPhase;
        return LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(
              constraints.maxWidth.isFinite ? constraints.maxWidth : 320,
              constraints.maxHeight.isFinite ? constraints.maxHeight : 200,
            );
            if (size != _viewportSize) {
              _viewportSize = size;
              _sceneDirty = true;
              _cameraYReady = false;
              _framingState = _framingState.copyWith(
                targetX: _cameraX,
                targetY: _cameraY,
              );
            }
            final pausedNow = _isPaused(controller);
            if (_lastFrame == null || (_sceneDirty && pausedNow)) {
              _sceneDirty = false;
              _refreshScene(0.0, size);
            }
            _lastViewportWidth = size.width;
            _lastViewportHeight = size.height;
            return ValueListenableBuilder<int>(
              valueListenable: _frameTick,
              builder: (context, tick, child) {
            final frame = _lastFrame!;
            final camera = _lastCamera;
            final tactical = (widget.showTactical &&
                    !widget.minimal &&
                    _tacticsPaused &&
                    effectiveSelectedId != null)
                ? _buildTactical(frame, effectiveSelectedId)
                : null;
            // Floating name tag above the selected player.
            Offset? tagAnchor;
            final proj = camera.projection(size.width, size.height);
            if (effectiveSelectedId != null) {
              for (final p in frame.players) {
                if (p.id != effectiveSelectedId) continue;
                final ground = proj.project(Vec3(p.x, p.y, 0));
                if (ground != null) {
                  final h = Pitch3DPainter.figureHeightPixels(
                    ground.pixelsPerMeter,
                    p.appearanceSeed,
                    energy: p.energy,
                  );
                  tagAnchor = Offset(ground.x, ground.y - h * 0.98);
                }
                break;
              }
            }
            // Owner name/number pill when no player is selected.
            Pitch3DPlayer? ownerPlayer;
            Offset? ownerAnchor;
            if (!widget.minimal && selected == null) {
              for (final p in frame.players) {
                if (!p.isOwner) continue;
                ownerPlayer = p;
                final ground = proj.project(Vec3(p.x, p.y, 0));
                if (ground != null) {
                  final h = Pitch3DPainter.figureHeightPixels(
                    ground.pixelsPerMeter,
                    p.appearanceSeed,
                    energy: p.energy,
                  );
                  ownerAnchor = Offset(ground.x, ground.y - h * 0.92);
                }
                break;
              }
            }
            // Off-screen ball direction indicator for the zoomed camera.
            Widget? ballIndicator;
            if (camera.distanceScale < 0.98 || _userZoom > 1.02) {
              final q = proj.project(
                Vec3(frame.ball.x, frame.ball.y, frame.ball.z),
              );
              double bx;
              double by;
              if (q != null) {
                bx = q.x;
                by = q.y;
              } else {
                final dirX = frame.ball.x >= camera.targetX ? 1.0 : -1.0;
                bx = size.width / 2 + dirX * size.width * 0.45;
                by = size.height * 0.86;
              }
              const margin = 18.0;
              if (q == null ||
                  bx < margin ||
                  bx > size.width - margin ||
                  by < margin ||
                  by > size.height - margin) {
                final cx = bx.clamp(margin, math.max(margin, size.width - margin));
                final cy = by.clamp(margin, math.max(margin, size.height - margin));
                final angle = math.atan2(
                  by - size.height / 2,
                  bx - size.width / 2,
                );
                ballIndicator = Positioned(
                  left: cx - 11,
                  top: cy - 11,
                  child: IgnorePointer(
                    child: Container(
                      key: const ValueKey('pitch-ball-indicator'),
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white54),
                      ),
                      child: Transform.rotate(
                        angle: angle,
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                );
              }
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (widget.minimal || widget.disableGestures)
                      ? null
                      : (details) => _handleTap(details.localPosition, size),
                  onScaleStart: widget.disableGestures
                      ? null
                      : (_) {
                          _zoomAtScaleStart = _userZoom;
                          _zoomPersistPending = false;
                        },
                  onScaleUpdate: widget.disableGestures
                      ? null
                      : (details) {
                          if (details.pointerCount < 2) return;
                          _setUserZoom(_zoomAtScaleStart * details.scale);
                          _zoomPersistPending = true;
                        },
                  onScaleEnd: widget.disableGestures
                      ? null
                      : (_) {
                          if (_zoomPersistPending) {
                            _zoomPersistPending = false;
                            unawaited(
                              MatchViewSettingsController.instance.setZoom(_userZoom),
                            );
                          }
                        },
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: Pitch3DPainter(
                        frame: frame,
                        camera: camera,
                        showZones: widget.showZones && !widget.minimal,
                        selectedId: effectiveSelectedId,
                        controlledId: _effectiveControlledId,
                        reduceMotion: MatchViewSettingsController
                            .instance
                            .reduceMotion,
                        cornerRadius: widget.minimal ? 0.0 : 10.0,
                        lowEffects: _lowEffects,
                        tactical: tactical,
                        flashType: flashType,
                        flashIntensity: flashIntensity,
                        flashPhase: flashPhase,
                      ),
                    ),
                  ),
                ),
                if (!widget.minimal)
                  Positioned(
                    left: 10,
                    top: 8,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.42),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (selected != null && tagAnchor != null)
                  Positioned(
                    left: (tagAnchor.dx - 46).clamp(
                      4.0,
                      math.max(4.0, size.width - 96),
                    ),
                    top: (tagAnchor.dy - 28).clamp(
                      4.0,
                      math.max(4.0, size.height - 28),
                    ),
                    child: IgnorePointer(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 104),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          selected.squadNumber == null
                              ? selected.shortName
                              : '${selected.squadNumber} · ${selected.shortName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (ownerPlayer != null && ownerAnchor != null)
                  Positioned(
                    left: (ownerAnchor.dx - 40).clamp(
                      4.0,
                      math.max(4.0, size.width - 84),
                    ),
                    top: (ownerAnchor.dy - 22).clamp(
                      4.0,
                      math.max(4.0, size.height - 22),
                    ),
                    child: IgnorePointer(
                      child: Container(
                        key: const ValueKey('pitch-owner-tag'),
                        constraints: const BoxConstraints(maxWidth: 96),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Text(
                          ownerPlayer.number == null
                              ? ownerPlayer.name
                              : '${ownerPlayer.number} · ${ownerPlayer.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ?ballIndicator,
                if (widget.showDiagnostics)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${(1000 / _smoothedFrameMs).round()} FPS · '
                          '${_lowEffects ? 'LOW' : 'HIGH'}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!widget.minimal)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _buildZoomControls(),
                  ),
                if (selected != null)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: MatchPlayerChip(
                      info: selected,
                      onClose: () => setState(() => _selectedId = null),
                    ),
                  ),
              ],
            );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildZoomControls() {
    Widget zoomButton({
      required Key key,
      required String tooltip,
      required Widget child,
      required VoidCallback onTap,
      bool enabled = true,
    }) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Opacity(
            opacity: enabled ? 1.0 : 0.35,
            child: SizedBox(
              width: 34,
              height: 28,
              child: Center(child: child),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          zoomButton(
            key: const ValueKey('pitch-zoom-in'),
            tooltip: ArbStrings.matchZoomIn,
            enabled: _userZoom < MatchViewSettingsController.maxZoom - 0.001,
            onTap: () =>
                _setUserZoom(_userZoom + _zoomStep, persist: true),
            child: const Icon(
              Icons.add_rounded,
              size: 17,
              color: Colors.white,
            ),
          ),
          InkWell(
            key: const ValueKey('pitch-zoom-reset'),
            onTap: () => _setUserZoom(1.0, persist: true),
            child: Tooltip(
              message: ArbStrings.matchZoomReset,
              child: Container(
                width: 34,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.symmetric(
                    horizontal: BorderSide(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                child: Text(
                  '${_userZoom.toStringAsFixed(2)}x',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          zoomButton(
            key: const ValueKey('pitch-zoom-out'),
            tooltip: ArbStrings.matchZoomOut,
            enabled: _userZoom > MatchViewSettingsController.minZoom + 0.001,
            onTap: () =>
                _setUserZoom(_userZoom - _zoomStep, persist: true),
            child: const Icon(
              Icons.remove_rounded,
              size: 17,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Frame assembly
  // ---------------------------------------------------------------------------

  void _refreshScene(double realDt, Size size) {
    if (size.isEmpty) size = const Size(320, 200);
    final controller = widget.controller;
    MatchRenderFrame? render;
    if (controller is MatchFrameProvider) {
      final provider = controller as MatchFrameProvider;
      render = provider.renderFrameAt(provider.renderAlpha);
    }
    double simDt = realDt;
    if (render != null) {
      if (_lastSimTime >= 0 && render.simTime >= _lastSimTime - 1e-6) {
        simDt = (render.simTime - _lastSimTime).clamp(0.0, 0.2).toDouble();
      } else {
        simDt = 0.0;
        if (_lastSimTime >= 0) {
          _cameraReady = false;
          _cameraYReady = false;
          _officialsReady = false;
        }
      }
      _lastSimTime = render.simTime;
    }
    final frame = render != null
        ? _buildFrameFromEngine(render, realDt: realDt, simDt: simDt)
        : _emptyFrame();
    _lastFrame = frame;

    final speed = _controllerSpeed(controller);
    final speedScale = math.sqrt(speed.clamp(0.5, 4.0)).toDouble();
    _lastCamera = _resolveCamera(realDt, size, frame, speedScale);
    _sceneDirty = false;
  }

  Pitch3DFrame _emptyFrame() {
    final homePrimary = colorFromHex(widget.homeClub.colors.primary);
    final homeSecondary = colorFromHex(widget.homeClub.colors.secondary);
    return Pitch3DFrame(
      players: const <Pitch3DPlayer>[],
      ball: const Pitch3DBall(
        x: Pitch3DCamera.fieldLength / 2,
        y: Pitch3DCamera.halfwayY,
      ),
      homeColor: homePrimary,
      awayColor: colorFromHex(widget.awayClub.colors.primary),
      homeTrim: homeSecondary,
      awayTrim: colorFromHex(widget.awayClub.colors.secondary),
    );
  }

  Pitch3DWeather _weatherFromName(String weather) => switch (weather) {
    'evening' => Pitch3DWeather.evening,
    'rain' => Pitch3DWeather.rain,
    _ => Pitch3DWeather.day,
  };

  /// Primary path: full engine render frame in meters (positions, velocities,
  /// ball height and flight kind).
  Pitch3DFrame _buildFrameFromEngine(
    MatchRenderFrame render, {
    required double realDt,
    required double simDt,
  }) {
    final dt = realDt;
    _weather = _weatherFromName(render.weather);
    _advanceEffects(realDt: realDt, simDt: simDt, render: render);
    _syncReplayEffects();

    final palette = _kitPalette();
    final ballX = render.ball.x;
    final ballY = render.ball.y;
    final ballZ = render.ball.z;
    final ballVx = render.ball.vx;
    final ballVy = render.ball.vy;
    final ballVz = render.ball.vz;
    final ballSpeed = math.sqrt(
      ballVx * ballVx + ballVy * ballVy + ballVz * ballVz,
    );

    if (dt > 0.001) {
      if (render.ball.flightKind.isFlight && ballSpeed > 8) {
        _trail.add(Vec3(ballX, ballY, ballZ));
        if (_trail.length > 14) _trail.removeAt(0);
      } else if (_trail.isNotEmpty) {
        _trail.removeAt(0);
      }
    }
    _ballVx = _ballVx + (ballVx - _ballVx) * 0.35;
    if (dt > 0.001) {
      if (render.ball.flightKind.isFlight || ballSpeed > 4) {
        final horizontal = math.sqrt(ballVx * ballVx + ballVy * ballVy);
        final dir = horizontal > 0.1 ? (ballVx >= 0 ? 1.0 : -1.0) : 1.0;
        _ballSpin +=
            (ballSpeed * simDt / 0.22).clamp(-2.5, 2.5).toDouble() * dir;
      }
      if (_prevBallZ > 0.5 && ballZ <= 0.12) {
        _spawnDust(
          ballX,
          ballY,
          count: 6,
          color: render.ball.flightKind.isFlight
              ? const Color(0xFFBFE3F5)
              : const Color(0xFF9FC49A),
        );
        if (widget.controller is! MatchReplayController) {
          unawaited(
            AudioService.instance.playSfxScaled(
              'click',
              render.ball.flightKind.isFlight ? 0.30 : 0.16,
            ),
          );
        }
      }
    }
    _prevBallZ = ballZ;

    final players = <Pitch3DPlayer>[];
    final renderPlayers = <RenderPlayer>[
      ...render.players,
      ...render.departingPlayers,
    ];
    for (final rp in renderPlayers) {
      final gk = rp.slot == 'GK';
      final speed = math.sqrt(rp.vx * rp.vx + rp.vy * rp.vy);
      final prev = _anims[rp.playerId];
      var stride = 0.0;
      if (prev != null) {
        final dx = rp.x - prev.x;
        final dy = rp.y - prev.y;
        final dist = math.sqrt(dx * dx + dy * dy);
        stride = prev.stride +
            (dist < 35 ? runStrideIncrement(dist, speed) : 0.0);
      }
      final targetFacing = rp.facing.isFinite
          ? rp.facing
          : (speed > 0.6
                ? math.atan2(rp.vy, rp.vx).toDouble()
                : math.atan2(ballY - rp.y, ballX - rp.x).toDouble());
      var facing = targetFacing;
      if (prev != null && simDt > 0.0001) {
        final delta = _angleDelta(prev.facing, targetFacing);
        final k = 1.0 - math.exp(-12.0 * simDt);
        facing = prev.facing + delta * k;
      }
      _anims[rp.playerId] = _PlayerAnim(rp.x, rp.y, stride, facing);

      final shirt = gk
          ? (rp.isHome ? palette.gkHome : palette.gkAway)
          : (rp.isHome ? palette.homePrimary : palette.awayPrimary);
      final shorts = gk
          ? const Color(0xFF1C1C1C)
          : (rp.isHome ? palette.homeShorts : palette.awayShorts);
      final trim = gk
          ? const Color(0xFF1C1C1C)
          : (rp.isHome ? palette.homeTrim : palette.awayTrim);
      var basePose = _poseFor(rp.playerId, rp.isHome);
      if (basePose.pose == Pitch3DPose.run) {
        basePose = _locomotionPose(rp, basePose);
      }
      final isReplay = widget.controller is MatchReplayController;
      final celebratingIntent = rp.intent == 'celebrate' && !isReplay;
      final celebrateBlend = _celebrateBlendFor(
        rp.playerId,
        celebratingIntent,
        simDt,
      );
      var poseSample = celebrateBlend > 0.001 &&
              basePose.pose != Pitch3DPose.celebrate
          ? (
              pose: Pitch3DPose.celebrate,
              phase:
                  (_fxTime * 1.5 +
                      (playerAppearanceSeed(rp.playerId) % 11) * 0.09) %
                  1.0,
              previousPose: basePose.pose,
              previousPhase: basePose.phase,
              blend: celebrateBlend,
            )
          : basePose;
      if (celebrateBlend <= 0.001) {
        final actionSample = _poseFromAction(rp, simDt);
        if (actionSample != null) poseSample = actionSample;
      } else if (rp.action.isNotEmpty) {
        // Keep action tracking current so the follow-up pose does not snap.
        _poseFromAction(rp, simDt);
      }

      players.add(
        Pitch3DPlayer(
          id: rp.playerId,
          name: rp.shortName,
          number: rp.squadNumber,
          slot: rp.slot,
          isHome: rp.isHome,
          x: rp.x,
          y: rp.y,
          vx: rp.vx,
          vy: rp.vy,
          facing: facing,
          stride: stride,
          shirtColor: shirt,
          shortsColor: shorts,
          trimColor: trim,
          intent: rp.intent,
          yellowCards: rp.yellowCards,
          pose: poseSample.pose,
          posePhase: poseSample.phase,
          isOwner: rp.playerId == render.ball.ownerId,
          selected: rp.playerId == _selectedId,
          isControlled: rp.playerId == _effectiveControlledId,
          isGoalkeeper: gk,
          energy: rp.energy,
          appearanceSeed: playerAppearanceSeed(rp.playerId),
          previousPose: poseSample.previousPose,
          previousPosePhase: poseSample.previousPhase,
          poseBlend: poseSample.blend,
          offBalance: rp.offBalance,
        ),
      );
    }

    final alive = <String>{for (final p in players) p.id};
    _anims.removeWhere((id, _) => !alive.contains(id));
    _celebrateBlend.removeWhere((id, _) => !alive.contains(id));
    _actionPoses.removeWhere((id, _) => !alive.contains(id));
    final officials = _buildOfficials(
      ballX,
      ballY,
      simDt,
      penalty: render.penalty,
      setPiece: render.setPiece,
    );
    final flowController = widget.controller;
    final manualAim =
        flowController is MatchFlowController ? flowController.manualShotAim : null;

    return Pitch3DFrame(
      players: players,
      ball: Pitch3DBall(
        x: ballX,
        y: ballY,
        z: ballZ,
        vx: ballVx,
        vy: ballVy,
        vz: ballVz,
        trail: _lowEffects ? const <Vec3>[] : _trailFrame(),
        spin: _ballSpin,
        flightKind: render.ball.flightKind.name,
      ),
      homeColor: palette.homePrimary,
      awayColor: palette.awayPrimary,
      homeTrim: palette.homeSecondaryRaw,
      awayTrim: palette.awaySecondaryRaw,
      particles: _lowEffects
          ? const <Pitch3DParticle>[]
          : _frameParticles(),
      weather: _weather,
      time: _fxTime,
      ownerId: render.ownerId,
      passTargetId: render.ball.targetPlayerId,
      referee: officials.$1,
      linesman: officials.$2,
      dangerLevel: render.dangerLevel,
      ballInPlay: render.ballInPlay,
      setPieceType: render.setPieceType,
      setPiecePhase: render.setPiece?.phase ?? '',
      setPieceProgress: render.setPiece?.progress ?? 0.0,
      setPieceSpotX: render.setPiece?.spotX ?? render.ball.x,
      setPieceSpotY: render.setPiece?.spotY ?? render.ball.y,
      setPieceAttackDirection: render.setPiece?.attackDirection ?? 1.0,
      setPieceTakerId: render.setPiece?.takerId,
      penaltyActive:
          render.penalty != null && !render.penalty!.isShootout,
      penaltyGoalX: render.penalty?.goalX ?? 0.0,
      crowdFill: render.capacity > 0
          ? (render.attendance / render.capacity).clamp(0.25, 1.0).toDouble()
          : 0.85,
      stadiumTier: render.capacity >= 60000
          ? 2
          : (render.capacity >= 30000 ? 1 : 0),
      stadiumName: render.stadiumName,
      competitionName: render.competitionName,
      homeAttackDirection: render.homeAttackDirection,
      offsideFlag: render.offsideFlag,
      homeScore: render.homeScore,
      awayScore: render.awayScore,
      shotAim: manualAim == null
          ? null
          : Pitch3DShotAim(
              targetY: manualAim.targetY,
              power: manualAim.power,
              charging: manualAim.charging,
            ),
    );
  }

  ({
    Pitch3DPose pose,
    double phase,
    Pitch3DPose previousPose,
    double previousPhase,
    double blend,
  })
  _locomotionPose(
    RenderPlayer rp,
    ({
      Pitch3DPose pose,
      double phase,
      Pitch3DPose previousPose,
      double previousPhase,
      double blend,
    })
    fallback,
  ) {
    if (rp.action.isNotEmpty) return fallback;
    final speed = math.sqrt(rp.vx * rp.vx + rp.vy * rp.vy);
    Pitch3DPose? pose;
    if (rp.slot == 'GK' && speed < 1.2 && !rp.sentOff && !rp.injured) {
      pose = Pitch3DPose.gkSet;
    } else if (speed > 7.1 && rp.slot != 'GK') {
      pose = Pitch3DPose.sprint;
    } else if (speed > 0.35 && rp.slot != 'GK') {
      final forward =
          rp.vx * math.cos(rp.facing) + rp.vy * math.sin(rp.facing);
      final tracking =
          rp.intent == 'markOpponent' ||
          rp.intent == 'pressBall' ||
          rp.intent == 'blockShotLine' ||
          rp.intent == 'setPieceMark';
      if (tracking && forward < -0.15) {
        pose = Pitch3DPose.backpedal;
      } else if (tracking && speed < 2.4) {
        pose = Pitch3DPose.jockey;
      }
    }
    if (pose == null) return fallback;
    return (
      pose: pose,
      phase: 0.5,
      previousPose: fallback.pose,
      previousPhase: fallback.phase,
      blend: math.min(1.0, speed / 1.2 + 0.35),
    );
  }

  double _posePhaseForAction(
    double progress,
    double contactFraction,
    Pitch3DPose pose,
  ) {
    if (contactFraction <= 0.02 || contactFraction >= 0.95) return progress;
    const timedPoses = {
      Pitch3DPose.kick,
      Pitch3DPose.pass,
      Pitch3DPose.cross,
      Pitch3DPose.longPass,
      Pitch3DPose.volley,
      Pitch3DPose.header,
      Pitch3DPose.jumpHeader,
      Pitch3DPose.throwIn,
      Pitch3DPose.dive,
      Pitch3DPose.gkDiveLow,
      Pitch3DPose.gkDiveHigh,
      Pitch3DPose.gkPunch,
    };
    if (!timedPoses.contains(pose)) return progress;
    const contactPosePhase = 0.45;
    if (progress <= contactFraction) {
      return contactPosePhase * progress / contactFraction;
    }
    return contactPosePhase +
        (1.0 - contactPosePhase) *
            (progress - contactFraction) /
            (1.0 - contactFraction);
  }

  /// Maps engine action timelines to painter poses, blending in smoothly.
  ({
    Pitch3DPose pose,
    double phase,
    Pitch3DPose previousPose,
    double previousPhase,
    double blend,
  })?
  _poseFromAction(RenderPlayer rp, double simDt) {
    final kind = rp.action;
    if (kind.isEmpty) {
      if (rp.intent == 'penaltyFoul') {
        return (
          pose: Pitch3DPose.fall,
          phase: 0.6,
          previousPose: Pitch3DPose.run,
          previousPhase: 0.0,
          blend: 1.0,
        );
      }
      if (rp.intent == 'penaltyKick') {
        return (
          pose: Pitch3DPose.kick,
          phase: 0.45,
          previousPose: Pitch3DPose.run,
          previousPhase: 0.0,
          blend: 0.8,
        );
      }
      if (rp.intent == 'goalkeeperSave') {
        return (
          pose: Pitch3DPose.catchBall,
          phase: 0.5,
          previousPose: Pitch3DPose.run,
          previousPhase: 0.0,
          blend: 0.8,
        );
      }
      final prev = _actionPoses[rp.playerId];
      if (prev == null) {
        final speed = math.sqrt(rp.vx * rp.vx + rp.vy * rp.vy);
        if (rp.energy < 28.0 && speed < 0.9 && !rp.sentOff && !rp.injured) {
          return (
            pose: Pitch3DPose.handsOnKnees,
            phase: 0.5,
            previousPose: Pitch3DPose.run,
            previousPhase: 0.0,
            blend: 0.75,
          );
        }
        return null;
      }
      final blend = (prev.blend - (simDt > 0 ? simDt / 0.16 : 1.0))
          .clamp(0.0, 1.0)
          .toDouble();
      if (blend <= 0.001) {
        _actionPoses.remove(rp.playerId);
        return null;
      }
      prev.blend = blend;
      return (
        pose: Pitch3DPose.run,
        phase: 0.0,
        previousPose: prev.pose,
        previousPhase: prev.phase,
        blend: blend,
      );
    }
    final pose = switch (kind) {
      'pass' => Pitch3DPose.pass,
      'longPass' => Pitch3DPose.longPass,
      'cross' => Pitch3DPose.cross,
      'shot' || 'clear' => Pitch3DPose.kick,
      'kickoff' || 'cornerKick' || 'freeKick' => Pitch3DPose.kick,
      'tackle' => Pitch3DPose.tackle,
      'slide' => Pitch3DPose.slide,
      'save' => Pitch3DPose.dive,
      'punch' => Pitch3DPose.gkPunch,
      'gkPunch' => Pitch3DPose.gkPunch,
      'gkDiveLow' => Pitch3DPose.gkDiveLow,
      'gkDiveHigh' => Pitch3DPose.gkDiveHigh,
      'gkSet' => Pitch3DPose.gkSet,
      'catch' => Pitch3DPose.catchBall,
      'throwIn' => Pitch3DPose.throwIn,
      'header' => Pitch3DPose.header,
      'jumpHeader' || 'wallJump' => Pitch3DPose.jumpHeader,
      'firstTouch' => Pitch3DPose.firstTouch,
      'chestControl' => Pitch3DPose.chestControl,
      'volley' => Pitch3DPose.volley,
      'jockey' => Pitch3DPose.jockey,
      'backpedal' => Pitch3DPose.backpedal,
      'sprint' => Pitch3DPose.sprint,
      'foul' => Pitch3DPose.foul,
      'penaltyFoul' => Pitch3DPose.fall,
      'penaltyKick' => Pitch3DPose.kick,
      'card' => Pitch3DPose.card,
      'injury' => Pitch3DPose.injured,
      'celebrate' => Pitch3DPose.celebrate,
      'dejected' => Pitch3DPose.dejected,
      'ready' => Pitch3DPose.ready,
      'call' => Pitch3DPose.call,
      'applause' => Pitch3DPose.applause,
      'handsOnKnees' => Pitch3DPose.handsOnKnees,
      'point' => Pitch3DPose.point,
      _ => Pitch3DPose.run,
    };
    if (pose == Pitch3DPose.run) {
      // Standalone set-piece intents (kickoff/corner/freeKick/penalty) rely on
      // the flight/kick poses and should not override the run cycle.
      return null;
    }
    final progress = _posePhaseForAction(
      rp.actionProgress.clamp(0.0, 1.0).toDouble(),
      rp.actionContactFraction,
      pose,
    );
    final prev = _actionPoses[rp.playerId];
    if (prev == null || prev.action != kind) {
      final sample = _ActionPoseSample(
        action: kind,
        pose: pose,
        phase: progress,
        blend: 0.0,
      );
      if (prev != null) sample.fromPose = prev.pose;
      _actionPoses[rp.playerId] = sample;
      return (
        pose: pose,
        phase: progress,
        previousPose: sample.fromPose,
        previousPhase: 0.0,
        blend: 0.0,
      );
    }
    prev.pose = pose;
    prev.phase = progress;
    prev.blend = simDt > 0
        ? (prev.blend + simDt / 0.12).clamp(0.0, 1.0).toDouble()
        : 1.0;
    return (
      pose: pose,
      phase: progress,
      previousPose: prev.fromPose,
      previousPhase: prev.fromPhase,
      blend: prev.blend,
    );
  }

  double _celebrateBlendFor(String id, bool active, double dt) {
    var value = _celebrateBlend[id] ?? 0.0;
    if (active) {
      value = dt > 0.001
          ? value + (1.0 - value) * math.min(1.0, dt * 14.0)
          : 1.0;
      _celebrateBlend[id] = value;
    } else if (value > 0.001) {
      value = dt > 0.001 ? value * math.max(0.0, 1.0 - dt * 8.0) : 0.0;
      if (value > 0.001) {
        _celebrateBlend[id] = value;
      } else {
        _celebrateBlend.remove(id);
        value = 0.0;
      }
    }
    return value;
  }

  /// Stateful, speed-limited movement for the referee and assistant referee.
  /// They jog towards their target instead of teleporting with the ball, so
  /// long passes and set pieces look realistic instead of superhuman.
  (Pitch3DPlayer, Pitch3DPlayer) _buildOfficials(
    double ballX,
    double ballY,
    double dt, {
    RenderPenalty? penalty,
    RenderSetPiece? setPiece,
  }) {
    final penaltyActive = penalty != null && !penalty.isShootout;
    final setPieceActive = setPiece != null && !penaltyActive;
    final rawRef = penaltyActive
        ? (
            penalty.spotX - penalty.attackDirection * 3.4,
            penalty.spotY + 3.0,
          )
        : setPieceActive
        ? (
            setPiece.spotX - setPiece.attackDirection * 3.2,
            setPiece.spotY + (setPiece.spotY <= 34.0 ? 3.0 : -3.0),
          )
        : refereePositionForBall(ballX, ballY);
    final refTargetX = rawRef.$1.clamp(3.0, 102.0).toDouble();
    final refTargetY = rawRef.$2.clamp(4.0, 64.0).toDouble();
    final rawLines = penaltyActive
        ? (penalty.spotX.clamp(5.0, 100.0).toDouble(), 70.5)
        : setPieceActive
        ? (setPiece.spotX.clamp(5.0, 100.0).toDouble(), 70.5)
        : linesmanPositionForBall(ballX, ballY);
    final linesTargetX = rawLines.$1.clamp(4.0, 101.0).toDouble();
    final linesTargetY = rawLines.$2;

    final ballJump = math.sqrt(
      math.pow(ballX - _lastOfficialBallX, 2) +
          math.pow(ballY - _lastOfficialBallY, 2),
    );
    final snap = !_officialsReady || ballJump > 15.0;
    if (snap) {
      _refX = refTargetX;
      _refY = refTargetY;
      _refVx = 0;
      _refVy = 0;
      _linesX = linesTargetX;
      _linesY = linesTargetY;
      _linesVx = 0;
      _linesVy = 0;
      _officialsReady = true;
    } else if (dt > 0) {
      final refDist = math.sqrt(
        math.pow(refTargetX - _refX, 2) + math.pow(refTargetY - _refY, 2),
      );
      final refSpeed = penaltyActive || setPieceActive
          ? 5.6
          : (refDist > 8 ? 5.2 : 4.4);
      final ref = stepOfficialMotion(
        x: _refX,
        y: _refY,
        vx: _refVx,
        vy: _refVy,
        targetX: refTargetX,
        targetY: refTargetY,
        dt: dt,
        maxSpeed: refSpeed,
      );
      _refX = ref.x;
      _refY = ref.y;
      _refVx = ref.vx;
      _refVy = ref.vy;
      final lineDist = math.sqrt(
        math.pow(linesTargetX - _linesX, 2) +
            math.pow(linesTargetY - _linesY, 2),
      );
      final lineSpeed = lineDist > 8 ? 5.8 : 4.8;
      final lines = stepOfficialMotion(
        x: _linesX,
        y: _linesY,
        vx: _linesVx,
        vy: _linesVy,
        targetX: linesTargetX,
        targetY: linesTargetY,
        dt: dt,
        maxSpeed: lineSpeed,
      );
      _linesX = lines.x;
      _linesY = lines.y;
      _linesVx = lines.vx;
      _linesVy = lines.vy;
    }
    _lastOfficialBallX = ballX;
    _lastOfficialBallY = ballY;

    Pitch3DPlayer animate({
      required String id,
      required double x,
      required double y,
      required double vx,
      required double vy,
      required double fallbackFacing,
      required Color shirt,
      required Color shorts,
      required Color trim,
      Pitch3DPose pose = Pitch3DPose.run,
    }) {
      final prev = _officialAnims[id];
      var stride = prev?.stride ?? 0.0;
      if (prev != null && dt > 0.001) {
        final dx = x - prev.x;
        final dy = y - prev.y;
        final dist = math.sqrt(dx * dx + dy * dy);
        if (dist < 14.0) {
          final actualSpeed = dist / dt;
          stride = prev.stride + runStrideIncrement(dist, actualSpeed);
        }
      }
      final speed = math.sqrt(vx * vx + vy * vy);
      var facing = speed > 0.25
          ? math.atan2(vy, vx).toDouble()
          : fallbackFacing;
      if (prev != null && speed <= 0.25) {
        facing = prev.facing;
      }
      _officialAnims[id] = _PlayerAnim(x, y, stride, facing);
      return Pitch3DPlayer(
        id: id,
        name: '',
        slot: '',
        isHome: true,
        x: x,
        y: y,
        vx: vx,
        vy: vy,
        facing: facing,
        stride: stride,
        shirtColor: shirt,
        shortsColor: shorts,
        trimColor: trim,
        appearanceSeed: 0,
        pose: pose,
        posePhase: 0.5,
        previousPose: Pitch3DPose.run,
        previousPosePhase: 0.0,
        poseBlend: 0.65,
      );
    }

    final refDistToTarget = math.sqrt(
      math.pow(refTargetX - _refX, 2) + math.pow(refTargetY - _refY, 2),
    );
    final refereePointing = setPieceActive && setPiece.phase != 'kick';
    final refereeAwarding = penaltyActive &&
        (refDistToTarget < 2.2 ||
            penalty.phase == 'setup' ||
            penalty.phase == 'runUp' ||
            penalty.phase == 'kick');
    final refereeFacing = penaltyActive
        ? math.atan2(penalty.spotY - _refY, penalty.spotX - _refX).toDouble()
        : setPieceActive
        ? math.atan2(
            setPiece.spotY - _refY,
            setPiece.spotX - _refX,
          ).toDouble()
        : math.atan2(ballY - _refY, ballX - _refX).toDouble();
    final referee = animate(
      id: '__referee',
      x: _refX,
      y: _refY,
      vx: _refVx,
      vy: _refVy,
      fallbackFacing: refereeFacing,
      shirt: const Color(0xFF23262B),
      shorts: const Color(0xFF15171A),
      trim: const Color(0xFFE6C84A),
      pose: refereeAwarding
          ? Pitch3DPose.card
          : (refereePointing ? Pitch3DPose.point : Pitch3DPose.run),
    );
    final linesman = animate(
      id: '__linesman',
      x: _linesX,
      y: _linesY,
      vx: _linesVx,
      vy: _linesVy,
      fallbackFacing: ballX >= _linesX ? 0.0 : math.pi,
      shirt: const Color(0xFFF2D13A),
      shorts: const Color(0xFF17191C),
      trim: const Color(0xFF1B1D20),
    );
    return (referee, linesman);
  }

  /// Builds the camera for the current viewport: wide panels get full-pitch
  /// broadcast framing, phone panels get a zoomed camera that follows the ball
  /// across the pitch as well.
  Pitch3DCamera _resolveCamera(
    double realDt,
    Size size,
    Pitch3DFrame frame,
    double speedScale,
  ) {
    final ball = frame.ball;
    final ballY = ball.y;
    final ballX = ball.x;
    final ballVy = ball.vy;
    Pitch3DPlayer? focus;
    final focusId = widget.focusPlayerId;
    if (focusId != null) {
      for (final p in frame.players) {
        if (p.id == focusId) {
          focus = p;
          break;
        }
      }
    }
    final followY = focus == null ? ballY : ballY * 0.35 + focus.y * 0.65;
    final reduceMotion = MatchViewSettingsController.instance.reduceMotion;
    var mode = widget.cameraMode;
    var directorGoal = false;
    if (mode == Pitch3DCameraMode.auto && !reduceMotion) {
      if (_goalZoom > 0.35) {
        directorGoal = true;
        mode = Pitch3DCameraMode.behindGoal;
        _behindGoalSide = ballX > 52.5 ? 1 : 0;
      } else if (frame.penaltyActive) {
        directorGoal = true;
        mode = Pitch3DCameraMode.behindGoal;
        _behindGoalSide = frame.penaltyGoalX > 52.5 ? 1 : 0;
      } else if (frame.setPiecePhase.isNotEmpty &&
          frame.setPiecePhase != 'kick' &&
          (frame.setPieceType == 'corner' ||
              frame.setPieceType == 'freeKick')) {
        // Tactical high angle while the wall/box forms, back to broadcast on
        // the kick itself.
        mode = Pitch3DCameraMode.tactical;
      }
    }
    if (mode != _directorMode) {
      _modeFromCamera = _lastCamera;
      _modeBlend = 0.0;
      _directorMode = mode;
      _cameraX = _lastCamera.targetX.clamp(
        Pitch3DCamera.minTargetX,
        Pitch3DCamera.maxTargetX,
      );
      _cameraY = _lastCamera.targetY.clamp(14.0, 54.0);
      _cameraReady = true;
      _cameraYReady = true;
      _framingState = CameraFramingState(
        targetX: _cameraX,
        targetY: _cameraY,
        multiplier: (_lastCamera.distanceScale /
                Pitch3DCamera.distanceScaleForWidth(
                  size.width,
                  viewportHeight: size.height,
                  mode: mode,
                ))
            .clamp(0.85, 1.6),
      );
    }
    final dt = realDt.clamp(0.0, 0.1).toDouble();
    final targetDanger = frame.dangerLevel.clamp(0.0, 1.0).toDouble();
    if (dt > 0) {
      _dangerBlend +=
          (targetDanger - _dangerBlend) *
          (1 - math.exp(-2.6 * dt * speedScale));
    }
    final baseFollow = Pitch3DCamera.followFactorForWidth(
      size.width,
      viewportHeight: size.height,
      mode: mode,
    );
    final zoomFollow = ((_userZoom - 1.0) / 0.75).clamp(0.0, 1.0).toDouble();
    final follow = math.max(baseFollow, zoomFollow);
    var targetX = _cameraX;
    var targetY = _cameraY;
    double scale;
    final dangerZoom = reduceMotion ? 0.03 : 0.10;
    final goalZoom = reduceMotion ? 0.05 : 0.18;

    if (mode == Pitch3DCameraMode.auto ||
        mode == Pitch3DCameraMode.follow) {
      final baseScale = (Pitch3DCamera.distanceScaleForWidth(
                size.width,
                viewportHeight: size.height,
                mode: mode,
              ) *
              (1.0 - dangerZoom * _dangerBlend - goalZoom * _goalZoom))
          .clamp(0.50, 1.0)
          .toDouble();
      final safeRect = CameraFramingSolver.safeRectFor(
        size,
        manualControls: widget.manualControls,
      );
      final input = CameraFramingInput(
        viewport: size,
        safeRect: safeRect,
        ball: Vec3(ball.x, ball.y, ball.z),
        ballVelocity: Vec3(ball.vx, ball.vy, ball.vz),
        focusFeet: focus == null
            ? null
            : Vec3(focus.x, focus.y, 0),
        focusHead: focus == null
            ? null
            : Vec3(focus.x, focus.y, 1.9),
        focusVelocity: focus == null
            ? const Vec3(0, 0, 0)
            : Vec3(focus.vx, focus.vy, 0),
        baseScale: baseScale,
        currentMultiplier: _framingState.multiplier,
        mode: mode,
        followFactor: follow,
        allowZoomIn: true,
        reduceMotion: reduceMotion,
        userZoom: _userZoom,
        setPieceActive: frame.setPiecePhase.isNotEmpty,
        penaltyActive: frame.penaltyActive,
        dangerous: frame.dangerLevel > 0.35 || _dangerBlend > 0.45,
        longFlight:
            frame.ball.flightKind == 'longPass' ||
            frame.ball.flightKind == 'shot' ||
            frame.ball.flightKind == 'parry',
        dt: dt * speedScale,
        snapCenter: !_cameraReady || !_cameraYReady,
      );
      final currentState = _framingState.copyWith(
        targetX: _cameraReady ? _cameraX : _framingState.targetX,
        targetY: _cameraYReady ? _cameraY : _framingState.targetY,
      );
      final result = CameraFramingSolver.step(input, currentState);
      _framingState = CameraFramingState(
        targetX: result.targetX,
        targetY: result.targetY,
        multiplier: result.multiplier,
        zoomInHold: result.zoomInHold,
      );
      targetX = result.targetX;
      targetY = result.targetY;
      _cameraX = targetX;
      _cameraY = targetY;
      _cameraReady = true;
      _cameraYReady = true;
      scale = (baseScale * result.multiplier).clamp(0.50, 1.0).toDouble();
    } else if (mode == Pitch3DCameraMode.wide) {
      final desiredX = Pitch3DCamera.desiredTargetX(
        ballX: ball.x,
        ballVx: _ballVx,
        leadSeconds: _leadSeconds(),
      );
      if (!_cameraReady) {
        _cameraX = desiredX;
        _cameraReady = true;
      } else if (dt > 0) {
        _cameraX = Pitch3DCamera.smoothTargetFast(
          _cameraX,
          desiredX,
          dt * speedScale,
        );
      }
      targetX = _cameraX;
      targetY = Pitch3DCamera.halfwayY;
      _cameraY = targetY;
      _cameraYReady = true;
      scale = 1.0;
    } else {
      // Tactical / behind-goal cinematic modes (and tactical set-piece shots).
      final desiredX = focus == null
          ? Pitch3DCamera.desiredTargetX(
              ballX: ball.x,
              ballVx: _ballVx,
              leadSeconds: _leadSeconds(),
            )
          : frame.ball.x * 0.35 + focus.x * 0.65;
      if (!_cameraReady) {
        _cameraX = desiredX;
        _cameraReady = true;
      } else if (dt > 0) {
        _cameraX = Pitch3DCamera.smoothTargetFast(
          _cameraX,
          desiredX,
          dt * speedScale,
        );
      }
      final desiredY = Pitch3DCamera.desiredTargetY(
        viewportWidth: size.width,
        ballY: followY,
        ballVy: ballVy,
        mode: mode,
        followOverride: follow,
      );
      if (!_cameraYReady || follow <= 0.0001) {
        _cameraY = desiredY;
        _cameraYReady = follow > 0.0001;
      } else if (dt > 0) {
        _cameraY = Pitch3DCamera.smoothTargetFast(
          _cameraY,
          desiredY,
          dt * speedScale * (reduceMotion ? 1.6 : 1.0),
        );
      }
      targetX = _cameraX;
      targetY = _cameraY;
      scale = Pitch3DCamera.distanceScaleForWidth(
        size.width,
        viewportHeight: size.height,
        mode: mode,
      );
      if (mode == Pitch3DCameraMode.tactical) {
        scale = (scale *
                (1.0 - dangerZoom * _dangerBlend - goalZoom * _goalZoom))
            .clamp(0.40, 1.0)
            .toDouble();
      }
    }
    if (mode == Pitch3DCameraMode.behindGoal) {
      if (!directorGoal) {
        if (ballX > 58) {
          _behindGoalSide = 1;
        } else if (ballX < 47) {
          _behindGoalSide = 0;
        }
      }
      targetX = targetX.clamp(26.0, 79.0).toDouble();
      targetY = _cameraY;
    }
    final shakeT = _goalShakeTotal <= 0
        ? 0.0
        : (_goalShakeRemaining / _goalShakeTotal).clamp(0.0, 1.0).toDouble();
    final shakeAmp = reduceMotion || _lowEffects
        ? 0.0
        : shakeT * math.min(4.5, size.height * 0.012);
    final baseZoom = mode == Pitch3DCameraMode.behindGoal
        ? 1.45 + 0.35 * _dangerBlend
        : 1.0 + 0.06 * _goalZoom;
    final zoom = baseZoom * _userZoom;
    final lookHeight = Pitch3DCamera.targetHeight +
        ball.z.clamp(0.0, 5.0).toDouble() *
            (reduceMotion ? 0.05 : 0.10) *
            follow +
        (mode == Pitch3DCameraMode.behindGoal ? 0.4 : 0.0);
    final rawCamera = Pitch3DCamera.forViewport(
      viewportWidth: size.width,
      viewportHeight: size.height,
      targetX: targetX,
      targetY: targetY,
      mode: mode,
      distanceScaleOverride: scale,
      shakeX: math.sin(_fxTime * 57.0) * shakeAmp,
      shakeY: math.cos(_fxTime * 43.0) * shakeAmp * 0.7,
      goalSide: mode == Pitch3DCameraMode.behindGoal ? _behindGoalSide : 0,
      zoom: zoom,
      cameraHeight: lookHeight,
    );
    Pitch3DCamera normalCamera = rawCamera;
    if (_modeBlend < 1.0) {
      final from = _modeFromCamera ?? rawCamera;
      _modeBlend = (_modeBlend + (dt > 0 ? dt / 0.45 : 1.0))
          .clamp(0.0, 1.0)
          .toDouble();
      if (_modeBlend < 1.0) {
        final t = _modeBlend * _modeBlend * (3.0 - 2.0 * _modeBlend);
        normalCamera = Pitch3DCamera.blend(from, rawCamera, t);
      } else {
        _modeFromCamera = null;
      }
    }
    return _applyAimCamera(
      normalCamera: normalCamera,
      frame: frame,
      size: size,
      focus: focus,
      dt: dt,
      reduceMotion: reduceMotion,
    );
  }

  /// Blends a player-focused camera behind the shooter while the manual shot
  /// aim is active, then returns smoothly to the normal match camera.
  Pitch3DCamera _applyAimCamera({
    required Pitch3DCamera normalCamera,
    required Pitch3DFrame frame,
    required Size size,
    required Pitch3DPlayer? focus,
    required double dt,
    required bool reduceMotion,
  }) {
    final aim = frame.shotAim;
    Pitch3DPlayer? shooter = focus;
    if (aim != null && shooter == null && frame.ownerId != null) {
      for (final p in frame.players) {
        if (p.id == frame.ownerId) {
          shooter = p;
          break;
        }
      }
    }
    final duration = reduceMotion ? 0.12 : 0.28;
    if (aim != null && shooter != null) {
      _aimReleasing = false;
      _aimRelease = 0.0;
      _aimReleaseFromCamera = null;
      if (!_aimEngaged) {
        _aimEngaged = true;
        _aimFromCamera = _lastCamera;
        _aimMix = 0.0;
      }
      _aimMix = (_aimMix + (dt > 0 ? dt / duration : 0.0))
          .clamp(0.0, 1.0)
          .toDouble();
      final homeDir = frame.homeAttackDirection >= 0 ? 1.0 : -1.0;
      final attackDir = shooter.isHome ? homeDir : -homeDir;
      final aimCamera = Pitch3DCamera.forManualAim(
        playerX: shooter.x,
        playerY: shooter.y,
        attackDirection: attackDir,
        aimTargetY: aim.targetY,
        zoom: _userZoom,
        shakeX: normalCamera.shakeX,
        shakeY: normalCamera.shakeY,
      );
      if (_aimMix >= 1.0 || _aimFromCamera == null) return aimCamera;
      final t = _aimMix * _aimMix * (3.0 - 2.0 * _aimMix);
      return Pitch3DCamera.blend(_aimFromCamera!, aimCamera, t);
    }
    if (_aimEngaged) {
      _aimEngaged = false;
      _aimFromCamera = null;
      _aimMix = 0.0;
      _aimReleasing = true;
      _aimRelease = 0.0;
      _aimReleaseFromCamera = _lastCamera;
    }
    if (!_aimReleasing || _aimReleaseFromCamera == null) {
      return normalCamera;
    }
    _aimRelease = (_aimRelease + (dt > 0 ? dt / duration : 0.0))
        .clamp(0.0, 1.0)
        .toDouble();
    if (_aimRelease >= 1.0) {
      _aimReleasing = false;
      _aimReleaseFromCamera = null;
      return normalCamera;
    }
    final t = _aimRelease * _aimRelease * (3.0 - 2.0 * _aimRelease);
    return Pitch3DCamera.blend(_aimReleaseFromCamera!, normalCamera, t);
  }

  /// Shorter look-ahead when zoomed in, so the ball stays comfortably in view.
  double _leadSeconds() {
    if (MatchViewSettingsController.instance.reduceMotion) return 0.0;
    final follow = Pitch3DCamera.followFactorForWidth(
      _lastViewportWidth,
      viewportHeight: _lastViewportHeight,
      mode: widget.cameraMode,
    );
    return Pitch3DCamera.leadSeconds * (1.0 - 0.3 * follow);
  }

  _KitPalette _kitPalette() {
    final key =
        '${widget.homeClub.colors.primary}|${widget.homeClub.colors.secondary}|'
        '${widget.awayClub.colors.primary}|${widget.awayClub.colors.secondary}';
    final cached = _paletteCache;
    if (cached != null && _paletteCacheKey == key) return cached;
    final homePrimary = colorFromHex(widget.homeClub.colors.primary);
    final homeSecondary = colorFromHex(widget.homeClub.colors.secondary);
    final awayRaw = colorFromHex(widget.awayClub.colors.primary);
    final awaySecondaryRaw = colorFromHex(widget.awayClub.colors.secondary);
    final awayPrimary = _distinctColor(homePrimary, awayRaw, awaySecondaryRaw);
    final gkHome = _goalkeeperColor(
      const [
        Color(0xFFF2A900),
        Color(0xFF17A9A0),
        Color(0xFFE4574C),
        Color(0xFF8E5BD9),
      ],
      [homePrimary, awayPrimary, const Color(0xFF23262B)],
    );
    final gkAway = _goalkeeperColor(
      const [
        Color(0xFF6EE07A),
        Color(0xFF25B6E8),
        Color(0xFFFF7F50),
        Color(0xFFD9C23A),
      ],
      [homePrimary, awayPrimary, gkHome, const Color(0xFF23262B)],
    );
    final palette = _KitPalette(
      homePrimary: homePrimary,
      awayPrimary: awayPrimary,
      homeSecondaryRaw: homeSecondary,
      awaySecondaryRaw: awaySecondaryRaw,
      homeTrim: _readableTrim(homePrimary, homeSecondary),
      awayTrim: _readableTrim(awayPrimary, awaySecondaryRaw),
      homeShorts: _shortsColor(homePrimary, homePrimary, homeSecondary),
      awayShorts: _shortsColor(homePrimary, awayPrimary, awaySecondaryRaw),
      gkHome: gkHome,
      gkAway: gkAway,
    );
    _paletteCache = palette;
    _paletteCacheKey = key;
    return palette;
  }

  Pitch3DTacticalData? _buildTactical(Pitch3DFrame frame, String selectedId) {
    Pitch3DPlayer? byId(String? id) {
      if (id == null) return null;
      for (final p in frame.players) {
        if (p.id == id) return p;
      }
      return null;
    }

    final selected = byId(selectedId);
    if (selected == null) return null;
    final owner = byId(frame.ownerId);
    final focus = owner ?? selected;
    final lines = <Pitch3DTacticalLine>[];
    if (owner != null) {
      final knownTarget = byId(frame.passTargetId);
      if (knownTarget != null && knownTarget.id != owner.id) {
        lines.add(
          Pitch3DTacticalLine(
            fromId: owner.id,
            toId: knownTarget.id,
            risk: _passRisk(frame, owner, knownTarget),
          ),
        );
      }
      if (owner.id == selected.id) {
        final userIsHome = widget.controller.userClub.id == widget.homeClub.id;
        final attackDir = owner.isHome == userIsHome ? 1.0 : -1.0;
        final mates = frame.players
            .where((p) => p.isHome == owner.isHome && p.id != owner.id)
            .toList();
        double score(Pitch3DPlayer p) {
          final dx = p.x - owner.x;
          final dy = p.y - owner.y;
          final dist = math.sqrt(dx * dx + dy * dy);
          return dist - dx * attackDir * 0.55;
        }

        mates.sort((a, b) => score(a).compareTo(score(b)));
        var added = 0;
        for (final mate in mates) {
          final dx = mate.x - owner.x;
          final dy = mate.y - owner.y;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < 3.5 || dist > 36.0) continue;
          if (lines.any((l) => l.toId == mate.id)) continue;
          lines.add(
            Pitch3DTacticalLine(
              fromId: owner.id,
              toId: mate.id,
              risk: _passRisk(frame, owner, mate),
            ),
          );
          added++;
          if (added >= 3) break;
        }
      }
    }

    double? offsideX;
    final opponents = frame.players
        .where((p) => p.isHome != focus.isHome)
        .toList()
      ..sort((a, b) => a.x.compareTo(b.x));
    if (opponents.length >= 2) {
      final userIsHome = widget.controller.userClub.id == widget.homeClub.id;
      final focusIsUser = focus.isHome == userIsHome;
      final raw = focusIsUser
          ? opponents[opponents.length - 2].x
          : opponents[1].x;
      offsideX = raw.clamp(0.0, 105.0).toDouble();
    }

    final speed = math.sqrt(selected.vx * selected.vx + selected.vy * selected.vy);
    final intentX = speed > 0.4
        ? (selected.x + selected.vx * 1.1).clamp(0.0, 105.0).toDouble()
        : (selected.x + math.cos(selected.facing) * 4.5)
              .clamp(0.0, 105.0)
              .toDouble();
    final intentY = speed > 0.4
        ? (selected.y + selected.vy * 1.1).clamp(0.0, 68.0).toDouble()
        : (selected.y + math.sin(selected.facing) * 4.5)
              .clamp(0.0, 68.0)
              .toDouble();
    final pressRadius = 3.2 +
        (selected.intent == 'pressBall'
            ? 1.7
            : (selected.intent == 'manMark' ? 0.9 : 0.0));
    return Pitch3DTacticalData(
      passLines: lines,
      offsideX: offsideX,
      pressX: frame.ball.x,
      pressY: frame.ball.y,
      pressRadius: pressRadius,
      intentFromId: selected.id,
      intentX: intentX,
      intentY: intentY,
      heat: _heatFor(widget.controller),
    );
  }

  double _passRisk(Pitch3DFrame frame, Pitch3DPlayer from, Pitch3DPlayer to) {
    var closest = double.infinity;
    for (final p in frame.players) {
      if (p.isHome == from.isHome) continue;
      final d = _distanceToSegment(p.x, p.y, from.x, from.y, to.x, to.y);
      if (d < closest) closest = d;
    }
    if (!closest.isFinite) return 0.0;
    return (1.0 - closest / 6.0).clamp(0.0, 1.0).toDouble();
  }

  void _accumulateHeatTrack(ReplayRenderTrack? track) {
    if (track == null || track.sampleCount == 0 || track.roster.isEmpty) {
      return;
    }
    final r = track.roster.length;
    const stride = ReplayRenderTrack.playerStride;
    for (var s = 0; s < track.sampleCount; s += 2) {
      final base = s * r * stride;
      for (var i = 0; i < r; i++) {
        final off = base + i * stride;
        if (track.playerData[off + 4] < 0.5) continue;
        final x = track.playerData[off].clamp(0.0, 105.0);
        final y = track.playerData[off + 1].clamp(0.0, 68.0);
        final cx = (x / 105.0 * 8).floor().clamp(0, 7);
        final cy = (y / 68.0 * 6).floor().clamp(0, 5);
        final value = ++_heatAccum[cy * 8 + cx];
        if (value > _heatMax) _heatMax = value;
      }
    }
  }

  void _resetHeatAccum() {
    _heatAccum.fillRange(0, _heatAccum.length, 0.0);
    _heatMax = 0.0;
    _heatProcessedTracks = 0;
    _heatCache = null;
  }

  List<double> _heatFor(MatchPlayback controller) {
    if (controller is MatchFlowController) {
      final total = controller.replayRenderTrackCount;
      if (_heatKey != null && !_heatKey!.startsWith('live-')) {
        _resetHeatAccum();
      }
      if (total < _heatProcessedTracks) {
        _resetHeatAccum();
      }
      if (total != _heatProcessedTracks || _heatCache == null) {
        for (var i = _heatProcessedTracks; i < total; i++) {
          _accumulateHeatTrack(controller.replayRenderTrackAt(i));
        }
        _heatProcessedTracks = total;
        final heat = List<double>.filled(48, 0.0);
        if (_heatMax > 0) {
          for (var i = 0; i < heat.length; i++) {
            heat[i] = _heatAccum[i] / _heatMax;
          }
        }
        _heatCache = heat;
        _heatKey = 'live-$total';
      }
      return _heatCache!;
    }
    final key =
        'replay-${controller is MatchReplayController ? controller.frames.length : 0}';
    final cached = _heatCache;
    if (cached != null && _heatKey == key) return cached;
    _resetHeatAccum();
    if (controller is MatchReplayController) {
      for (final f in controller.frames) {
        _accumulateHeatTrack(f.renderTrack);
      }
    }
    final heat = List<double>.filled(48, 0.0);
    if (_heatMax > 0) {
      for (var i = 0; i < heat.length; i++) {
        heat[i] = _heatAccum[i] / _heatMax;
      }
    }
    _heatCache = heat;
    _heatKey = key;
    return heat;
  }

  // ---------------------------------------------------------------------------
  // Event/action effects
  // ---------------------------------------------------------------------------

  Pitch3DFlashType get _activeFlashType =>
      _flashRemaining > 0 ? _flashType : Pitch3DFlashType.none;

  double get _flashIntensity => _flashRemaining <= 0
      ? 0
      : (_flashRemaining / _flashTotal).clamp(0.0, 1.0).toDouble();

  double get _flashPhase => (_flashRemaining <= 0 || _flashTotal <= 0)
      ? 0
      : (1.0 - _flashRemaining / _flashTotal).clamp(0.0, 1.0).toDouble();

  ({
    Pitch3DPose pose,
    double phase,
    Pitch3DPose previousPose,
    double previousPhase,
    double blend,
  })
  _poseFor(String playerId, bool isHome) {
    if (widget.controller is MatchReplayController) {
      if (_replayCelebrateActive && _replayCelebrateIsHome == isHome) {
        return (
          pose: Pitch3DPose.celebrate,
          phase: _replayCelebratePhase,
          previousPose: Pitch3DPose.run,
          previousPhase: 0.0,
          blend: 0.65,
        );
      }
    } else if (_celebrateRemaining > 0 && _celebrateIsHome == isHome) {
      final elapsed = _celebrateTotal - _celebrateRemaining;
      return (
        pose: Pitch3DPose.celebrate,
        phase: (elapsed * 1.6) % 1.0,
        previousPose: Pitch3DPose.run,
        previousPhase: 0.0,
        blend: (elapsed / 0.16).clamp(0.0, 1.0).toDouble(),
      );
    }
    final active = _poses[playerId];
    if (active != null) {
      final phase = (active.elapsed / active.total).clamp(0.0, 1.0).toDouble();
      final blend = (active.blendElapsed / active.blendTotal)
          .clamp(0.0, 1.0)
          .toDouble();
      return (
        pose: active.pose,
        phase: phase,
        previousPose: active.fromPose,
        previousPhase: active.fromPhase,
        blend: blend,
      );
    }
    return (
      pose: Pitch3DPose.run,
      phase: 0.0,
      previousPose: Pitch3DPose.run,
      previousPhase: 0.0,
      blend: 1.0,
    );
  }

  void _setPose(
    String playerId,
    Pitch3DPose pose,
    double duration, {
    double startPhase = 0.0,
  }) {
    final previous = _poses[playerId];
    final fromPose = previous?.pose ?? Pitch3DPose.run;
    final fromPhase = previous == null
        ? 0.0
        : (previous.elapsed / previous.total).clamp(0.0, 1.0).toDouble();
    _poses[playerId] = _PoseState(
      pose: pose,
      duration: duration,
      fromPose: fromPose,
      fromPhase: fromPhase,
      startPhase: startPhase,
    );
  }

  void _spawnDust(
    double x,
    double y, {
    int count = 5,
    Color color = const Color(0xFFD8D2B8),
    double lift = 1.4,
  }) {
    if (_particles.length >= 96) return;
    for (var i = 0; i < count; i++) {
      final angle = (i * 2.399 + x * 0.37 + y * 0.11) % 6.283185;
      final speed = 0.55 + ((i * 37) % 13) / 13.0 * 1.35;
      _particles.add(
        _ParticleState(
          x: x + math.cos(angle) * 0.18,
          y: y + math.sin(angle) * 0.18,
          z: 0.08,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed,
          vz: lift * (0.35 + ((i * 17) % 7) / 7.0),
          life: 0.32 + ((i * 29) % 9) / 9.0 * 0.26,
          size: 0.20 + ((i * 11) % 5) / 5.0 * 0.22,
          color: color,
        ),
      );
    }
  }

  void _advanceParticles(double dt) {
    if (dt <= 0 || _particles.isEmpty) return;
    for (final p in _particles) {
      p.age += dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.z = math.max(0.0, p.z + p.vz * dt);
      p.vz -= 5.5 * dt;
      p.vx *= 0.94;
      p.vy *= 0.94;
    }
    _particles.removeWhere((p) => p.age >= p.life);
  }

  List<Vec3> _trailFrame() =>
      _trail.isEmpty ? const <Vec3>[] : List<Vec3>.unmodifiable(_trail);

  List<Pitch3DParticle> _frameParticles() => _particles.isEmpty
      ? const <Pitch3DParticle>[]
      : [
          for (final p in _particles)
            Pitch3DParticle(
              x: p.x,
              y: p.y,
              z: p.z,
              vx: p.vx,
              vy: p.vy,
              vz: p.vz,
              age: p.age,
              life: p.life,
              size: p.size,
              color: p.color,
            ),
        ];

  void _triggerFlash(Pitch3DFlashType type, double duration) {
    _flashType = type;
    _flashRemaining = duration;
    _flashTotal = duration;
  }

  void _advanceEffects({
    required double realDt,
    required double simDt,
    MatchRenderFrame? render,
  }) {
    if (realDt <= 0 && simDt <= 0) return;
    _fxTime += simDt;
    _goalZoom = math.max(0.0, _goalZoom - simDt / 0.85);
    _goalShakeRemaining = math.max(0.0, _goalShakeRemaining - simDt);
    if (realDt > 0.001 && realDt < 0.5) {
      _fpsAccum += realDt;
      _fpsFrames++;
      if (_fpsFrames >= 30) {
        final avg = _fpsAccum / _fpsFrames;
        // Hysteresis: drop quality after two slow windows and recover only
        // after four consistently fast windows, so the tier never flaps.
        if (avg > 0.026) {
          _slowFpsWindows++;
          _fastFpsWindows = 0;
          if (_slowFpsWindows >= 2) _autoLow = true;
        } else if (avg < 0.019) {
          _fastFpsWindows++;
          _slowFpsWindows = 0;
          if (_fastFpsWindows >= 4) _autoLow = false;
        } else {
          _slowFpsWindows = 0;
          _fastFpsWindows = 0;
        }
        _fpsAccum = 0;
        _fpsFrames = 0;
      }
    }
    if (_poses.isNotEmpty && simDt > 0) {
      final expired = <String>[];
      _poses.forEach((id, pose) {
        pose.elapsed += simDt;
        pose.blendElapsed += simDt;
        if (pose.elapsed >= pose.total) expired.add(id);
      });
      for (final id in expired) {
        final old = _poses[id];
        if (old == null) continue;
        if (old.pose == Pitch3DPose.run) {
          _poses.remove(id);
        } else {
          _poses[id] = _PoseState(
            pose: Pitch3DPose.run,
            duration: 0.16,
            fromPose: old.pose,
            fromPhase: 1.0,
          );
        }
      }
    }
    _advanceParticles(simDt);
    if (realDt > 0 && _flashRemaining > 0) {
      _flashRemaining = math.max(0.0, _flashRemaining - realDt);
      if (_flashRemaining <= 0) _flashType = Pitch3DFlashType.none;
    }
    if (_celebrateRemaining > 0 && simDt > 0) {
      _celebrateRemaining = math.max(0.0, _celebrateRemaining - simDt);
    }

    if (render != null) {
      const kickIntents = <String>{
        'shoot',
        'clear',
        'cornerKick',
        'freeKick',
        'goalkeeperDistribute',
        'throwIn',
      };
      for (final rp in render.players) {
        final wantsKick =
            rp.action.isEmpty &&
            rp.playerId == render.ball.ownerId &&
            kickIntents.contains(rp.intent);
        if (wantsKick) {
          if (_kickWindupLatched.add(rp.playerId) &&
              !_poses.containsKey(rp.playerId)) {
            _setPose(
              rp.playerId,
              Pitch3DPose.kick,
              rp.intent == 'shoot' ? 0.5 : 0.42,
            );
          }
        } else {
          _kickWindupLatched.remove(rp.playerId);
        }
      }
      if (!render.ball.flightKind.isFlight && render.ball.ownerId == null) {
        _kickWindupLatched.clear();
      }
      final kind = render.ball.flightKind;
      final actorId = render.ball.actorId;
      final started =
          kind.isFlight &&
          actorId != null &&
          (kind != _prevFlightKind || actorId != _prevActorId);
      if (started) {
        final alreadyKicking =
            _poses[actorId]?.pose == Pitch3DPose.kick;
        var actorHasAction = false;
        for (final rp in render.players) {
          if (rp.playerId == actorId && rp.action.isNotEmpty) {
            actorHasAction = true;
            break;
          }
        }
        if (!alreadyKicking && !actorHasAction) {
          _setPose(
            actorId,
            kind == RenderBallFlight.pass ||
                    kind == RenderBallFlight.longPass
                ? Pitch3DPose.pass
                : Pitch3DPose.kick,
            kind == RenderBallFlight.shot ? 0.48 : 0.38,
            startPhase: 0.16,
          );
        }
        _spawnDust(
          render.ball.x,
          render.ball.y,
          count: kind == RenderBallFlight.shot ? 8 : 4,
          color: const Color(0xFF9FC49A),
        );
        if (widget.controller is! MatchReplayController) {
          unawaited(
            AudioService.instance.playSfxScaled(
              'click',
              kind == RenderBallFlight.shot ? 0.55 : 0.22,
            ),
          );
        }
      }
      _prevFlightKind = kind;
      _prevActorId = kind.isFlight ? actorId : null;

      for (final rp in render.players) {
        if (rp.intent == 'tackleWin') {
          if (_tackleLatched.add(rp.playerId)) {
            if (rp.action.isEmpty) {
              _setPose(rp.playerId, Pitch3DPose.tackle, 0.42);
            }
            _spawnDust(
              rp.x,
              rp.y,
              count: 8,
              color: const Color(0xFF87B77F),
              lift: 1.0,
            );
          }
        } else {
          _tackleLatched.remove(rp.playerId);
        }
      }
    }
    _processFeed(render);
  }

  /// Derives flashes and goal celebrations for replay playback directly from
  /// replay progress and the chunk's event offsets, so scrubbing/seek always
  /// yields the same picture.
  void _syncReplayEffects() {
    final controller = widget.controller;
    if (controller is! MatchReplayController) return;
    _replayFlashType = Pitch3DFlashType.none;
    _replayFlashIntensity = 0;
    _replayFlashPhase = 0;
    _replayCelebrateActive = false;
    final frameIndex = controller.frameIndex;
    final progress = controller.progress;
    if (frameIndex != _lastReplayFrameIndex ||
        (progress - _lastReplayProgress).abs() > 0.2) {
      _poses.clear();
      _tackleLatched.clear();
      _kickWindupLatched.clear();
      _particles.clear();
      _celebrateBlend.clear();
      _actionPoses.clear();
      _officialAnims.clear();
      _officialsReady = false;
      _prevFlightKind = RenderBallFlight.none;
      _prevActorId = null;
    }
    _lastReplayFrameIndex = frameIndex;
    _lastReplayProgress = progress;
    final beat = controller.currentBeat;
    if (beat == null) return;

    var bestPriority = 0;
    for (final event in beat.events) {
      final delta = progress - event.offset;
      if (delta < 0) continue;
      var type = Pitch3DFlashType.none;
      var priority = 0;
      var window = 0.3;
      if (event.type == BeatEventType.goal) {
        type = Pitch3DFlashType.goal;
        priority = 6;
        window = 0.45;
      } else if (event.type == BeatEventType.redCard) {
        type = Pitch3DFlashType.redCard;
        priority = 5;
        window = 0.4;
      } else if (event.type == BeatEventType.yellowCard) {
        type = Pitch3DFlashType.yellowCard;
        priority = 4;
        window = 0.35;
      } else if (event.type == BeatEventType.save) {
        type = Pitch3DFlashType.save;
        priority = 3;
        window = 0.28;
      } else if (event.type == BeatEventType.block) {
        type = Pitch3DFlashType.block;
        priority = 3;
        window = 0.25;
      } else if (event.type == BeatEventType.foul) {
        type = Pitch3DFlashType.foul;
        priority = 1;
        window = 0.25;
      }
      if (type != Pitch3DFlashType.none && delta <= window) {
        if (priority > bestPriority) {
          bestPriority = priority;
          _replayFlashType = type;
          _replayFlashPhase = (delta / window).clamp(0.0, 1.0).toDouble();
          _replayFlashIntensity = (1.0 - _replayFlashPhase)
              .clamp(0.0, 1.0)
              .toDouble();
        }
      }
      if (event.type == BeatEventType.goal &&
          event.clubId != null &&
          delta <= 0.9) {
        _replayCelebrateActive = true;
        _replayCelebrateIsHome = event.clubId == widget.homeClub.id;
        _replayCelebratePhase = (delta * 3.0) % 1.0;
      }
    }
  }

  void _processFeed(MatchRenderFrame? render) {
    final controller = widget.controller;
    if (controller is! MatchFlowController) return;
    final count = controller.feedCount;
    if (count < _seenFeedCount) _seenFeedCount = 0;
    for (var i = _seenFeedCount; i < count; i++) {
      _handleFeedEvent(controller.feedAt(i), render);
    }
    _seenFeedCount = count;
  }

  void _handleFeedEvent(FeedEntry entry, MatchRenderFrame? render) {
    final event = entry.event;
    final clubId = event.clubId;
    if (event.type == BeatEventType.goal) {
      if (clubId == null) return;
      // Engine frames drive the celebration via the 'celebrate' intent, so the
      // presentation timer is only needed by the legacy beat fallback.
      if (render == null) {
        _celebrateIsHome = clubId == widget.homeClub.id;
        _celebrateRemaining = 3.2;
        _celebrateTotal = 3.2;
      }
      _goalZoom = 1.0;
      _goalShakeTotal = 0.65;
      _goalShakeRemaining = 0.65;
      _triggerFlash(Pitch3DFlashType.goal, 1.6);
      return;
    }
    if (event.type == BeatEventType.save) {
      _triggerFlash(Pitch3DFlashType.save, 0.7);
      if (render != null) {
        _spawnDust(render.ball.x, render.ball.y, count: 5, lift: 1.1);
      }
      if (render != null && clubId != null) {
        final defendingIsHome = clubId != widget.homeClub.id;
        for (final rp in render.players) {
          if (rp.slot == 'GK' && rp.isHome == defendingIsHome) {
            _setPose(rp.playerId, Pitch3DPose.dive, 0.55);
            break;
          }
        }
      }
      return;
    }
    if (event.type == BeatEventType.block) {
      _triggerFlash(Pitch3DFlashType.block, 0.55);
      if (render != null) {
        _spawnDust(
          render.ball.x,
          render.ball.y,
          count: 7,
          color: const Color(0xFF87B77F),
          lift: 1.0,
        );
      }
      if (render != null && clubId != null) {
        final defendingIsHome = clubId != widget.homeClub.id;
        RenderPlayer? nearest;
        var best = double.infinity;
        for (final rp in render.players) {
          if (rp.isHome != defendingIsHome || rp.slot == 'GK') continue;
          final dx = rp.x - render.ball.x;
          final dy = rp.y - render.ball.y;
          final d = dx * dx + dy * dy;
          if (d < best) {
            best = d;
            nearest = rp;
          }
        }
        if (nearest != null) {
          _setPose(nearest.playerId, Pitch3DPose.tackle, 0.45);
        }
      }
      return;
    }
    if (event.type == BeatEventType.woodwork) {
      _goalShakeTotal = 0.22;
      _goalShakeRemaining = 0.22;
      if (render != null) {
        _spawnDust(render.ball.x, render.ball.y, count: 5, lift: 0.6);
      }
      return;
    }
    if (event.type == BeatEventType.foul) {
      _triggerFlash(Pitch3DFlashType.foul, 0.5);
    } else if (event.type == BeatEventType.yellowCard) {
      _triggerFlash(Pitch3DFlashType.yellowCard, 1.1);
    } else if (event.type == BeatEventType.redCard) {
      _triggerFlash(Pitch3DFlashType.redCard, 1.3);
    }
  }

  void _handleTap(Offset local, Size size) {
    final frame = _lastFrame;
    if (frame == null) return;
    final proj = _lastCamera.projection(size.width, size.height);
    String? nearest;
    var best = double.infinity;
    for (final p in frame.players) {
      final ground = proj.project(Vec3(p.x, p.y, 0));
      if (ground == null) continue;
      final h = Pitch3DPainter.figureHeightPixels(
        ground.pixelsPerMeter,
        p.appearanceSeed,
        energy: p.energy,
      );
      final q = Offset(ground.x, ground.y - h * 0.5);
      final d = (q - local).distance;
      if (d < best) {
        best = d;
        nearest = p.id;
      }
    }
    if (nearest != null && best <= 30) {
      setState(() => _selectedId = _selectedId == nearest ? null : nearest);
    } else if (_selectedId != null) {
      setState(() => _selectedId = null);
    }
  }
}
