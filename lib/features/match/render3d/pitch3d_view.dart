import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/match_view_settings_controller.dart';
import '../../../app/theme.dart';
import '../match_flow_controller.dart';
import '../match_replay.dart';
import '../pitch_view.dart'
    show LivePitchPainter, LivePitchVisuals, MatchPlayerChip;
import 'match_3d_frame.dart';
import 'match_camera.dart';
import 'math3d.dart';
import 'pitch3d_painter.dart';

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

  @override
  State<Pitch3DView> createState() => _Pitch3DViewState();
}

class _Pitch3DViewState extends State<Pitch3DView> {
  String? _selectedId;
  double _cameraX = Pitch3DCamera.fieldLength / 2;
  bool _cameraReady = false;
  double _cameraY = Pitch3DCamera.halfwayY;
  bool _cameraYReady = false;
  double _frameDt = 0.016;
  double _lastViewportWidth = 0;
  double _ballVx = 0;
  Offset? _prevBall;
  final List<Vec3> _trail = <Vec3>[];
  final Map<String, _PlayerAnim> _anims = <String, _PlayerAnim>{};
  final Map<String, _PlayerAnim> _officialAnims = <String, _PlayerAnim>{};
  final Map<String, double> _celebrateBlend = <String, double>{};
  DateTime _lastFrameAt = DateTime.now();
  Pitch3DFrame? _lastFrame;
  Pitch3DCamera _lastCamera = const Pitch3DCamera(
    targetX: Pitch3DCamera.fieldLength / 2,
  );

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
  double _fpsAccum = 0;
  int _fpsFrames = 0;
  List<double>? _heatCache;
  String? _heatKey;
  String? _paletteCacheKey;
  _KitPalette? _paletteCache;

  bool get _lowEffects {
    final quality = MatchViewSettingsController.instance.effectQuality;
    return quality == MatchEffectQuality.low ||
        (quality == MatchEffectQuality.auto && _autoLow);
  }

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

  late final Pitch3DWeather _weather;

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
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: Listenable.merge([controller, controller.progressListenable]),
      builder: (context, _) {
        final beat = controller.currentBeat;
        final snapshot = controller.snapshot;
        final progress = controller.progress;
        final activeIds = <String>{
          ...snapshot.homePlayers.map((p) => p.playerId),
          ...snapshot.awayPlayers.map((p) => p.playerId),
        };
        if (_selectedId != null && !activeIds.contains(_selectedId)) {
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
        final render = controller is MatchFrameProvider
            ? (controller as MatchFrameProvider).renderFrame
            : null;
        final frame = render != null
            ? _buildFrameFromEngine(render)
            : _buildFrame(beat, snapshot, progress, activeIds);
        _lastFrame = frame;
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
            _lastViewportWidth = size.width;
            final camera = _resolveCamera(size);
            _lastCamera = camera;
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
            if (camera.distanceScale < 0.98) {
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
                  onTapUp: widget.minimal
                      ? null
                      : (details) => _handleTap(details.localPosition, size),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: Pitch3DPainter(
                        frame: frame,
                        camera: camera,
                        showZones: widget.showZones && !widget.minimal,
                        selectedId: effectiveSelectedId,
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
  }

  // ---------------------------------------------------------------------------
  // Frame assembly
  // ---------------------------------------------------------------------------

  /// Primary path: full engine render frame in meters (positions, velocities,
  /// ball height and flight kind). Falls back to [_buildFrame] for legacy.
  Pitch3DFrame _buildFrameFromEngine(MatchRenderFrame render) {
    final now = DateTime.now();
    final dt = (now.difference(_lastFrameAt).inMicroseconds / 1000000.0)
        .clamp(0.0, 0.12)
        .toDouble();
    _lastFrameAt = now;
    _frameDt = dt;
    _advanceEffects(dt, render: render);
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
        _ballSpin += (ballSpeed * dt / 0.22).clamp(-2.5, 2.5);
      }
      if (_prevBallZ > 0.5 && ballZ <= 0.12) {
        _spawnDust(ballX, ballY, count: 6, color: const Color(0xFF9FC49A));
      }
    }
    _prevBallZ = ballZ;

    final players = <Pitch3DPlayer>[];
    for (final rp in render.players) {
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
      final facing = speed > 0.6
          ? math.atan2(rp.vy, rp.vx).toDouble()
          : math.atan2(ballY - rp.y, ballX - rp.x).toDouble();
      _anims[rp.playerId] = _PlayerAnim(rp.x, rp.y, stride, facing);

      final shirt = gk
          ? (rp.isHome ? const Color(0xFFF2A900) : const Color(0xFF6EE07A))
          : (rp.isHome ? palette.homePrimary : palette.awayPrimary);
      final shorts = gk
          ? const Color(0xFF1C1C1C)
          : (rp.isHome ? palette.homeShorts : palette.awayShorts);
      final trim = gk
          ? const Color(0xFF1C1C1C)
          : (rp.isHome ? palette.homeTrim : palette.awayTrim);
      final basePose = _poseFor(rp.playerId, rp.isHome);
      final isReplay = widget.controller is MatchReplayController;
      final celebratingIntent = rp.intent == 'celebrate' && !isReplay;
      final celebrateBlend = _celebrateBlendFor(
        rp.playerId,
        celebratingIntent,
        dt,
      );
      final poseSample = celebrateBlend > 0.001 &&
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
          isGoalkeeper: gk,
          energy: rp.energy,
          appearanceSeed: playerAppearanceSeed(rp.playerId),
          previousPose: poseSample.previousPose,
          previousPosePhase: poseSample.previousPhase,
          poseBlend: poseSample.blend,
        ),
      );
    }

