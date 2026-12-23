import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/match_view_settings_controller.dart';
import '../../app/theme.dart';
import 'match_replay.dart';
import 'pitch_view.dart';
import 'render3d/match_camera.dart';
import 'render3d/pitch3d_view.dart';

import '../../l10n/arb_consts.dart';
Future<void> showMatchReplayScreen(
  BuildContext context, {
  required List<MatchReplayFrame> frames,
  required Club homeClub,
  required Club awayClub,
  required Club userClub,
  required int firstHalfEnd,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => MatchReplayScreen(
        frames: frames,
        homeClub: homeClub,
        awayClub: awayClub,
        userClub: userClub,
        firstHalfEnd: firstHalfEnd,
      ),
    ),
  );
}

class MatchReplayScreen extends StatefulWidget {
  const MatchReplayScreen({
    super.key,
    required this.frames,
    required this.homeClub,
    required this.awayClub,
    required this.userClub,
    required this.firstHalfEnd,
  });

  final List<MatchReplayFrame> frames;
  final Club homeClub;
  final Club awayClub;
  final Club userClub;
  final int firstHalfEnd;

  @override
  State<MatchReplayScreen> createState() => _MatchReplayScreenState();
}

class _MatchReplayScreenState extends State<MatchReplayScreen> {
  late final MatchReplayController _controller;
  bool _showZones = false;
  bool _showTactical = true;
  bool _has3DTrack = false;
  bool _use3D = false;
  bool _fullscreen = false;
  Pitch3DCameraMode _replayCameraMode = Pitch3DCameraMode.auto;

  @override
  void initState() {
    super.initState();
    _has3DTrack = widget.frames.any((f) => f.renderTrack != null);
    _use3D = _has3DTrack && MatchViewSettingsController.instance.use3D;
    _replayCameraMode = MatchViewSettingsController.instance.cameraMode;
    _controller = MatchReplayController(
      frames: widget.frames,
      userClub: widget.userClub,
      firstHalfEnd: widget.firstHalfEnd,
      homeClubId: widget.homeClub.id,
      awayClubId: widget.awayClub.id,
    );
  }

  @override
  void dispose() {
    if (_fullscreen) _restoreSystemUi();
    _controller.dispose();
    super.dispose();
  }