    final alive = <String>{for (final p in players) p.id};
    _anims.removeWhere((id, _) => !alive.contains(id));
    _celebrateBlend.removeWhere((id, _) => !alive.contains(id));
    final officials = _buildOfficials(ballX, ballY, dt);

    final desired = Pitch3DCamera.desiredTargetX(
      ballX: ballX,
      ballVx: _ballVx,
      leadSeconds: _leadSeconds(),
    );
    if (!_cameraReady || (desired - _cameraX).abs() > 28) {
      _cameraX = desired;
      _cameraReady = true;
    } else if (dt > 0.001) {
      _cameraX = Pitch3DCamera.smoothTargetX(_cameraX, desired, dt);
    }

    return Pitch3DFrame(
      players: players,
      ball: Pitch3DBall(
        x: ballX,
        y: ballY,
        z: ballZ,
        vx: ballVx,
        vy: ballVy,
        vz: ballVz,
        trail: List<Vec3>.unmodifiable(_trail),
        spin: _ballSpin,
      ),
      homeColor: palette.homePrimary,
      awayColor: palette.awayPrimary,
      homeTrim: palette.homeSecondaryRaw,
      awayTrim: palette.awaySecondaryRaw,
      particles: _frameParticles(),
      weather: _weather,
      time: _fxTime,
      ownerId: render.ownerId,
      passTargetId: render.ball.targetPlayerId,
      referee: officials.$1,
      linesman: officials.$2,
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

  /// Animates the referee and assistant referee from their own displacement,
  /// so they visibly jog/sprint with knees and arms like the players.
  (Pitch3DPlayer, Pitch3DPlayer) _buildOfficials(
    double ballX,
    double ballY,
    double dt,
  ) {
    Pitch3DPlayer animate({
      required String id,
      required double x,
      required double y,
      required double fallbackFacing,
      required Color shirt,
      required Color shorts,
      required Color trim,
    }) {
      final prev = _officialAnims[id];
      var vx = 0.0;
      var vy = 0.0;
      var stride = 0.0;
      var facing = fallbackFacing;
      if (prev != null && dt > 0.001) {
        final dx = x - prev.x;
        final dy = y - prev.y;
        final dist = math.sqrt(dx * dx + dy * dy);
        if (dist < 14.0) {
          vx = dx / dt;
          vy = dy / dt;
          final speed = math.sqrt(vx * vx + vy * vy);
          stride = prev.stride + runStrideIncrement(dist, speed);
          if (speed > 0.5) facing = math.atan2(vy, vx).toDouble();
        } else {
          stride = prev.stride;
        }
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
      );
    }

    final (refX, refY) = refereePositionForBall(ballX, ballY);
    final referee = animate(
      id: '__referee',
      x: refX,
      y: refY,
      fallbackFacing: math.atan2(ballY - refY, ballX - refX).toDouble(),
      shirt: const Color(0xFF23262B),
      shorts: const Color(0xFF15171A),
      trim: const Color(0xFFE6C84A),
    );
    final (linesX, linesY) = linesmanPositionForBall(ballX, ballY);
    final linesman = animate(
      id: '__linesman',
      x: linesX,
      y: linesY,
      fallbackFacing: ballX >= linesX ? 0.0 : math.pi,
      shirt: const Color(0xFFF2D13A),
      shorts: const Color(0xFF17191C),
      trim: const Color(0xFF1B1D20),
    );
    return (referee, linesman);
  }

  /// Builds the camera for the current viewport: wide panels get full-pitch
  /// broadcast framing, phone panels get a zoomed camera that follows the ball
  /// across the pitch as well.
  Pitch3DCamera _resolveCamera(Size size) {
    final ball = _lastFrame?.ball;
    final ballY = ball?.y ?? Pitch3DCamera.halfwayY;
    final ballX = ball?.x ?? Pitch3DCamera.fieldLength / 2;
    final ballVy = ball?.vy ?? 0.0;
    final mode = widget.cameraMode;
    final dt = _frameDt.clamp(0.0, 0.1).toDouble();
    final dangerous =
        (ballX > 78 || ballX < 27) && ballY > 14 && ballY < 54;
    final targetDanger = dangerous ? 1.0 : 0.0;
    if (dt > 0) {
      _dangerBlend += (targetDanger - _dangerBlend) * (1 - math.exp(-2.6 * dt));
    }
    final follow = Pitch3DCamera.followFactorForWidth(size.width, mode: mode);
    final desiredY = Pitch3DCamera.desiredTargetY(
      viewportWidth: size.width,
      ballY: ballY,
      ballVy: ballVy,
      mode: mode,
    );
    if (!_cameraYReady ||
        follow <= 0.0001 ||
        (desiredY - _cameraY).abs() > 20) {
      _cameraY = desiredY;
      _cameraYReady = follow > 0.0001;
    } else {
      _cameraY = Pitch3DCamera.smoothTarget(_cameraY, desiredY, _frameDt);
    }
    var targetX = _cameraX;
    if (mode == Pitch3DCameraMode.behindGoal) {
      targetX = targetX.clamp(34.0, 92.0);
    }
    var scale = Pitch3DCamera.distanceScaleForWidth(size.width, mode: mode);
    if (mode == Pitch3DCameraMode.auto ||
        mode == Pitch3DCameraMode.follow ||
        mode == Pitch3DCameraMode.tactical) {
      scale = (scale * (1.0 - 0.10 * _dangerBlend - 0.10 * _goalZoom))
          .clamp(0.42, 1.0)
          .toDouble();
    }
    final shakeT = _goalShakeTotal <= 0
        ? 0.0
        : (_goalShakeRemaining / _goalShakeTotal).clamp(0.0, 1.0).toDouble();
    final shakeAmp = shakeT * math.min(4.5, size.height * 0.012);
    return Pitch3DCamera.forViewport(
      viewportWidth: size.width,
      viewportHeight: size.height,
      targetX: targetX,
      targetY: _cameraY,
      mode: mode,
      distanceScaleOverride: scale,
      shakeX: math.sin(_fxTime * 57.0) * shakeAmp,
      shakeY: math.cos(_fxTime * 43.0) * shakeAmp * 0.7,
    );
  }

  /// Shorter look-ahead when zoomed in, so the ball stays comfortably in view.
  double _leadSeconds() {
    final follow = Pitch3DCamera.followFactorForWidth(
      _lastViewportWidth,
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
    final palette = _KitPalette(
      homePrimary: homePrimary,
      awayPrimary: awayPrimary,
      homeSecondaryRaw: homeSecondary,
      awaySecondaryRaw: awaySecondaryRaw,
      homeTrim: _readableTrim(homePrimary, homeSecondary),
      awayTrim: _readableTrim(awayPrimary, awaySecondaryRaw),
      homeShorts: _shortsColor(homePrimary, homePrimary, homeSecondary),
      awayShorts: _shortsColor(homePrimary, awayPrimary, awaySecondaryRaw),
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

  List<double> _heatFor(MatchPlayback controller) {
    List<MatchReplayFrame>? frames;
    if (controller is MatchFlowController) {
      frames = controller.replayFrames;
    } else if (controller is MatchReplayController) {
      frames = controller.frames;
    }
    final key = controller is MatchFlowController
        ? 'live-${frames?.length ?? 0}'
        : 'replay-${controller is MatchReplayController ? controller.frames.length : 0}';
    final cached = _heatCache;
    if (cached != null && _heatKey == key) return cached;
    final heat = List<double>.filled(48, 0.0);
    if (frames != null) {
      for (final f in frames) {
        final track = f.renderTrack;
        if (track == null || track.sampleCount == 0 || track.roster.isEmpty) {
          continue;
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
            heat[cy * 8 + cx] += 1;
          }
        }
      }
    }
    var maxValue = 0.0;
    for (final v in heat) {
      if (v > maxValue) maxValue = v;
    }
    if (maxValue > 0) {
      for (var i = 0; i < heat.length; i++) {
        heat[i] = heat[i] / maxValue;
      }
    }
    _heatCache = heat;
    _heatKey = key;
    return heat;
  }

  /// Legacy/beat fallback: derives positions and motion from MatchBeat.
  Pitch3DFrame _buildFrame(
    MatchBeat? beat,
    MatchSnapshot snapshot,
    double progress,
    Set<String> activeIds,
  ) {
    final now = DateTime.now();
    final dt = (now.difference(_lastFrameAt).inMicroseconds / 1000000.0)
        .clamp(0.0, 0.12)
        .toDouble();
    _lastFrameAt = now;
    _frameDt = dt;
    _advanceEffects(dt);
    _syncReplayEffects();

    final homePrimary = colorFromHex(widget.homeClub.colors.primary);
    final homeSecondary = colorFromHex(widget.homeClub.colors.secondary);
    final awayRaw = colorFromHex(widget.awayClub.colors.primary);
    final awaySecondaryRaw = colorFromHex(widget.awayClub.colors.secondary);
    final awayPrimary = _distinctColor(homePrimary, awayRaw, awaySecondaryRaw);
    final homeTrim = _readableTrim(homePrimary, homeSecondary);
    final awayTrim = _readableTrim(awayPrimary, awaySecondaryRaw);
    final homeShorts = _shortsColor(homePrimary, homePrimary, homeSecondary);
    final awayShorts = _shortsColor(homePrimary, awayPrimary, awaySecondaryRaw);

    final anchors = beat == null
        ? const <String, Offset>{}
        : LivePitchPainter.anchorsAt(beat, progress);
    final ballNorm = beat == null
        ? null
        : LivePitchPainter.ballAt(beat, progress);
    final ballX = (ballNorm?.dx ?? 0.5) * Pitch3DCamera.fieldLength;
    final ballY = (ballNorm?.dy ?? 0.5) * Pitch3DCamera.fieldWidth;

    var ballVxRaw = 0.0;
    if (_prevBall != null && dt > 0.001) {
      final dx = ballX - _prevBall!.dx;
      final dy = ballY - _prevBall!.dy;
      // Ignore set-piece teleports.
      if (dx.abs() < 35 && dy.abs() < 35) {
        ballVxRaw = dx / dt;
      }
    }
    _prevBall = Offset(ballX, ballY);
    _ballVx = _ballVx + (ballVxRaw - _ballVx) * 0.35;
    final ballSpeed = ballVxRaw.abs();

    if (dt > 0.001) {
      if (ballSpeed > 9 && ballSpeed < 45) {
        _trail.add(Vec3(ballX, ballY, 0));
        if (_trail.length > 10) _trail.removeAt(0);
      } else if (_trail.isNotEmpty) {
        _trail.removeAt(0);
      }
    }

    // Ball owner: nearest active player to a slow ball.
    String? ownerId;
    if (ballSpeed < 10) {
      var best = 1.3;
      anchors.forEach((id, anchor) {
        if (!activeIds.contains(id)) return;
        final dx = anchor.dx * Pitch3DCamera.fieldLength - ballX;
        final dy = anchor.dy * Pitch3DCamera.fieldWidth - ballY;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < best) {
          best = d;
          ownerId = id;
        }
      });
    }

    final players = <Pitch3DPlayer>[];
    void addTeam(
      List<MatchPlayerInfo> infos,
      bool isHome,
      Color shirt,
      Color shorts,
      Color trim,
    ) {
      for (final info in infos) {
        final anchor = anchors[info.playerId];
        if (anchor == null) continue;
        final x = anchor.dx * Pitch3DCamera.fieldLength;
        final y = anchor.dy * Pitch3DCamera.fieldWidth;
        final prev = _anims[info.playerId];
        var stride = 0.0;
        var facing = math.atan2(ballY - y, ballX - x);
        var vx = 0.0;
        var vy = 0.0;
        if (prev != null && dt > 0.001) {
          final dx = x - prev.x;
          final dy = y - prev.y;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < 35) {
            vx = dx / dt;
            vy = dy / dt;
            final speed = math.sqrt(vx * vx + vy * vy);
            if (speed > 0.8) facing = math.atan2(vy, vx).toDouble();
            stride = prev.stride + runStrideIncrement(dist, speed);
          } else {
            stride = prev.stride;
          }
        }
        _anims[info.playerId] = _PlayerAnim(x, y, stride, facing);
        final gk = info.slot == 'GK';
        final shirtColor = gk
            ? (isHome ? const Color(0xFFF2A900) : const Color(0xFF6EE07A))
            : shirt;
        final shortsColor = gk ? const Color(0xFF1C1C1C) : shorts;
        final trimColor = gk ? const Color(0xFF1C1C1C) : trim;
        final poseSample = _poseFor(info.playerId, isHome);
        players.add(
          Pitch3DPlayer(
            id: info.playerId,
            name: info.shortName,
            number: info.squadNumber,
            slot: info.slot,
            isHome: isHome,
            x: x,
            y: y,
            vx: vx,
            vy: vy,
            facing: facing,
            stride: stride,
            shirtColor: shirtColor,
            shortsColor: shortsColor,
            trimColor: trimColor,
            yellowCards: info.yellowCards,
            pose: poseSample.pose,
            posePhase: poseSample.phase,
            isOwner: info.playerId == ownerId,
            selected: info.playerId == _selectedId,
            isGoalkeeper: gk,
            energy: info.energy,
            appearanceSeed: playerAppearanceSeed(info.playerId),
            previousPose: poseSample.previousPose,
            previousPosePhase: poseSample.previousPhase,
            poseBlend: poseSample.blend,
          ),
        );
      }
    }

    addTeam(snapshot.homePlayers, true, homePrimary, homeShorts, homeTrim);
    addTeam(snapshot.awayPlayers, false, awayPrimary, awayShorts, awayTrim);

    final alive = <String>{for (final p in players) p.id};
    _anims.removeWhere((id, _) => !alive.contains(id));
    _celebrateBlend.removeWhere((id, _) => !alive.contains(id));
    final officials = _buildOfficials(ballX, ballY, dt);

    // Camera follow (smooth; snap on big jumps such as kickoff or skip).
    final desired = Pitch3DCamera.desiredTargetX(
      ballX: ballX,
      ballVx: _ballVx,
      leadSeconds: _leadSeconds(),
    );
    if (!_cameraReady || (desired - _cameraX).abs() > 28) {
      _cameraX = desired;
      _cameraReady = true;
    } else if (dt > 0.001) {
      _cameraX = Pitch3DCamera.smoothTargetX(_cameraX, desired, dt);
    }

    return Pitch3DFrame(
      players: players,
      ball: Pitch3DBall(
        x: ballX,
        y: ballY,
        vx: ballVxRaw,
        trail: List<Vec3>.unmodifiable(_trail),
        spin: _ballSpin,
      ),
      homeColor: homePrimary,
      awayColor: awayPrimary,
      homeTrim: homeSecondary,
      awayTrim: awaySecondaryRaw,
      particles: _frameParticles(),
      weather: _weather,
      time: _fxTime,
      ownerId: ownerId,
      referee: officials.$1,
      linesman: officials.$2,
    );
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

  List<Pitch3DParticle> _frameParticles() => [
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

  void _advanceEffects(double dt, {MatchRenderFrame? render}) {
    if (dt <= 0) return;
    _fxTime += dt;
    _goalZoom = math.max(0.0, _goalZoom - dt / 0.85);
    _goalShakeRemaining = math.max(0.0, _goalShakeRemaining - dt);
    if (dt > 0.001 && dt < 0.5) {
      _fpsAccum += dt;
      _fpsFrames++;
      if (_fpsFrames >= 30) {
        final avg = _fpsAccum / _fpsFrames;
        if (avg > 0.028) {
          _autoLow = true;
        } else if (avg < 0.020) {
          _autoLow = false;
        }
        _fpsAccum = 0;
        _fpsFrames = 0;
      }
    }
    if (_poses.isNotEmpty) {
      final expired = <String>[];
      _poses.forEach((id, pose) {
        pose.elapsed += dt;
        pose.blendElapsed += dt;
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
    _advanceParticles(dt);
    if (_flashRemaining > 0) {
      _flashRemaining = math.max(0.0, _flashRemaining - dt);
      if (_flashRemaining <= 0) _flashType = Pitch3DFlashType.none;
    }
    if (_celebrateRemaining > 0) {
      _celebrateRemaining = math.max(0.0, _celebrateRemaining - dt);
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
        final wantsKick = rp.playerId == render.ball.ownerId &&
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
        if (!alreadyKicking) {
          _setPose(
            actorId,
            Pitch3DPose.kick,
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
      }
      _prevFlightKind = kind;
      _prevActorId = kind.isFlight ? actorId : null;

      for (final rp in render.players) {
        if (rp.intent == 'tackleWin') {
          if (_tackleLatched.add(rp.playerId)) {
            _setPose(rp.playerId, Pitch3DPose.tackle, 0.42);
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
      _officialAnims.clear();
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

class _PoseState {
  _PoseState({
    required this.pose,
    required double duration,
    required this.fromPose,
    required this.fromPhase,
    double startPhase = 0.0,
  }) : total = duration,
       elapsed = duration * startPhase.clamp(0.0, 0.95),
       blendTotal = 0.14;

  final Pitch3DPose pose;
  final double total;
  final Pitch3DPose fromPose;
  final double fromPhase;
  final double blendTotal;
  double elapsed;
  double blendElapsed = 0.0;
}

class _ParticleState {
  _ParticleState({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
    required this.life,
    required this.size,
    required this.color,
  });

  double x;
  double y;
  double z;
  double vx;
  double vy;
  double vz;
  double age = 0.0;
  final double life;
  final double size;
  final Color color;
}

class _PlayerAnim {
  const _PlayerAnim(this.x, this.y, this.stride, this.facing);

  final double x;
  final double y;
  final double stride;
  final double facing;
}

class _KitPalette {
  const _KitPalette({
    required this.homePrimary,
    required this.awayPrimary,
    required this.homeSecondaryRaw,
    required this.awaySecondaryRaw,
    required this.homeTrim,
    required this.awayTrim,
    required this.homeShorts,
    required this.awayShorts,
  });

  final Color homePrimary;
  final Color awayPrimary;
  final Color homeSecondaryRaw;
  final Color awaySecondaryRaw;
  final Color homeTrim;
  final Color awayTrim;
  final Color homeShorts;
  final Color awayShorts;
}

// -----------------------------------------------------------------------------
// Kit colour helpers
// -----------------------------------------------------------------------------

double _distanceToSegment(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax;
  final dy = by - ay;
  final lenSq = dx * dx + dy * dy;
  if (lenSq <= 1e-9) {
    return math.sqrt((px - ax) * (px - ax) + (py - ay) * (py - ay));
  }
  final t = (((px - ax) * dx + (py - ay) * dy) / lenSq).clamp(0.0, 1.0);
  final cx = ax + dx * t;
  final cy = ay + dy * t;
  return math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
}

double _colorDistance(Color a, Color b) {
  final dr = a.r - b.r;
  final dg = a.g - b.g;
  final db = a.b - b.b;
  return math.sqrt(dr * dr + dg * dg + db * db);
}

Color _distinctColor(Color home, Color away, Color awaySecondary) {
  if (_colorDistance(home, away) > 0.28) return away;
  if (_colorDistance(home, awaySecondary) > 0.28) return awaySecondary;
  return Colors.white;
}

Color _readableTrim(Color shirt, Color secondary) {
  final lum = shirt.computeLuminance();
  final edge = secondary.computeLuminance();
  if ((lum - edge).abs() < 0.18) return lum > 0.5 ? Colors.black : Colors.white;
  return secondary;
}

Color _shortsColor(Color homeShirt, Color shirt, Color secondary) {
  // Keep the away shorts distinct from the home shirt as well.
  if (_colorDistance(shirt, secondary) > 0.25 &&
      _colorDistance(homeShirt, secondary) > 0.2) {
    return secondary;
  }
  return shirt.computeLuminance() > 0.55
      ? const Color(0xFF14231B)
      : Colors.white;
}