  void _restoreSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(buildSystemUiOverlayStyle());
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  void _enterFullscreen() {
    if (_fullscreen) return;
    final size = MediaQuery.sizeOf(context);
    final portrait = size.height > size.width;
    setState(() => _fullscreen = true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (portrait) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  void _exitFullscreen() {
    if (!_fullscreen) return;
    setState(() => _fullscreen = false);
    _restoreSystemUi();
  }

  String _speedLabel(double speed) =>
      speed == speed.roundToDouble() ? speed.toInt().toString() : speed.toString();

  String _cameraLabel(Pitch3DCameraMode mode) {
    switch (mode) {
      case Pitch3DCameraMode.auto:
        return ArbStrings.matchCameraAuto;
      case Pitch3DCameraMode.follow:
        return ArbStrings.matchCameraFollow;
      case Pitch3DCameraMode.wide:
        return ArbStrings.matchCameraWide;
      case Pitch3DCameraMode.behindGoal:
        return ArbStrings.matchCameraBehindGoal;
      case Pitch3DCameraMode.tactical:
        return ArbStrings.matchCameraTactical;
    }
  }

  String _beatKindLabel(BeatKind kind) {
    switch (kind) {
      case BeatKind.kickoff:
        return ArbStrings.ui_363;
      case BeatKind.buildUp:
        return ArbStrings.ui_364;
      case BeatKind.progression:
        return ArbStrings.ui_365;
      case BeatKind.entry:
        return ArbStrings.ui_366;
      case BeatKind.shot:
        return ArbStrings.ui_367;
      case BeatKind.goal:
        return ArbStrings.ui_368;
      case BeatKind.foul:
        return ArbStrings.ui_369;
      case BeatKind.card:
        return ArbStrings.ui_370;
      case BeatKind.injury:
        return ArbStrings.ui_371;
      case BeatKind.substitution:
        return ArbStrings.ui_372;
      case BeatKind.tactics:
        return ArbStrings.ui_373;
      case BeatKind.halftime:
        return ArbStrings.ui_374;
      case BeatKind.fulltime:
        return ArbStrings.ui_375;
    }
  }

  Color _eventColor(BeatEventType type) {
    switch (type) {
      case BeatEventType.goal:
        return AppColors.accent;
      case BeatEventType.save:
      case BeatEventType.woodwork:
      case BeatEventType.block:
      case BeatEventType.miss:
        return AppColors.warning;
      case BeatEventType.turnover:
      case BeatEventType.foul:
      case BeatEventType.yellowCard:
      case BeatEventType.redCard:
        return AppColors.danger;
      case BeatEventType.entry:
        return AppColors.teal;
      default:
        return AppColors.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _fullscreen) _exitFullscreen();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): () {
            _controller.togglePlay();
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
            _controller.stepFrame(-1);
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight): () {
            _controller.stepFrame(1);
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_fullscreen) _exitFullscreen();
          },
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => _fullscreen
                  ? _buildFullscreen(context)
                  : SafeArea(child: _buildBody(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreen(BuildContext context) {
    return Stack(
      key: const ValueKey('replay-fullscreen'),
      fit: StackFit.expand,
      children: [
        _buildPitchView(_controller, minimal: true),
        Positioned(
          left: 0,
          top: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Tooltip(
                message: ArbStrings.matchFullscreenExit,
                child: InkWell(
                  key: const ValueKey('replay-fullscreen-exit'),
                  onTap: _exitFullscreen,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 40,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(
                      Icons.fullscreen_exit_rounded,
                      size: 22,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final c = _controller;
    final beat = c.currentBeat;
    final frame = c.currentFrame;
    final homeScore = beat?.homeScore ?? 0;
    final awayScore = beat?.awayScore ?? 0;
    final events = beat?.events ?? const <BeatEvent>[];
    return Column(
      key: const ValueKey('replay-screen'),
      children: [
        _buildTopBar(c, homeScore, awayScore),
        Expanded(
          child: Row(
            children: [
              Expanded(flex: 62, child: _buildPitchPanel(c)),
              Expanded(flex: 38, child: _buildInfoPanel(c, frame, events)),
            ],
          ),
        ),
        _buildControls(c),
      ],
    );
  }

  Widget _buildTopBar(MatchReplayController c, int homeScore, int awayScore) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('replay-back'),
            tooltip: ArbStrings.back,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 30),
            icon: const Icon(Icons.arrow_back_rounded, size: 19),
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 2),
          Text(
            ArbStrings.ui_376,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.4, color: AppColors.textMuted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${widget.homeClub.shortName}  $homeScore : $awayScore  ${widget.awayClub.shortName}',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  c.clockLabel,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, height: 1.0),
                ),
                const SizedBox(height: 1),
                Text(
                  ArbStrings.ui_1010((c.frameIndex + 1), (c.frameCount)),
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1.0),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPitchView(MatchReplayController c, {required bool minimal}) {
    final zones = minimal ? false : _showZones;
    if (_use3D && c.renderFrame != null) {
      return Pitch3DView(
        controller: c,
        homeClub: widget.homeClub,
        awayClub: widget.awayClub,
        showZones: zones,
        cameraMode: _replayCameraMode,
        minimal: minimal,
        sceneSeed: '${widget.homeClub.id}|${widget.awayClub.id}',
        showTactical: !minimal && _showTactical,
      );
    }
    return LivePitchView(
      controller: c,
      homeClub: widget.homeClub,
      awayClub: widget.awayClub,
      showZones: zones,
      minimal: minimal,
    );
  }

  Widget _buildPitchPanel(MatchReplayController c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 3, 6),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0E1F16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildPitchView(c, minimal: false),
            Positioned(
              right: 6,
              top: 6,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_has3DTrack) ...[
                    Tooltip(
                      message: _use3D
                          ? ArbStrings.matchViewSwitchTo2D
                          : ArbStrings.matchViewSwitchTo3D,
                      child: InkWell(
                        key: const ValueKey('replay-3d-toggle'),
                        onTap: () => setState(() => _use3D = !_use3D),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 28,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _use3D ? AppColors.accent : Colors.black.withValues(alpha: 0.36),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _use3D ? '2D' : '3D',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: _use3D ? AppColors.onAccent : Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Tooltip(
                    message: ArbStrings.ui_279,
                    child: InkWell(
                      onTap: () => setState(() => _showZones = !_showZones),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 28,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _showZones ? AppColors.accent : Colors.black.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.grid_on_rounded,
                          size: 15,
                          color: _showZones ? AppColors.onAccent : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Tooltip(
                    message: ArbStrings.matchTacticalToggle,
                    child: InkWell(
                      key: const ValueKey('replay-tactical-toggle'),
                      onTap: () => setState(() => _showTactical = !_showTactical),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 28,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _showTactical ? AppColors.accent : Colors.black.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.insights_rounded,
                          size: 15,
                          color: _showTactical ? AppColors.onAccent : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Tooltip(
                    message: ArbStrings.matchFullscreenEnter,
                    child: InkWell(
                      key: const ValueKey('replay-fullscreen-button'),
                      onTap: _enterFullscreen,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 28,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.36),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.fullscreen_rounded,
                          size: 16,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoPanel(MatchReplayController c, MatchReplayFrame? frame, List<BeatEvent> events) {
    final beat = frame?.beat;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 240;
        return Padding(
          padding: const EdgeInsets.fromLTRB(3, 6, 6, 6),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  ArbStrings.ui_1011((c.frameIndex + 1), (beat == null ? '—' : _beatKindLabel(beat.kind).toUpperCase())),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.3, color: AppColors.textMuted),
                ),
                const SizedBox(height: 2),
                Text(
                  ArbStrings.ui_1264(
                    (c.clockLabel),
                    (c.isPlaying ? ArbStrings.ui_1247 : ArbStrings.ui_1248),
                    (_speedLabel(c.speed)),
                  ),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  ArbStrings.matchReplayCamera,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final mode in Pitch3DCameraMode.values) ...[
                        if (mode != Pitch3DCameraMode.values.first)
                          const SizedBox(width: 4),
                        InkWell(
                          key: ValueKey('replay-camera-${mode.name}'),
                          onTap: () => setState(() => _replayCameraMode = mode),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _replayCameraMode == mode
                                  ? AppColors.accent
                                  : AppColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: _replayCameraMode == mode
                                    ? AppColors.accent
                                    : AppColors.border,
                              ),
                            ),
                            child: Text(
                              _cameraLabel(mode),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: _replayCameraMode == mode
                                    ? AppColors.onAccent
                                    : AppColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!compact) ...[
                  const SizedBox(height: 4),
                  Text(
                    ArbStrings.ui_377,
                    style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
                  ),
                ],
                const SizedBox(height: 4),
                Expanded(
                  child: events.isEmpty
                      ? Center(
                          child: Text(
                            ArbStrings.ui_378,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.zero,
                          itemCount: events.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 3),
                          itemBuilder: (context, index) {
                            final event = events[index];
                            return Container(
                              key: ValueKey('replay-event-$index'),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              decoration: BoxDecoration(
                                color: _eventColor(event.type).withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: _eventColor(event.type).withValues(alpha: 0.28)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${(event.offset * 100).round()}%',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      color: _eventColor(event.type),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      event.text,
                                      style: const TextStyle(fontSize: 10, height: 1.18),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildControls(MatchReplayController c) {
    final maxFrame = math.max(1, c.frameCount - 1).toDouble();
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 78,
                child: Text(
                  ArbStrings.ui_1010((c.frameIndex + 1), (c.frameCount)),
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                ),
              ),
              Expanded(
                child: Slider(
                  key: const ValueKey('replay-timeline'),
                  value: c.frameIndex.toDouble().clamp(0.0, maxFrame).toDouble(),
                  min: 0,
                  max: maxFrame,
                  divisions: c.frameCount > 1 ? c.frameCount - 1 : null,
                  onChanged: (value) => c.seekToFrame(value.round()),
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 78,
                child: Text(
                  ArbStrings.ui_379,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                ),
              ),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Slider(
                      key: const ValueKey('replay-progress'),
                      value: c.progress.clamp(0.0, 1.0).toDouble(),
                      min: 0,
                      max: 1,
                      onChanged: c.seekProgress,
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final events =
                                c.currentBeat?.events ?? const <BeatEvent>[];
                            final width = constraints.maxWidth;
                            return Stack(
                              children: [
                                for (final event in events)
                                  Positioned(
                                    left: (event.offset.clamp(0.0, 1.0) *
                                                (width - 24) +
                                            12 -
                                            3)
                                        .clamp(0.0, math.max(0.0, width - 6)),
                                    top: 2,
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: _eventColor(event.type),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _replayButton(
                  key: const ValueKey('replay-event-prev'),
                  icon: Icons.skip_previous_rounded,
                  label: ArbStrings.ui_380,
                  onTap: () => c.seekInteresting(-1),
                ),
                const SizedBox(width: 4),
                _replayButton(
                  key: const ValueKey('replay-step-prev'),
                  icon: Icons.chevron_left_rounded,
                  label: ArbStrings.ui_381,
                  onTap: () => c.stepFrame(-1),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  key: const ValueKey('replay-play-pause'),
                  onPressed: c.togglePlay,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 16),
                  label: Text(c.isPlaying ? ArbStrings.ui_313 : ArbStrings.ui_237, style: const TextStyle(fontSize: 11)),
                ),
                const SizedBox(width: 4),
                _replayButton(
                  key: const ValueKey('replay-step-next'),
                  icon: Icons.chevron_right_rounded,
                  label: ArbStrings.ui_381,
                  onTap: () => c.stepFrame(1),
                ),
                const SizedBox(width: 4),
                _replayButton(
                  key: const ValueKey('replay-event-next'),
                  icon: Icons.skip_next_rounded,
                  label: ArbStrings.ui_380,
                  onTap: () => c.seekInteresting(1),
                ),
                const SizedBox(width: 10),
                for (final speed in MatchReplayController.availableSpeeds) ...[
                  InkWell(
                    key: ValueKey('replay-speed-${_speedLabel(speed)}'),
                    onTap: () => c.setSpeed(speed),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      decoration: BoxDecoration(
                        color: c.speed == speed ? AppColors.accent : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: c.speed == speed ? AppColors.accent : AppColors.border),
                      ),
                      child: Text(
                        '${_speedLabel(speed)}×',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: c.speed == speed ? AppColors.onAccent : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _replayButton({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      key: key,
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 10)),
    );
  }
}
