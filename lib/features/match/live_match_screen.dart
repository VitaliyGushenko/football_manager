import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/broadcast_widgets.dart';
import '../../app/ui/charts.dart';
import '../../services/audio/audio_service.dart';
import '../../services/audio/ui_feedback.dart';
import '../common/widgets.dart';
import '../tactics/tactical_board.dart';
import 'match_flow_controller.dart';
import 'match_replay.dart';
import 'match_replay_screen.dart';
import 'match_report_dialog.dart';
import 'player_match_controls.dart';

import '../../l10n/arb_consts.dart';
import '../../app/match_view_settings_controller.dart';
import 'render3d/pitch3d_view.dart';
/// Результат нового живого матча.
class LiveMatchResult {
  const LiveMatchResult({
    required this.report,
    required this.finalPlan,
    this.saveTactics = false,
  });

  final MatchReport report;

  /// Итоговая тактика с учётом всех изменений по ходу матча.
  final TacticalPlan finalPlan;

  /// Сохранять ли эту тактику как основную в карьере.
  final bool saveTactics;
}

Future<LiveMatchResult?> showLiveMatchScreen(
  BuildContext context, {
  required GameData data,
  required CareerState career,
  required Fixture fixture,
  TacticalPlan? userPlan,
  PreMatchExpectation? expectation,
}) {
  return Navigator.of(context).push<LiveMatchResult>(
    MaterialPageRoute<LiveMatchResult>(
      builder: (_) => LiveMatchScreen(
        data: data,
        career: career,
        fixture: fixture,
        userPlan: userPlan,
        expectation: expectation,
      ),
    ),
  );
}

class LiveMatchScreen extends StatefulWidget {
  const LiveMatchScreen({
    super.key,
    required this.data,
    required this.career,
    required this.fixture,
    this.userPlan,
    this.expectation,
    this.controller,
  });

  final GameData data;
  final CareerState career;
  final Fixture fixture;

  /// План на матч из предматчевого анализа (если игрок менял его без сохранения в карьеру).
  final TacticalPlan? userPlan;

  /// Предматчевый прогноз для сравнения с фактом в разборе.
  final PreMatchExpectation? expectation;

  /// Внешний контроллер (для тестов); по умолчанию создаётся экраном.
  final MatchFlowController? controller;

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late final MatchFlowController _controller;
  late final AnimationController _assistantPulse;
  late final AnimationController _goalFlash;
  late final AnimationController _intro;
  int _lastHomeScore = 0;
  int _lastAwayScore = 0;
  final ScrollController _feedScroll = ScrollController();
  int _lastFeedCount = 0;
  int _tab = 0; // 0 — матч, 1 — анализ, 2 — состав, 3 — помощник
  bool _showZones = false;
  bool _showTactical = true;
  bool _saveTactics = false;
  bool _dialogOpen = false;
  bool _fullscreen = false;
  bool _landscapeForced = false;
  MatchReplayController? _miniReplay;
  bool _miniReplayAuto = false;
  int _lastReplayAutoCount = 0;
  double _lastDangerLevel = 0;
  String? _lastAutoAlertId;
  EvaluationMetric? _analysisHighlight;
  bool _benchWaiting = false;
  MatchPhase? _lastPhase;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AudioService.instance.playMusic('match');
    AudioService.instance.playAmbience('crowd');
    _assistantPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _goalFlash = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (MotionController.instance.reduceMotion) {
      _intro.value = 1;
    } else {
      _intro.forward(from: 0);
      AudioService.instance.playSfxScaled('whistle', 0.45);
    }
    _controller = widget.controller ??
        MatchFlowController(
          data: widget.data,
          career: widget.career,
          fixture: widget.fixture,
          userPlan: widget.userPlan,
          expectation: widget.expectation,
        );
    _lastReplayAutoCount = _controller.replayFrameCount;
    _lastHomeScore = _controller.homeScore;
    _lastAwayScore = _controller.awayScore;
    _lastPhase = _controller.phase;
    _controller.addListener(_onControllerChanged);
  }

  Future<void> _skipToPlayerEntry() async {
    if (_benchWaiting || !mounted) return;
    setState(() => _benchWaiting = true);
    await _controller.fastForwardToPlayerEntry();
    if (!mounted) return;
    setState(() => _benchWaiting = false);
  }

  bool get _ownsController => widget.controller == null;

  @override
  void dispose() {
    _miniReplay?.dispose();
    _miniReplay = null;
    if (_fullscreen) _restoreSystemUi();
    _assistantPulse.dispose();
    _goalFlash.dispose();
    _intro.dispose();
    AudioService.instance.stopAmbience();
    AudioService.instance.playMusic('menu');
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    _feedScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      _controller.pauseFromLifecycle();
      if (state == AppLifecycleState.paused && _fullscreen) {
        _restoreSystemUi();
      }
    } else if (state == AppLifecycleState.resumed && _fullscreen) {
      _applyFullscreenSystemUi();
    }
  }

  void _applyFullscreenSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (!_landscapeForced || !mounted) return;
    final size = MediaQuery.sizeOf(context);
    if (size.height > size.width) {
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
  }

  void _restoreSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(buildSystemUiOverlayStyle());
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _landscapeForced = false;
  }

  void _enterFullscreen() {
    if (_fullscreen) return;
    _closeMiniReplay();
    final size = MediaQuery.sizeOf(context);
    final portrait = size.height > size.width;
    setState(() => _fullscreen = true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (portrait) {
      _landscapeForced = true;
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    _syncAssistantPulse();
  }

  void _exitFullscreen() {
    if (!_fullscreen) return;
    setState(() => _fullscreen = false);
    _restoreSystemUi();
    _syncAssistantPulse();
  }

  void _syncAssistantPulse() {
    if (_controller.isPlayerMatch) {
      if (_assistantPulse.isAnimating) _assistantPulse.stop();
      _assistantPulse.value = 0;
      return;
    }
    final urgent = _fullscreen &&
        _controller.activeAssistantAlert?.severity == AssistantSeverity.urgent;
    if (urgent) {
      if (!_assistantPulse.isAnimating) {
        _assistantPulse.repeat(reverse: true);
      }
    } else if (_assistantPulse.isAnimating) {
      _assistantPulse.stop();
      _assistantPulse.value = 0;
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_controller.homeScore != _lastHomeScore || _controller.awayScore != _lastAwayScore) {
      _lastHomeScore = _controller.homeScore;
      _lastAwayScore = _controller.awayScore;
      if (!MotionScope.reduceMotionOf(context)) {
        _goalFlash.forward(from: 0);
      }
      HapticFeedback.mediumImpact();
      AudioService.instance.playSfxScaled('goal', 0.8);
      AudioService.instance.pulseCrowd(boost: 0.24, holdMs: 1400);
    }
    if (_controller.phase != _lastPhase) {
      _lastPhase = _controller.phase;
      if (_controller.phase == MatchPhase.halfTime || _controller.phase == MatchPhase.finished) {
        UiFeedback.instance.whistle();
      }
    }
    final count = _controller.feed.length;
    if (count != _lastFeedCount) {
      _lastFeedCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_feedScroll.hasClients) return;
        _feedScroll.jumpTo(_feedScroll.position.maxScrollExtent);
      });
    }
    final alert = _controller.activeAssistantAlert;
    if (!widget.career.isPlayerCareer &&
        alert != null &&
        alert.id != _lastAutoAlertId &&
        alert.severity == AssistantSeverity.urgent &&
        _controller.isPaused &&
        _controller.progress >= 1.0) {
      _lastAutoAlertId = alert.id;
      if (!_fullscreen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_controller.activeAssistantAlert?.id != alert.id) return;
          setState(() => _tab = 3);
          _controller.markAssistantRead();
        });
      }
    }
    if (_fullscreen &&
        (_controller.phase == MatchPhase.halfTime ||
            _controller.phase == MatchPhase.finished ||
            _controller.isWaitingForUser)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_fullscreen) return;
        _exitFullscreen();
      });
    }
    _maybePulseDangerCrowd();
    _maybeAutoReplay();
    _syncAssistantPulse();
  }

  void _maybePulseDangerCrowd() {
    final danger = _controller.renderFrame?.dangerLevel ?? 0.0;
    if (danger > 0.72 && _lastDangerLevel <= 0.5) {
      AudioService.instance.pulseCrowd(boost: 0.14, holdMs: 600);
    }
    _lastDangerLevel = danger;
  }

  /// Automatically opens a short replay once a goal/red-card chunk is recorded.
  void _maybeAutoReplay() {
    final count = _controller.replayFrameCount;
    if (count <= _lastReplayAutoCount) {
      if (count < _lastReplayAutoCount) _lastReplayAutoCount = count;
      return;
    }
    final from = _lastReplayAutoCount;
    _lastReplayAutoCount = count;
    if (!MatchViewSettingsController.instance.autoReplay) return;
    // Во время ручного управления персонажем авто-повтор отключается.
    if (_controller.isPlayerMatch && _controller.manualPlayerOnPitch) return;
    if (_fullscreen || _dialogOpen || _miniReplay != null) return;
    var hasHighlight = false;
    for (var i = from; i < count; i++) {
      final frame = _controller.replayFrameAt(i);
      if (frame == null) continue;
      if (frame.beat.events.any(
        (e) =>
            e.type == BeatEventType.goal ||
            e.type == BeatEventType.redCard,
      )) {
        hasHighlight = true;
        break;
      }
    }
    if (!hasHighlight) return;
    if (_controller.isPaused ||
        _controller.isWaitingForUser ||
        _controller.phase == MatchPhase.halfTime ||
        _controller.phase == MatchPhase.finished) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _miniReplay != null || _dialogOpen || _fullscreen) return;
      if (!MatchViewSettingsController.instance.autoReplay) return;
      if (_controller.isPaused || _controller.isWaitingForUser) return;
      _startMiniReplay(auto: true);
    });
  }

  void _selectTab(int index) {
    if (widget.career.isPlayerCareer && index == 3) return;
    setState(() => _tab = index);
    if (index == 3) _controller.markAssistantRead();
  }

  void _showInAnalysis(AssistantAction action) {
    setState(() {
      _analysisHighlight = action.evaluation.metric;
      _tab = 1;
    });
  }

  Club get _homeClub => _controller.session.homeClub;
  Club get _awayClub => _controller.session.awayClub;

  String _phaseLabel(MatchFlowController c) {
    if (c.inShootout) return ArbStrings.matchPenaltyShootout;
    switch (c.phase) {
      case MatchPhase.firstHalf:
        return ArbStrings.ui_274;
      case MatchPhase.halfTime:
        return ArbStrings.ui_275;
      case MatchPhase.secondHalf:
        return ArbStrings.ui_276;
      case MatchPhase.finished:
        return ArbStrings.ui_277;
    }
  }

  String _speedLabel(double speed) => speed == speed.roundToDouble() ? speed.toInt().toString() : speed.toString();

  String _scoreWithShootout(int home, int away, int? shootoutHome, int? shootoutAway) {
    final base = '$home : $away';
    if (shootoutHome == null || shootoutAway == null) return base;
    return '$base${ArbStrings.ui_954(shootoutHome, shootoutAway)}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_fullscreen) {
          _exitFullscreen();
        } else {
          _confirmExit();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): () {
            if (_controller.pauseReason != null && !_controller.isWaitingForUser) {
              _controller.resume();
            } else {
              _controller.togglePause();
            }
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_fullscreen) _exitFullscreen();
          },
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => _fullscreen
                      ? _buildFullscreenView(context)
                      : SafeArea(child: _buildBody(context)),
                ),
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _goalFlash,
                    builder: (context, _) {
                      if (_goalFlash.value <= 0 || _goalFlash.value >= 1) return const SizedBox.shrink();
                      return CustomPaint(
                        key: const ValueKey('goal-celebration'),
                        painter: _GoalCelebrationPainter(
                          progress: _goalFlash.value,
                          colors: [
                            colorFromHex(_homeClub.colors.primary),
                            colorFromHex(_homeClub.colors.secondary),
                            colorFromHex(_awayClub.colors.primary),
                            colorFromHex(_awayClub.colors.secondary),
                            AppColors.gold,
                          ],
                        ),
                      );
                    },
                  ),
                ),
                AnimatedBuilder(
                  animation: _intro,
                  builder: (context, _) {
                    if (_intro.value <= 0 || _intro.value >= 1) return const SizedBox.shrink();
                    final reduce = MotionScope.reduceMotionOf(context);
                    if (reduce) return const SizedBox.shrink();
                    final t = _intro.value;
                    final fade = t < 0.72 ? 1.0 : (1 - (t - 0.72) / 0.28).clamp(0.0, 1.0);
                    return Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: fade,
                          child: _buildBroadcastIntro(context, t),
                        ),
                      ),
                    );
                  },
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: 8,
                          right: 8,
                          bottom: _fullscreen ? 8 : 58,
                        ),
                        child: AnimatedBuilder(
                          animation: _controller,
                          builder: (context, _) {
                            if (_fullscreen || _controller.isWaitingForUser) {
                              return const SizedBox.shrink();
                            }
                            final feed = _controller.feed;
                            if (feed.isEmpty) return const SizedBox.shrink();
                            final entry = feed.last;
                            if (!_isBannerEvent(entry.event.type)) {
                              return const SizedBox.shrink();
                            }
                            return ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: LowerThird(
                                key: ValueKey(
                                  'match-lower-third-${entry.clockLabel}-${entry.event.type.name}',
                                ),
                                title: entry.event.text,
                                subtitle: entry.clockLabel,
                                icon: _eventIcon(entry.event.type),
                                color: _eventColor(entry.event.type),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _eventIcon(BeatEventType type) {
    switch (type) {
      case BeatEventType.goal:
        return Icons.sports_soccer_rounded;
      case BeatEventType.redCard:
      case BeatEventType.yellowCard:
        return Icons.style_rounded;
      case BeatEventType.substitution:
        return Icons.swap_horiz_rounded;
      case BeatEventType.halftime:
      case BeatEventType.fulltime:
        return Icons.sports_rounded;
      case BeatEventType.save:
      case BeatEventType.miss:
      case BeatEventType.woodwork:
        return Icons.track_changes_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  Color _eventColor(BeatEventType type) {
    switch (type) {
      case BeatEventType.goal:
        return AppColors.gold;
      case BeatEventType.redCard:
        return AppColors.danger;
      case BeatEventType.yellowCard:
        return AppColors.warning;
      case BeatEventType.substitution:
        return AppColors.info;
      default:
        return AppColors.accent;
    }
  }

  /// «Эфирная заставка» перед матчем: логотип турнира, гербы клубов, LIVE
  /// и тонкая полоса эфира. Длится ~1.2s и схлопывается при reduceMotion.
  Widget _buildBroadcastIntro(BuildContext context, double t) {
    final competition = CupEngine.competitionForFixture(widget.fixture)?.shortName ??
        EuropeanCupEngine.competitionForFixture(widget.fixture)?.shortName ??
        widget.data.leagueById(widget.fixture.leagueId)?.name ??
        '';
    final homePrimary = colorFromHex(_homeClub.colors.primary);
    final awayPrimary = colorFromHex(_awayClub.colors.primary);
    final appear = Curves.easeOutCubic.transform((t / 0.35).clamp(0.0, 1.0));
    final slide = (1 - appear) * 18;
    return DecoratedBox(
      key: const ValueKey('match-broadcast-intro'),
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 1.15,
          colors: [
            Color.lerp(AppColors.bg, homePrimary, AppColors.isLight ? 0.16 : 0.24)!,
            AppColors.bg.withValues(alpha: 0.96),
            AppColors.bg,
          ],
        ),
      ),
      child: Center(
        child: Transform.translate(
          offset: Offset(0, slide),
          child: Opacity(
            opacity: appear.clamp(0.0, 1.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        ArbStrings.liveBroadcast,
                        style: AppTypography.caption(size: 9.5, color: AppColors.danger, weight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (competition.isNotEmpty) ...[
                  Text(
                    competition.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption(size: 10.5, color: AppColors.accent, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClubBadge(
                      asset: _homeClub.badgeAsset,
                      name: _homeClub.name,
                      primary: homePrimary,
                      secondary: colorFromHex(_homeClub.colors.secondary),
                      size: 56,
                      ring: true,
                      glow: true,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text(
                        'VS',
                        style: AppTypography.display.copyWith(fontSize: 18, color: AppColors.text),
                      ),
                    ),
                    ClubBadge(
                      asset: _awayClub.badgeAsset,
                      name: _awayClub.name,
                      primary: awayPrimary,
                      secondary: colorFromHex(_awayClub.colors.secondary),
                      size: 56,
                      ring: true,
                      glow: true,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${_homeClub.shortName}  ·  ${_awayClub.shortName}',
                  style: AppTypography.title(size: 15, color: AppColors.text),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 180,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: t.clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: AppColors.surfaceHigher,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreenView(BuildContext context) {
    final c = _controller;
    final unread = c.assistantUnreadCount;
    final alert = c.activeAssistantAlert;
    final showIndicator = !widget.career.isPlayerCareer && (unread > 0 || alert != null);
    final urgent = alert?.severity == AssistantSeverity.urgent;
    final pausedEvent = c.pauseReason == PauseReason.assistantUrgent ||
        c.pauseReason == PauseReason.injury ||
        c.pauseReason == PauseReason.redCard;
    final lastEntry = c.feed.isEmpty ? null : c.feed.last;
    final bannerEvent = lastEntry != null && _isBannerEvent(lastEntry.event.type)
        ? lastEntry
        : null;
    return Stack(
      key: const ValueKey('match-fullscreen'),
      fit: StackFit.expand,
      children: [
        _buildPitchView(c, minimal: true),
        if (widget.career.isPlayerCareer)
          Positioned.fill(
            child: SafeArea(child: _buildPlayerControls(c)),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: SafeArea(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _buildFullscreenScoreBug(c),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Tooltip(
                message: ArbStrings.matchFullscreenExit,
                child: InkWell(
                  key: const ValueKey('match-fullscreen-exit'),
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
        if (bannerEvent != null)
          Positioned(
            left: 8,
            right: 8,
            bottom: 0,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: KeyedSubtree(
                    key: const ValueKey('match-fullscreen-event-overlay'),
                    child: LowerThird(
                      key: ValueKey(
                        'match-fullscreen-lower-third-${bannerEvent.clockLabel}-${bannerEvent.event.type.name}',
                      ),
                      title: bannerEvent.event.text,
                      subtitle: bannerEvent.clockLabel,
                      icon: _eventIcon(bannerEvent.event.type),
                      color: _eventColor(bannerEvent.event.type),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (showIndicator)
          Positioned(
            right: 0,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: _buildFullscreenAssistantIndicator(
                  unread: unread,
                  urgent: urgent,
                  pausedEvent: pausedEvent,
                ),
              ),
            ),
          ),
      ],
    );
  }

  bool _isBannerEvent(BeatEventType type) {
    switch (type) {
      case BeatEventType.goal:
      case BeatEventType.redCard:
      case BeatEventType.yellowCard:
      case BeatEventType.substitution:
      case BeatEventType.halftime:
      case BeatEventType.fulltime:
      case BeatEventType.woodwork:
      case BeatEventType.save:
      case BeatEventType.miss:
        return true;
      default:
        return false;
    }
  }

  Widget _buildFullscreenScoreBug(MatchFlowController c) {
    final shootout = c.shootoutHome != null && c.shootoutAway != null
        ? ArbStrings.ui_954(c.shootoutHome, c.shootoutAway).trim()
        : null;
    return Container(
      key: const ValueKey('match-fullscreen-scorebug'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.66),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _homeClub.shortName,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${c.homeScore} : ${c.awayScore}',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              height: 1.0,
              letterSpacing: 0.4,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _awayClub.shortName,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 9),
            color: Colors.white24,
          ),
          ValueListenableBuilder<double>(
            valueListenable: c.progressListenable,
            builder: (context, _, _) => Text(
              c.clockLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _phaseLabel(c),
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white70,
            ),
          ),
          if (shootout != null) ...[
            const SizedBox(width: 8),
            Text(
              shootout,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: AppColors.accent,
              ),
            ),
          ],
        ],
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: 170,
            child: MomentumBar(value: _matchMomentum(c), height: 3),
          ),
        ],
      ),
    );
  }

  /// Импульс матча для момент-бара: перевес по xG, а при равенстве — по
  /// владению. Значение в диапазоне -1..1 (хозяева..гости).
  double _matchMomentum(MatchFlowController c) {
    final snap = c.snapshot;
    final home = snap.homeMetrics;
    final away = snap.awayMetrics;
    final totalXg = home.xg + away.xg;
    if (totalXg > 0.05) {
      return ((home.xg - away.xg) / totalXg).clamp(-1.0, 1.0).toDouble();
    }
    final totalPoss = home.possessionSeconds + away.possessionSeconds;
    if (totalPoss > 0.01) {
      return ((home.possessionSeconds - away.possessionSeconds) / totalPoss).clamp(-1.0, 1.0).toDouble();
    }
    return 0;
  }

  Widget _buildFullscreenAssistantIndicator({
    required int unread,
    required bool urgent,
    required bool pausedEvent,
  }) {
    final accent = urgent ? AppColors.danger : AppColors.accent;
    Widget pill(double pulse) {
      return InkWell(
        key: const ValueKey('match-fullscreen-assistant'),
        onTap: _openAssistantFromFullscreen,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: accent.withValues(alpha: 0.55 + 0.45 * pulse),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: urgent ? 0.22 + 0.35 * pulse : 0.22),
                blurRadius: 10,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                urgent ? Icons.warning_amber_rounded : Icons.psychology_alt_rounded,
                size: 18,
                color: accent,
              ),
              if (unread > 0) ...[
                const SizedBox(width: 5),
                Text(
                  '$unread',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ],
              if (pausedEvent) ...[
                const SizedBox(width: 5),
                const Icon(
                  Icons.pause_circle_filled_rounded,
                  size: 14,
                  color: Colors.white70,
                ),
              ],
            ],
          ),
        ),
      );
    }

    final tooltip = unread > 0
        ? ArbStrings.matchAssistantIndicator('$unread')
        : ArbStrings.matchAssistantUnread;
    return Tooltip(
      message: tooltip,
      child: urgent
          ? AnimatedBuilder(
              animation: _assistantPulse,
              builder: (context, _) => pill(_assistantPulse.value),
            )
          : pill(0),
    );
  }

  void _openAssistantFromFullscreen() {
    if (_fullscreen) _exitFullscreen();
    _selectTab(3);
  }

  Widget _buildBody(BuildContext context) {
    final c = _controller;
    final showTransport = !c.isWaitingForUser && c.phase != MatchPhase.halfTime && c.phase != MatchPhase.finished;
    final pauseReason = c.pauseReason;
    return Column(
      children: [
        _buildTopBar(c),
        Expanded(child: _buildMainArea(context, c)),
        if (showTransport && pauseReason != null) _buildPauseBanner(c, pauseReason),
        if (showTransport) _buildTransportBar(c),
      ],
    );
  }

  Widget _buildMainArea(BuildContext context, MatchFlowController c) {
    if (!usePhonePortraitLayout(context)) {
      return AdaptiveRow(
        breakpoint: 760,
        children: [
          Expanded(flex: 60, child: _buildPitchPanel(c)),
          Expanded(flex: 40, child: _buildSidePanel(context, c)),
        ],
      );
    }
    // На телефоне поле занимает ровно столько высоты, сколько нужно его
    // пропорциям, а вся оставшаяся высота уходит на панель событий/управления.
    return LayoutBuilder(
      builder: (context, constraints) {
        const aspect = 105 / 68;
        final desired = (constraints.maxWidth - 9) / aspect + 12;
        final maxHeight = constraints.maxHeight * 0.52;
        final pitchHeight = math.min(desired, math.max(170.0, maxHeight));
        return Column(
          children: [
            SizedBox(height: pitchHeight, child: _buildPitchPanel(c)),
            Expanded(child: _buildSidePanel(context, c)),
          ],
        );
      },
    );
  }

  Widget _buildPauseBanner(MatchFlowController c, PauseReason reason) {
    return Container(
      key: const ValueKey('pause-reason-banner'),
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.14),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.pause_circle_outline_rounded, size: 15, color: AppColors.warning),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              ArbStrings.ui_989((reason.label)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.text),
            ),
          ),
          SizedBox(
            height: 26,
            child: FilledButton(
              key: const ValueKey('pause-resume-button'),
              onPressed: c.resume,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(ArbStrings.continueGame, style: TextStyle(fontSize: 10.5)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Верхняя строка: счёт, время, скорость
  // ---------------------------------------------------------------------------

  Widget _buildTopBar(MatchFlowController c) {
    final narrow = useNarrowLayout(context);
    return Container(
      height: narrow ? 40 : 42,
      padding: EdgeInsets.symmetric(horizontal: narrow ? 4 : 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(AppColors.surface, AppColors.accent, AppColors.isLight ? 0.10 : 0.12)!,
            AppColors.surface,
            AppColors.bg,
          ],
        ),
        border: Border(
          bottom: BorderSide(color: AppColors.accent.withValues(alpha: 0.32)),
        ),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          _TopIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: ArbStrings.ui_278,
            onTap: _confirmExit,
          ),
          Expanded(child: _buildScoreboard(c)),
          SizedBox(width: narrow ? 4 : 6),
          Container(
            constraints: BoxConstraints(minWidth: narrow ? 56 : 70),
            padding: EdgeInsets.symmetric(horizontal: narrow ? 5 : 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: c.progressListenable,
                  builder: (context, _, _) => Text(
                    c.clockLabel,
                    style: TextStyle(fontSize: narrow ? 13.5 : 15, fontWeight: FontWeight.w900, height: 1.0),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  _phaseLabel(c),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: narrow ? 8 : 9,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreboard(MatchFlowController c) {
    final narrow = useNarrowLayout(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: _TeamTag(
            club: _homeClub,
            isUser: c.userIsHome,
            alignEnd: true,
          ),
        ),
        SizedBox(width: narrow ? 3 : 6),
        Container(
          padding: EdgeInsets.symmetric(horizontal: narrow ? 8 : 11, vertical: 3),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.surfaceHigh,
                Color.lerp(AppColors.bg, AppColors.accent, AppColors.isLight ? 0.08 : 0.12)!,
              ],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
            boxShadow: AppShadows.glow(null, 0.18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey('${c.homeScore}:${c.awayScore}'),
                tween: Tween(begin: 0.0, end: 1.0),
                duration: MotionScope.reduceMotionOf(context) ? Duration.zero : AppMotion.normal,
                curve: AppMotion.curve,
                builder: (context, value, child) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0014)
                    ..rotateY((1 - value) * math.pi),
                  child: child,
                ),
                child: Text(
                  '${c.homeScore} : ${c.awayScore}',
                  style: AppTypography.scoreboard.copyWith(
                    fontSize: narrow ? 15 : 17,
                    color: AppColors.text,
                  ),
                ),
              ),
              if (c.shootoutHome != null && c.shootoutAway != null)
                Text(
                  ArbStrings.ui_954(c.shootoutHome, c.shootoutAway).trim(),
                  key: const ValueKey('live-scoreboard-shootout'),
                  style: TextStyle(
                    fontSize: narrow ? 9 : 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                    height: 1.0,
                  ),
                ),
              const SizedBox(height: 2),
              SizedBox(
                width: narrow ? 64 : 86,
                child: MomentumBar(value: _matchMomentum(c), height: 2),
              ),
            ],
          ),
        ),
        SizedBox(width: narrow ? 3 : 6),
        Flexible(
          child: _TeamTag(
            club: _awayClub,
            isUser: !c.userIsHome,
            alignEnd: false,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Поле
  // ---------------------------------------------------------------------------

  Widget _buildPitchView(MatchPlayback c, {required bool minimal}) {
    final zones = minimal ? false : _showZones;
    final followingPlayer = c is MatchFlowController && c.isPlayerMatch;
    return Pitch3DView(
      controller: c,
      homeClub: _homeClub,
      awayClub: _awayClub,
      showZones: zones,
      cameraMode: MatchViewSettingsController.instance.cameraMode,
      minimal: minimal,
      sceneSeed: widget.fixture.id,
      showTactical: !minimal && _showTactical,
      focusPlayerId: followingPlayer ? c.career.careerPlayerId : null,
      controlledId: followingPlayer ? c.career.careerPlayerId : null,
      manualControls: c is MatchFlowController && _playerControlsEnabled(c),
      disableGestures: followingPlayer && c.manualPlayerOnPitch,
    );
  }

  bool _playerControlsEnabled(MatchFlowController c) {
    return widget.career.isPlayerCareer &&
        !_benchWaiting &&
        !_controller.isPaused &&
        !_controller.isWaitingForUser &&
        _controller.phase != MatchPhase.halfTime &&
        _controller.phase != MatchPhase.finished &&
        !_dialogOpen &&
        _miniReplay == null &&
        _controller.manualPlayerOnPitch;
  }

  Widget _buildPlayerControls(MatchFlowController c) {
    if (!widget.career.isPlayerCareer) return const SizedBox.shrink();
    return PlayerMatchControls(
      controller: c,
      enabled: _playerControlsEnabled(c),
      disabledMessage: _benchWaiting ? ArbStrings.playerMatchBenchWaiting : null,
      onSkipToEntry: c.manualPlayerOnBench && !_benchWaiting ? _skipToPlayerEntry : null,
      onFinishMatch: c.manualPlayerOnPitch ? null : () => c.skipToEnd(),
      onWatch: () => c.resume(),
    );
  }

  String _playerStatusLabel(MatchFlowController c) {
    if (c.manualPlayerOnPitch) return ArbStrings.playerMatchOnPitch;
    if (c.manualPlayerOnBench) return ArbStrings.playerMatchBenchWaiting;
    if (c.manualPlayerAppeared) {
      return switch (c.manualPlayerExitReason) {
        'red' => ArbStrings.playerMatchRedCard,
        'injured' => ArbStrings.playerMatchInjured,
        'substituted' => ArbStrings.playerMatchSubbedOff,
        _ => ArbStrings.playerMatchBenchNotUsed,
      };
    }
    return ArbStrings.playerMatchOutOfSquad;
  }

  void _startMiniReplay({bool auto = false}) {
    if (_miniReplay != null || _dialogOpen) return;
    final frames = _controller.recentReplayFrames(2);
    if (frames.isEmpty) return;
    final replay = MatchReplayController(
      frames: frames,
      userClub: _controller.userClub,
      firstHalfEnd: 45 * 60 + _controller.session.firstHalfStoppageSeconds,
      homeClubId: _controller.session.homeClub.id,
      awayClubId: _controller.session.awayClub.id,
    );
    replay.setSpeed(0.5);
    _miniReplayAuto = auto;
    _controller.pushMenuPause();
    setState(() => _miniReplay = replay);
    if (auto) {
      replay.addListener(_maybeAutoCloseMiniReplay);
    }
    replay.play();
  }

  void _maybeAutoCloseMiniReplay() {
    if (!_miniReplayAuto || _miniReplay == null) return;
    if (_miniReplay!.isPlaying) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_miniReplayAuto) return;
      if (_miniReplay != null && !_miniReplay!.isPlaying) {
        _closeMiniReplay();
      }
    });
  }

  void _closeMiniReplay() {
    final replay = _miniReplay;
    if (replay == null) return;
    replay.removeListener(_maybeAutoCloseMiniReplay);
    replay.dispose();
    _miniReplay = null;
    _miniReplayAuto = false;
    _lastReplayAutoCount = _controller.replayFrameCount;
    _controller.popMenuPause();
    if (mounted) setState(() {});
  }

  Widget _buildMiniReplayOverlay(MatchReplayController replay) {
    return Stack(
      key: const ValueKey('pitch-mini-replay'),
      fit: StackFit.expand,
      children: [
        _buildPitchView(replay, minimal: true),
        Positioned(
          left: 8,
          top: 8,
          child: IgnorePointer(
            child: Container(
              key: ValueKey(
                _miniReplayAuto ? 'pitch-mini-replay-auto' : 'pitch-mini-replay-badge',
              ),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.replay_rounded, size: 13, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    ArbStrings.matchMiniReplay,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: 6,
          top: 6,
          child: Tooltip(
            message: ArbStrings.matchMiniReplayClose,
            child: InkWell(
              key: const ValueKey('pitch-mini-replay-close'),
              onTap: _closeMiniReplay,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 28,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: replay,
              builder: (context, _) {
                final total = math.max(1, replay.frameCount);
                final value = ((replay.frameIndex + replay.progress) / total)
                    .clamp(0.0, 1.0)
                    .toDouble();
                return ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 4,
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                    color: AppColors.accent,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPitchPanel(MatchFlowController c) {
    final phone = usePhoneLayout(context);
    return Padding(
      padding: phone ? const EdgeInsets.fromLTRB(5, 5, 5, 3) : const EdgeInsets.fromLTRB(6, 6, 3, 6),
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
            if (_miniReplay != null)
              _buildMiniReplayOverlay(_miniReplay!)
            else ...[
              _buildPitchView(c, minimal: false),
              if (widget.career.isPlayerCareer)
                Positioned.fill(child: _buildPlayerControls(c)),
            ],
            if (_miniReplay == null)
              Positioned(
                right: 6,
                top: 6,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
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
                      key: const ValueKey('pitch-tactical-toggle'),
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
                    message: ArbStrings.matchMiniReplay,
                    child: InkWell(
                      key: const ValueKey('pitch-mini-replay-button'),
                      onTap: () => _startMiniReplay(),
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
                          Icons.replay_rounded,
                          size: 15,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Tooltip(
                    message: ArbStrings.matchFullscreenEnter,
                    child: InkWell(
                      key: const ValueKey('pitch-fullscreen-button'),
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

  // ---------------------------------------------------------------------------
  // Правая панель
  // ---------------------------------------------------------------------------

  Widget _buildSidePanel(BuildContext context, MatchFlowController c) {
    final snap = c.snapshot;
    final waitingHalf = c.phase == MatchPhase.halfTime && c.isWaitingForUser;
    final finished = c.phase == MatchPhase.finished;
    Widget content;
    if (waitingHalf) {
      content = _buildHalfTimePanel(c, snap);
    } else if (finished) {
      content = _buildFullTimePanel(c, snap);
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.career.isPlayerCareer) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final buttonWidth = math.max(1.0, (constraints.maxWidth - 6) / 2);
                return Row(
                  children: [
                    SizedBox(
                      width: buttonWidth,
                      child: _SideActionButton(
                        label: ArbStrings.ui_280,
                        icon: Icons.tune_rounded,
                        onTap: _openTactics,
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: buttonWidth,
                      child: _SideActionButton(
                        label: ArbStrings.ui_281,
                        icon: Icons.swap_horiz_rounded,
                        onTap: snap.userSubsRemaining > 0 && (c.userIsHome ? snap.homeBench : snap.awayBench).isNotEmpty
                            ? _openSubstitutions
                            : null,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 5),
          ],
          if (!widget.career.isPlayerCareer &&
              c.activeAssistantAlert != null &&
              _tab != 3) ...[
            _buildAssistantBanner(c, c.activeAssistantAlert!),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              _SideTab(label: ArbStrings.ui_282, selected: _tab == 0, onTap: () => _selectTab(0)),
              _SideTab(label: ArbStrings.ui_283, selected: _tab == 1, onTap: () => _selectTab(1)),
              _SideTab(label: ArbStrings.ui_284, selected: _tab == 2, onTap: () => _selectTab(2)),
              if (!widget.career.isPlayerCareer)
                _SideTab(
                  label: ArbStrings.ui_285,
                  selected: _tab == 3,
                  onTap: () => _selectTab(3),
                  badge: c.assistantUnreadCount,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: switch (widget.career.isPlayerCareer && _tab == 3 ? 0 : _tab) {
              0 => _buildFeed(c),
              1 => _buildLiveAnalysis(c),
              2 => _buildSquad(c, snap),
              _ => _buildAssistantTab(c),
            },
          ),
        ],
      );
    }
    final phone = usePhoneLayout(context);
    return Padding(
      padding: phone ? const EdgeInsets.fromLTRB(5, 2, 5, 5) : const EdgeInsets.fromLTRB(3, 6, 6, 6),
      child: Container(
        padding: EdgeInsets.all(phone ? 7 : 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: content,
      ),
    );
  }

  Widget _buildAssistantBanner(MatchFlowController c, AssistantRecommendation alert) {
    final accent = alert.severity == AssistantSeverity.urgent
        ? AppColors.danger
        : (alert.severity == AssistantSeverity.important ? AppColors.warning : AppColors.accent);
    return Container(
      key: const ValueKey('assistant-alert-banner'),
      padding: const EdgeInsets.fromLTRB(6, 4, 5, 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(
            alert.severity == AssistantSeverity.urgent
                ? Icons.warning_amber_rounded
                : (alert.severity == AssistantSeverity.important ? Icons.lightbulb_rounded : Icons.info_outline_rounded),
            size: 15,
            color: accent,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              alert.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: accent == AppColors.textMuted ? AppColors.text : accent),
            ),
          ),
          TextButton(
            key: const ValueKey('assistant-banner-open'),
            onPressed: () => _selectTab(3),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 26),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(ArbStrings.ui_286, style: TextStyle(fontSize: 10)),
          ),
          if (!widget.career.isPlayerCareer &&
              (alert.severity == AssistantSeverity.important || alert.severity == AssistantSeverity.urgent))
            SizedBox(
              height: 26,
              child: FilledButton(
                key: const ValueKey('assistant-banner-apply'),
                onPressed: () => _confirmAssistantAction(c, alert, alert.primary),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 26),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 10)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFeed(MatchFlowController c) {
    final feed = c.feed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ArbStrings.ui_288,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: feed.isEmpty
              ? Center(
                  child: Text(ArbStrings.ui_289, style: TextStyle(fontSize: 10.5, color: AppColors.textDim)),
                )
              : ListView.builder(
                  controller: _feedScroll,
                  padding: EdgeInsets.zero,
                  itemCount: feed.length,
                  itemBuilder: (context, index) => _FeedTile(entry: feed[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildLiveAnalysis(MatchFlowController c) {
    final snap = c.snapshot;
    final home = snap.homeMetrics;
    final away = snap.awayMetrics;
    final rows = liveAnalysisRows(snap);
    final highlightCorridor = switch (_analysisHighlight) {
      EvaluationMetric.opponentCentralEntries || EvaluationMetric.ownCentralEntries => 1,
      EvaluationMetric.opponentLeftEntries || EvaluationMetric.ownLeftEntries => 0,
      EvaluationMetric.opponentRightEntries || EvaluationMetric.ownRightEntries => 2,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ArbStrings.ui_990((_homeClub.shortName), (_awayClub.shortName)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              for (final row in rows)
                Container(
                  key: ValueKey('analysis-row-${row.key}'),
                  margin: const EdgeInsets.only(bottom: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: _analysisRowHighlighted(row.key) ? AppColors.accent.withValues(alpha: 0.14) : null,
                    borderRadius: BorderRadius.circular(6),
                    border: _analysisRowHighlighted(row.key)
                        ? Border.all(color: AppColors.accent.withValues(alpha: 0.55))
                        : null,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 36,
                        child: Text(row.home, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
                      ),
                      Expanded(
                        child: Text(
                          row.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.1),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: Text(
                          row.away,
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              _buildActivityMap(home, away, highlightCorridor),
              const SizedBox(height: 2),
              Text(
                ArbStrings.ui_290,
                style: TextStyle(fontSize: 9.5, color: AppColors.textDim, height: 1.2),
              ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  bool _analysisRowHighlighted(String key) {
    final m = _analysisHighlight;
    if (m == null) return false;
    return switch (key) {
      'xg' => m == EvaluationMetric.ownXg || m == EvaluationMetric.opponentXg,
      'shots' => m == EvaluationMetric.ownShots || m == EvaluationMetric.opponentShots,
      'entries_left' => m == EvaluationMetric.ownLeftEntries || m == EvaluationMetric.opponentLeftEntries,
      'entries_center' => m == EvaluationMetric.ownCentralEntries || m == EvaluationMetric.opponentCentralEntries,
      'entries_right' => m == EvaluationMetric.ownRightEntries || m == EvaluationMetric.opponentRightEntries,
      'turnovers' => m == EvaluationMetric.ownBuildUpTurnovers,
      'fouls' => m == EvaluationMetric.ownFouls,
      'energy' => m == EvaluationMetric.teamEnergy,
      _ => false,
    };
  }

  Widget _buildActivityMap(TeamLiveMetrics home, TeamLiveMetrics away, int? highlightCorridor) {
    const channels = [
      PitchChannel.leftFlank,
      PitchChannel.leftHalfSpace,
      PitchChannel.center,
      PitchChannel.rightHalfSpace,
      PitchChannel.rightFlank,
    ];
    const corridorOfChannel = [0, 0, 1, 2, 2];
    // Активность соперника по каналам в финальной трети; средняя и своя —
    // та же пропорция с ослаблением, чтобы сетка читалась как 5×3.
    final oppEntries = [
      for (final ch in channels) away.finalThirdEntriesByChannel[ch] ?? 0,
    ];
    final maxEntries = oppEntries.fold<int>(0, math.max);
    final homeEntries = [
      for (final ch in channels) home.finalThirdEntriesByChannel[ch] ?? 0,
    ];
    final homeMax = homeEntries.fold<int>(0, math.max);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ArbStrings.ui_291,
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
          ),
          const SizedBox(height: 3),
          for (var third = 0; third < 3; third++)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  SizedBox(
                    width: 46,
                    child: Text(
                      third == 0 ? ArbStrings.ui_292 : (third == 1 ? ArbStrings.ui_149 : ArbStrings.ui_293),
                      style: TextStyle(fontSize: 9, color: AppColors.textDim),
                    ),
                  ),
                  for (var ch = 0; ch < 5; ch++)
                    Expanded(
                      child: Container(
                        height: 13,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: _activityColor(third, ch, oppEntries[ch], maxEntries, highlightCorridor, corridorOfChannel),
                          borderRadius: BorderRadius.circular(3),
                          border: highlightCorridor != null && corridorOfChannel[ch] == highlightCorridor
                              ? Border.all(color: AppColors.accent, width: 1.2)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 2),
          Text(
            maxEntries > 0
                ? ArbStrings.ui_991((corridorLabelRu(oppEntries.indexOf(maxEntries))), (oppEntries[maxEntries == 0 ? 0 : oppEntries.indexOf(maxEntries)]))
                : ArbStrings.ui_294,
            style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
          ),
          if (homeMax > 0)
            Text(
              ArbStrings.ui_992((corridorLabelRu(homeEntries.indexOf(homeMax)))),
              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, height: 1.2),
            ),
        ],
      ),
    );
  }

  Color _activityColor(
    int third,
    int ch,
    int entries,
    int maxEntries,
    int? highlightCorridor,
    List<int> corridorOfChannel,
  ) {
    final base = maxEntries <= 0 ? 0.0 : entries / maxEntries;
    final strength = switch (third) {
      0 => base * 0.55,
      1 => base * 0.28,
      _ => base * 0.12,
    };
    final highlighted = highlightCorridor != null && corridorOfChannel[ch] == highlightCorridor;
    return AppColors.warning.withValues(alpha: (0.06 + strength * (highlighted ? 0.75 : 0.55)).clamp(0.0, 0.85));
  }

  Widget _buildSquad(MatchFlowController c, MatchSnapshot snap) {
    final isHome = c.userIsHome;
    final players = isHome ? snap.homePlayers : snap.awayPlayers;
    final formation = snap.userFormation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ArbStrings.ui_993((formation), (5 - snap.userSubsRemaining)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.textMuted),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: players.length,
            itemBuilder: (context, index) {
              final p = players[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 1.5),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        positionLabel(p.slot),
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        p.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (p.yellowCards > 0) Padding(
                      padding: EdgeInsets.only(right: 3),
                      child: Icon(Icons.square_rounded, size: 7, color: AppColors.gold),
                    ),
                    SizedBox(
                      width: 42,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: (p.energy / 100.0).clamp(0.0, 1.0),
                          minHeight: 4,
                          backgroundColor: AppColors.surfaceHigh,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            p.energy < 35
                                ? AppColors.danger
                                : p.energy < 60
                                    ? AppColors.warning
                                    : AppColors.accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${p.energy.round()}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: p.energy < 60 ? AppColors.warning : AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Помощник
  // ---------------------------------------------------------------------------

  Widget _buildAssistantTab(MatchFlowController c) {
    final messages = c.assistantMessages;
    final pending = c.pendingAssistantEvaluation;
    final canManual = c.isPaused || c.phase == MatchPhase.halfTime;
    final activeAlert = c.activeAssistantAlert;
    AssistantMessage? pinnedAlert;
    if (activeAlert != null) {
      for (final message in messages.reversed) {
        if (message.kind == AssistantMessageKind.alert && message.recommendation?.id == activeAlert.id) {
          pinnedAlert = message;
          break;
        }
      }
    }
    final listMessages = pinnedAlert == null
        ? messages
        : messages.where((m) => !identical(m, pinnedAlert)).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 28,
                child: OutlinedButton(
                  key: const ValueKey('assistant-manual-review'),
                  onPressed: canManual ? () => _runManualReview(c) : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(ArbStrings.ui_295, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10)),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: InkWell(
                key: const ValueKey('auto-pause-important-toggle'),
                onTap: () => c.setAutoPauseOnImportant(!c.autoPauseOnImportant),
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: c.autoPauseOnImportant ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: c.autoPauseOnImportant ? AppColors.accent : AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        c.autoPauseOnImportant ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                        size: 14,
                        color: c.autoPauseOnImportant ? AppColors.accent : AppColors.textMuted,
                      ),
                      const SizedBox(width: 2),
                      const Flexible(
                        child: Text(
                          ArbStrings.ui_296,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (pending != null)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.teal.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.teal.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.hourglass_top_rounded, size: 13, color: AppColors.teal),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${ArbStrings.ui_1269}${pending.startMinute}\'–${pending.endMinute}\'',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.3, color: AppColors.teal),
                      ),
                      Text(
                        '${pending.actionTitle} · ${pending.metricLabel}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: AppColors.text, height: 1.18),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (pinnedAlert != null) _assistantCard(c, pinnedAlert),
              if (listMessages.isEmpty && pinnedAlert == null)
                Padding(
                  padding: EdgeInsets.all(10),
                  child: Text(
                    ArbStrings.ui_297,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.3),
                  ),
                )
              else
                for (final message in listMessages.reversed) _assistantCard(c, message),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _runManualReview(MatchFlowController c) async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    final review = c.manualAssistantReview();
    if (!mounted) {
      _dialogOpen = false;
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(review.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Text(review.body, style: TextStyle(fontSize: 11, height: 1.35, color: AppColors.text)),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(ArbStrings.ui_298),
          ),
        ],
      ),
    );
    _dialogOpen = false;
  }

  Widget _assistantCard(MatchFlowController c, AssistantMessage message) {
    final recommendation = message.recommendation;
    final active = recommendation != null && c.activeAssistantAlert?.id == recommendation.id;
    if (message.kind == AssistantMessageKind.alert) {
      final color = message.severity == AssistantSeverity.urgent
          ? AppColors.danger
          : (message.severity == AssistantSeverity.important ? AppColors.warning : AppColors.accent);
      return Container(
        key: ValueKey('assistant-message-${message.id}'),
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? color.withValues(alpha: 0.5) : color.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  message.severity == AssistantSeverity.urgent
                      ? Icons.warning_amber_rounded
                      : (message.severity == AssistantSeverity.important ? Icons.lightbulb_rounded : Icons.info_outline_rounded),
                  size: 14,
                  color: color,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    message.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.2, fontWeight: FontWeight.w900, color: color == AppColors.textMuted ? AppColors.text : color),
                  ),
                ),
                _minuteChip(message.minute),
              ],
            ),
            if (message.evidence != null) ...[
              const SizedBox(height: 2),
              Text(
                '${ArbStrings.ui_1270}${message.minute}\'): ${message.evidence}',
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1.2),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              message.body,
              style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22),
            ),
            if (!widget.career.isPlayerCareer && recommendation != null && active) ...[
              const SizedBox(height: 5),
              _assistantActionBlock(
                c,
                recommendation,
                recommendation.primary,
                primary: true,
              ),
              if (recommendation.alternative != null) ...[
                const SizedBox(height: 4),
                _assistantActionBlock(
                  c,
                  recommendation,
                  recommendation.alternative!,
                  primary: false,
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey('assistant-show-in-analysis'),
                        onPressed: () => _showInAnalysis(recommendation.primary),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(0, 26),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          ArbStrings.ui_299,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    key: const ValueKey('assistant-dismiss'),
                    onTap: c.dismissAssistantAlert,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                      child: Text(ArbStrings.later, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.textMuted)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    }

    // Вердикт или информационное сообщение.
    final verdict = message.verdict;
    final (icon, color) = switch (verdict) {
      AssistantVerdict.worked => (Icons.check_circle_rounded, AppColors.accent),
      AssistantVerdict.partial => (Icons.timelapse_rounded, AppColors.warning),
      AssistantVerdict.noEffect => (Icons.cancel_rounded, AppColors.warning),
      AssistantVerdict.worse => (Icons.trending_down_rounded, AppColors.danger),
      AssistantVerdict.reset => (Icons.restart_alt_rounded, AppColors.textMuted),
      AssistantVerdict.insufficient => (Icons.hourglass_empty_rounded, AppColors.teal),
      _ => (Icons.info_outline_rounded, AppColors.teal),
    };
    return Container(
      key: ValueKey('assistant-message-${message.id}'),
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.fromLTRB(7, 5, 7, 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  message.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color == AppColors.textMuted ? AppColors.text : color, height: 1.12),
                ),
              ),
              _minuteChip(message.minute),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            message.body,
            style: TextStyle(fontSize: 10, color: AppColors.text, height: 1.22),
          ),
        ],
      ),
    );
  }

  Widget _minuteChip(int minute) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$minute\'',
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.textMuted, height: 1.0),
      ),
    );
  }

  Widget _assistantActionBlock(
    MatchFlowController c,
    AssistantRecommendation recommendation,
    AssistantAction action, {
    required bool primary,
  }) {
    final button = SizedBox(
      height: 28,
      child: primary
          ? FilledButton(
              key: const ValueKey('assistant-apply-primary'),
              onPressed: () => _confirmAssistantAction(c, recommendation, action),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 10)),
            )
          : OutlinedButton(
              key: const ValueKey('assistant-apply-alternative'),
              onPressed: () => _confirmAssistantAction(c, recommendation, action),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.text,
                side: BorderSide(color: AppColors.border),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 10)),
            ),
    );
    // Альтернатива показывается одной компактной строкой, чтобы карточка
    // помещалась в боковой панели небольших телефонов; подробности — в подтверждении.
    if (!primary) {
      return Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 5, 3),
        decoration: BoxDecoration(
          color: AppColors.bg.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ArbStrings.ui_994((action.title)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, height: 1.15),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    action.expertEstimate
                        ? ArbStrings.ui_995((action.changes.join(' · ')))
                        : '${action.expectedEffect ?? ''} ${action.changes.join(' · ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: AppColors.teal, height: 1.15),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            button,
          ],
        ),
      );
    }
    return Tooltip(
      message: '${action.rationale}\n\n${action.changes.join('\n')}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 6, 4),
        decoration: BoxDecoration(
          color: AppColors.bg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ArbStrings.ui_300,
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.accent),
                  ),
                ),
                button,
              ],
            ),
            const SizedBox(height: 1),
            Text(
              action.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.15),
            ),
            const SizedBox(height: 1),
            Text(
              action.changes.join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w700, color: AppColors.accent, height: 1.16),
            ),
            if (action.expectedEffect != null) ...[
              const SizedBox(height: 2),
              Text(
                action.expectedEffect!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: AppColors.teal, height: 1.18),
              ),
            ],
            if (action.riskSummary != null) ...[
              const SizedBox(height: 1),
              Text(
                action.riskSummary!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9.5, color: AppColors.warning, height: 1.18),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAssistantAction(
    MatchFlowController c,
    AssistantRecommendation recommendation,
    AssistantAction action,
  ) async {
    if (widget.career.isPlayerCareer) return;
    if (_dialogOpen) return;
    _dialogOpen = true;
    c.pushMenuPause();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(action.title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, height: 1.15)),
        content: SizedBox(
          width: 350,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(action.rationale, style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.3)),
                const SizedBox(height: 7),
                Text(
                  ArbStrings.ui_301,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                ),
                const SizedBox(height: 3),
                for (final change in action.changes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text('• $change', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.accent)),
                  ),
                if (action.expectedEffect != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    ArbStrings.ui_302,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    action.expertEstimate ? action.expectedEffect! : action.expectedEffect!,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.teal, height: 1.25),
                  ),
                ],
                if (action.riskSummary != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    ArbStrings.ui_303,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(action.riskSummary!, style: TextStyle(fontSize: 11.5, color: AppColors.warning, height: 1.25)),
                ],
                const SizedBox(height: 6),
                Text(
                  ArbStrings.ui_996((action.evaluation.windowMinutes), (action.evaluation.metricLabel)),
                  style: TextStyle(fontSize: 10.5, color: AppColors.textDim, height: 1.25),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(ArbStrings.cancel, style: TextStyle(fontSize: 12)),
          ),
          FilledButton(
            key: const ValueKey('confirm-assistant-action'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
    c.popMenuPause();
    _dialogOpen = false;
    if (confirm == true && mounted) {
      c.applyAssistantAction(recommendation, action);
    }
  }

  // ---------------------------------------------------------------------------
  // Перерыв и финальный свисток
  // ---------------------------------------------------------------------------

  Widget _buildHalfTimePanel(MatchFlowController c, MatchSnapshot snap) {
    final summary = c.halfTimeSummary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                ArbStrings.ui_304,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.0, color: AppColors.accent),
              ),
            ),
            if (!widget.career.isPlayerCareer)
              Flexible(
                child: TextButton(
                  key: const ValueKey('halftime-manual-review'),
                  onPressed: () => _runManualReview(c),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 26),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(ArbStrings.ui_305, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10)),
                ),
              ),
            const SizedBox(width: 2),
            Text(c.clockLabel, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
          ],
        ),
        Center(
          child: Text(
            '${_homeClub.shortName}  ${c.homeScore} — ${c.awayScore}  ${_awayClub.shortName}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          ),
        ),
        if (summary != null) ...[
          const SizedBox(height: 4),
          DualBar(
            leftValue: summary.userXg,
            rightValue: summary.opponentXg,
            leftLabel: '${_homeClub.shortName} xG ${formatMetricNumber(summary.userXg)}',
            rightLabel: '${_awayClub.shortName} xG ${formatMetricNumber(summary.opponentXg)}',
            leftColor: AppColors.accent,
            rightColor: AppColors.warning,
            height: 5,
          ),
          const SizedBox(height: 4),
          _corridorBoard(summary.opponentEntriesByCorridor),
        ],
        const SizedBox(height: 3),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (summary != null) ...[
                  _halftimeLine(
                    ArbStrings.ui_997((formatMetricNumber(summary.userXg)), (formatMetricNumber(summary.opponentXg)), (summary.userShots), (summary.userShotsOnTarget), (summary.opponentShots), (summary.opponentShotsOnTarget), (summary.userPossessionPct)),
                  ),
                  _halftimeLine(
                    ArbStrings.ui_998((summary.opponentEntriesByCorridor.join('/')), (summary.ownTurnoversOwnThird)),
                  ),
                  if (summary.tiredPlayers.isNotEmpty)
                    _halftimeLine(ArbStrings.ui_999((summary.tiredPlayers.join(', ')))),
                  if (summary.bookedPlayers.isNotEmpty)
                    _halftimeLine(ArbStrings.ui_1000((summary.bookedPlayers.join(', ')))),
                  if (summary.workedNotes.isNotEmpty)
                    _halftimeLine(ArbStrings.ui_1001((summary.workedNotes.join('; ')))),
                  for (final line in summary.comparisonLines) _halftimeLine(line),
                  if (!widget.career.isPlayerCareer && summary.suggestions.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      ArbStrings.ui_306,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.textMuted),
                    ),
                    for (var i = 0; i < summary.suggestions.length; i++)
                      Container(
                        margin: const EdgeInsets.only(top: 3),
                        padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceHigh,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              summary.suggestions[i].title,
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${summary.suggestions[i].primary.title}: ${summary.suggestions[i].primary.changes.join(' · ')}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: AppColors.accent, fontWeight: FontWeight.w600),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: SizedBox(
                                height: 26,
                                child: FilledButton(
                                  key: ValueKey('halftime-apply-$i'),
                                  onPressed: () => _confirmAssistantAction(
                                    c,
                                    summary.suggestions[i],
                                    summary.suggestions[i].primary,
                                  ),
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 9),
                                    minimumSize: const Size(0, 26),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 10)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ] else
                  Text(
                    ArbStrings.ui_307,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, height: 1.25),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (!widget.career.isPlayerCareer) ...[
          Row(
            children: [
              Expanded(child: _SideActionButton(label: ArbStrings.ui_280, icon: Icons.tune_rounded, onTap: _openTactics)),
              const SizedBox(width: 6),
              Expanded(
                child: _SideActionButton(
                  label: ArbStrings.ui_281,
                  icon: Icons.swap_horiz_rounded,
                  onTap: snap.userSubsRemaining > 0 && (c.userIsHome ? snap.homeBench : snap.awayBench).isNotEmpty
                      ? _openSubstitutions
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        SizedBox(
          height: 36,
          child: FilledButton.icon(
            key: const ValueKey('start-second-half'),
            onPressed: () {
              UiFeedback.instance.whistle();
              c.startSecondHalf();
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text(ArbStrings.ui_308, style: TextStyle(fontSize: 12.5)),
          ),
        ),
      ],
    );
  }

  Widget _halftimeLine(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Text(text, style: TextStyle(fontSize: 10.5, color: AppColors.text, height: 1.22)),
      );

  /// Мини-планшет зон входа соперника на перерыве: три коридора (левый,
  /// центр, правый), высота столбика — доля входов.
  Widget _corridorBoard(List<int> entries) {
    if (entries.length < 3) return const SizedBox.shrink();
    final maxValue = entries.reduce(math.max);
    final total = entries.fold<int>(0, (sum, value) => sum + value);
    if (total <= 0) return const SizedBox.shrink();
    return Semantics(
      label: entries.join(' '),
      excludeSemantics: true,
      child: SizedBox(
        height: 22,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: FractionallySizedBox(
                  heightFactor: (entries[i] / math.max(1, maxValue)).clamp(0.12, 1.0).toDouble(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          AppColors.warning.withValues(alpha: 0.35),
                          AppColors.warning.withValues(alpha: 0.8),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFullTimePanel(MatchFlowController c, MatchSnapshot snap) {
    final report = c.session.report;
    final changes = c.session.changes.length;
    final homeScore = report?.homeScore ?? c.homeScore;
    final awayScore = report?.awayScore ?? c.awayScore;
    final shootoutHome = report?.shootoutHome ?? c.shootoutHome;
    final shootoutAway = report?.shootoutAway ?? c.shootoutAway;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        Text(
          ArbStrings.ui_277,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.accent),
        ),
        const SizedBox(height: 5),
        Center(
          child: Text(
            '${_homeClub.shortName}  ${_scoreWithShootout(homeScore, awayScore, shootoutHome, shootoutAway)}  ${_awayClub.shortName}',
            key: const ValueKey('fulltime-score'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          changes == 0
              ? ArbStrings.ui_309
              : ArbStrings.ui_1002((changes), (pluralRu(changes, ArbStrings.ui_1224, ArbStrings.ui_1225, ArbStrings.ui_1224))),
          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: OutlinedButton.icon(
            key: const ValueKey('fulltime-review'),
            onPressed: report == null
                ? null
                : () => showMatchReportDialog(
                      context,
                      data: widget.data,
                      report: report,
                      userClubId: widget.career.clubId,
                      attendance: MatchdayEngine.attendanceFor(
                        data: widget.data,
                        state: widget.career,
                        homeClubId: report.homeClubId,
                        fixtureId: report.fixtureId,
                      ),
                    ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.insights_rounded, size: 15),
            label: const Text(ArbStrings.ui_310, style: TextStyle(fontSize: 11.5)),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 32,
          child: OutlinedButton.icon(
            key: const ValueKey('fulltime-replay'),
            onPressed: c.replayFrameCount == 0 ? null : _openReplay,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.replay_rounded, size: 15),
            label: const Text(ArbStrings.ui_311, style: TextStyle(fontSize: 11.5)),
          ),
        ),
              ],
            ),
          ),
        ),
        if (!widget.career.isPlayerCareer) ...[
          const SizedBox(height: 4),
          InkWell(
            key: const ValueKey('save-plan-toggle'),
            onTap: () => setState(() => _saveTactics = !_saveTactics),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: _saveTactics ? AppColors.accent : AppColors.surfaceHigh,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: _saveTactics ? AppColors.accent : AppColors.border),
                    ),
                    child: _saveTactics ? Icon(Icons.check_rounded, size: 14, color: AppColors.onAccent) : null,
                  ),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Text(
                      ArbStrings.ui_312,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, height: 1.15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 6),
        SizedBox(
          height: 36,
          child: FilledButton.icon(
            key: const ValueKey('live-continue'),
            onPressed: report == null ? null : _finish,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.check_rounded, size: 17),
            label: const Text(ArbStrings.continueGame, style: TextStyle(fontSize: 12.5)),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Нижняя панель управления
  // ---------------------------------------------------------------------------

  Widget _buildTransportBar(MatchFlowController c) {
    if (c.isPlayerMatch) {
      return Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            _TransportButton(
              key: const ValueKey('player-transport-pause'),
              icon: c.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              label: c.isPaused ? ArbStrings.continueGame : ArbStrings.ui_313,
              onTap: c.togglePause,
              highlight: true,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _playerStatusLabel(c),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _TransportButton(
              icon: c.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              label: c.isPaused ? ArbStrings.continueGame : ArbStrings.ui_313,
              onTap: c.togglePause,
              highlight: true,
            ),
            const SizedBox(width: 4),
            _TransportButton(
              key: const ValueKey('transport-skip-match'),
              icon: Icons.done_all_rounded,
              label: ArbStrings.ui_316,
              onTap: c.skipToEnd,
            ),
            const SizedBox(width: 4),
            _TransportButton(
              icon: Icons.skip_next_rounded,
              label: ArbStrings.ui_314,
              onTap: c.skipToNextHighlight,
            ),
            const SizedBox(width: 4),
            _TransportButton(
              icon: Icons.fast_forward_rounded,
              label: ArbStrings.ui_315,
              onTap: c.skipCurrentHalf,
            ),
            const SizedBox(width: 8),
            for (final speed in MatchFlowController.availableSpeeds) ...[
              _SpeedChip(
                label: '${_speedLabel(speed)}×',
                selected: c.speed == speed,
                onTap: () => c.setSpeed(speed),
              ),
              const SizedBox(width: 3),
            ],
            if (c.isSkipping) ...[
              const SizedBox(width: 8),
              SizedBox(
                key: const ValueKey('skip-progress'),
                width: 90,
                child: LinearProgressIndicator(
                  value: c.skipProgress,
                  minHeight: 6,
                  backgroundColor: AppColors.surfaceHigher,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 4),
              TextButton(
                key: const ValueKey('skip-cancel'),
                onPressed: c.cancelSkip,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(ArbStrings.skipCancel, style: TextStyle(fontSize: 10)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Действия
  // ---------------------------------------------------------------------------

  Future<void> _openTactics() async {
    if (widget.career.isPlayerCareer) return;
    if (_dialogOpen || _controller.phase == MatchPhase.finished) return;
    _dialogOpen = true;
    _controller.pushMenuPause();
    final orders = await showDialog<CoachOrders>(
      context: context,
      builder: (_) => InMatchTacticsDialog(
        initial: _controller.snapshot,
        club: _controller.userClub,
        data: widget.data,
        career: widget.career,
        userIsHome: _controller.userIsHome,
      ),
    );
    if (!mounted) return;
    _controller.popMenuPause();
    _dialogOpen = false;
    if (orders != null) _controller.applyOrders(orders);
  }

  Future<void> _openSubstitutions() async {
    if (widget.career.isPlayerCareer) return;
    if (_dialogOpen || _controller.phase == MatchPhase.finished) return;
    _dialogOpen = true;
    _controller.pushMenuPause();
    final orders = await showDialog<CoachOrders>(
      context: context,
      builder: (_) => InMatchSubstitutionDialog(
        initial: _controller.snapshot,
        userIsHome: _controller.userIsHome,
        club: _controller.userClub,
      ),
    );
    if (!mounted) return;
    _controller.popMenuPause();
    _dialogOpen = false;
    if (orders != null) _controller.applyOrders(orders);
  }

  Future<void> _confirmExit() async {
    if (_dialogOpen) return;
    _dialogOpen = true;
    _controller.pushMenuPause();
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(ArbStrings.ui_317, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        content: Text(
          ArbStrings.ui_318,
          style: TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.3),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(ArbStrings.ui_319),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(ArbStrings.ui_320),
          ),
        ],
      ),
    );
    if (!mounted) return;
    _controller.popMenuPause();
    _dialogOpen = false;
    if (leave == true) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openReplay() async {
    if (_dialogOpen) return;
    final frames = _controller.replayFrames;
    if (frames.isEmpty) return;
    _dialogOpen = true;
    await showMatchReplayScreen(
      context,
      frames: frames,
      homeClub: _homeClub,
      awayClub: _awayClub,
      userClub: _controller.userClub,
      firstHalfEnd: 45 * 60 + _controller.session.firstHalfStoppageSeconds,
    );
    if (mounted) _dialogOpen = false;
  }

  void _finish() {
    final report = _controller.session.report;
    if (report == null) return;
    var finalPlan = _controller.session.userCurrentPlan;
    // Если команда заканчивала матч в меньшинстве, для сохранения основной
    // тактики не фиксируем неполный состав — при следующем матче его подберёт
    // резолвер с учётом доступных игроков.
    if (finalPlan.lineup.length != 11) {
      finalPlan = finalPlan.copyWith(lineup: const []);
    }
    Navigator.of(context).pop(LiveMatchResult(
      report: report,
      finalPlan: finalPlan,
      saveTactics: widget.career.isPlayerCareer ? false : _saveTactics,
    ));
  }
}

// ---------------------------------------------------------------------------
// Вспомогательные виджеты экрана
// ---------------------------------------------------------------------------

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 17, color: AppColors.text),
        ),
      ),
    );
  }
}

class _TeamTag extends StatelessWidget {
  const _TeamTag({required this.club, required this.isUser, required this.alignEnd});

  final Club club;
  final bool isUser;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final narrow = useNarrowLayout(context);
    final color = colorFromHex(club.colors.primary);
    final dot = Container(
      width: narrow ? 6 : 9,
      height: narrow ? 6 : 9,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: colorFromHex(club.colors.secondary), width: narrow ? 1 : 1.2),
      ),
    );
    final name = Flexible(
      child: Text(
        club.shortName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: narrow ? 10.5 : 11.5,
          fontWeight: isUser ? FontWeight.w900 : FontWeight.w600,
          color: isUser ? AppColors.text : AppColors.textMuted,
        ),
      ),
    );
    final userBadge = isUser && !narrow
        ? Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              ArbStrings.ui_321,
              style: TextStyle(fontSize: 7, fontWeight: FontWeight.w900, color: AppColors.onAccent, height: 1.0),
            ),
          )
        : const SizedBox.shrink();
    final children = alignEnd ? [name, userBadge, dot] : [dot, userBadge, name];
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: children,
    );
  }
}

class _SideActionButton extends StatelessWidget {
  const _SideActionButton({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: enabled ? AppColors.accent : AppColors.textDim),
              const SizedBox(width: 3),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: enabled ? AppColors.text : AppColors.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideTab extends StatelessWidget {
  const _SideTab({required this.label, required this.selected, required this.onTap, this.badge = 0});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accent.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                    color: selected ? AppColors.accent : AppColors.textMuted,
                  ),
                ),
              ),
              if (badge > 0) ...[
                const SizedBox(width: 2),
                Container(
                  constraints: const BoxConstraints(minWidth: 11),
                  height: 11,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: AppColors.warning,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badge > 9 ? '9+' : '$badge',
                    style: TextStyle(fontSize: 6.8, fontWeight: FontWeight.w900, color: AppColors.onAccent, height: 1.0),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TransportButton extends StatelessWidget {
  const _TransportButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: highlight ? AppColors.accent : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: highlight ? AppColors.accent : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: highlight ? AppColors.onAccent : AppColors.textMuted),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: highlight ? AppColors.onAccent : AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: 30,
        constraints: const BoxConstraints(minWidth: 34),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _FeedTile extends StatelessWidget {
  const _FeedTile({required this.entry});

  final FeedEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry.event;
    Color? background;
    Color textColor = AppColors.text;
    FontWeight weight = FontWeight.w500;
    switch (e.type) {
      case BeatEventType.goal:
        background = AppColors.accent.withValues(alpha: 0.14);
        textColor = AppColors.accent;
        weight = FontWeight.w900;
        break;
      case BeatEventType.redCard:
        background = AppColors.danger.withValues(alpha: 0.14);
        textColor = AppColors.danger;
        weight = FontWeight.w800;
        break;
      case BeatEventType.yellowCard:
        textColor = AppColors.gold;
        weight = FontWeight.w700;
        break;
      case BeatEventType.substitution:
      case BeatEventType.tactical:
        background = AppColors.teal.withValues(alpha: 0.09);
        textColor = AppColors.teal;
        weight = FontWeight.w700;
        break;
      case BeatEventType.kickoff:
      case BeatEventType.halftime:
      case BeatEventType.fulltime:
        textColor = AppColors.textMuted;
        weight = FontWeight.w700;
        break;
      case BeatEventType.save:
      case BeatEventType.woodwork:
      case BeatEventType.miss:
      case BeatEventType.block:
        weight = FontWeight.w700;
        break;
      default:
        break;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: Text(
              entry.clockLabel,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textDim, height: 1.35),
            ),
          ),
          Expanded(
            child: Text(
              e.text,
              style: TextStyle(fontSize: 11, height: 1.25, color: textColor, fontWeight: weight),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Вспомогательные типы экрана
// ---------------------------------------------------------------------------

T? _firstOrNull<T>(Iterable<T> items) {
  for (final item in items) {
    return item;
  }
  return null;
}

class LiveAnalysisRow {
  const LiveAnalysisRow(this.key, this.label, this.home, this.away);

  final String key;
  final String label;
  final String home;
  final String away;
}

/// Строки вкладки «Анализ» строятся только из [MatchSnapshot] и его
/// [TeamLiveMetrics] — единого источника истины движка.
List<LiveAnalysisRow> liveAnalysisRows(MatchSnapshot snap) {
  final home = snap.homeMetrics;
  final away = snap.awayMetrics;
  final totalPossession = home.possessionSeconds + away.possessionSeconds;
  final homePoss = totalPossession <= 0 ? 0 : ((home.possessionSeconds / totalPossession) * 100).round();
  final awayPoss = totalPossession <= 0 ? 0 : 100 - homePoss;
  double avgEnergy(List<MatchPlayerInfo> players) {
    final outfield = players.where((p) => p.slot != 'GK').toList();
    if (outfield.isEmpty) return 0;
    return outfield.fold<double>(0, (s, p) => s + p.energy) / outfield.length;
  }

  return [
    LiveAnalysisRow('goals', ArbStrings.ui_322, '${home.goals}', '${away.goals}'),
    LiveAnalysisRow('xg', 'xG', formatMetricNumber(home.xg), formatMetricNumber(away.xg)),
    LiveAnalysisRow('shots', ArbStrings.ui_323, '${home.shots}', '${away.shots}'),
    LiveAnalysisRow('on_target', ArbStrings.ui_324, '${home.shotsOnTarget}', '${away.shotsOnTarget}'),
    LiveAnalysisRow('possession', ArbStrings.ui_325, '$homePoss%', '$awayPoss%'),
    LiveAnalysisRow('entries_left', ArbStrings.ui_326,
        '${home.corridorEntries(0)}', '${away.corridorEntries(0)}'),
    LiveAnalysisRow('entries_center', ArbStrings.ui_327,
        '${home.corridorEntries(1)}', '${away.corridorEntries(1)}'),
    LiveAnalysisRow('entries_right', ArbStrings.ui_328,
        '${home.corridorEntries(2)}', '${away.corridorEntries(2)}'),
    LiveAnalysisRow('turnovers', ArbStrings.ui_329, '${home.turnoversOwnThird}', '${away.turnoversOwnThird}'),
    LiveAnalysisRow('fouls', ArbStrings.ui_330, '${home.fouls}', '${away.fouls}'),
    LiveAnalysisRow('yellow', ArbStrings.ui_331, '${home.yellowCards}', '${away.yellowCards}'),
    LiveAnalysisRow('red', ArbStrings.ui_332, '${home.redCards}', '${away.redCards}'),
    LiveAnalysisRow('corners', ArbStrings.ui_333, '${home.corners}', '${away.corners}'),
    LiveAnalysisRow('energy', ArbStrings.ui_334, '${avgEnergy(snap.homePlayers).round()}%', '${avgEnergy(snap.awayPlayers).round()}%'),
  ];
}

// ---------------------------------------------------------------------------
// Диалог тактики по ходу матча
// ---------------------------------------------------------------------------

class InMatchTacticsDialog extends StatefulWidget {
  const InMatchTacticsDialog({
    super.key,
    required this.initial,
    required this.club,
    required this.data,
    required this.career,
    required this.userIsHome,
  });

  final MatchSnapshot initial;
  final Club club;
  final GameData data;
  final CareerState career;
  final bool userIsHome;

  @override
  State<InMatchTacticsDialog> createState() => _InMatchTacticsDialogState();
}

class _InMatchTacticsDialogState extends State<InMatchTacticsDialog> {
  late String _formation;
  late String _mentality;
  late int _pressing;
  late int _tempo;
  late int _width;
  late int _passingStyle;
  late int _defensiveLine;
  late String _attackFocus;
  late Map<String, PlayerDuty> _duties;
  late Map<String, List<PlayerInstruction>> _instructions;
  String? _selectedPlayerId;
  bool _showArrows = true;
  bool _showLinks = true;
  String? _comparisonKey;
  TacticalComparison? _comparisonResult;
  int _mobileTab = 0;

  String _planSignature(TacticalPlan plan) {
    final duties = plan.playerDuties.entries.map((entry) => '${entry.key}=${entry.value.key}').toList()..sort();
    return '${plan.formation}|${plan.mentality}|${plan.pressing}|${plan.tempo}|${plan.width}|'
        '${plan.passingStyle}|${plan.defensiveLine}|${plan.attackFocus}|${duties.join(';')}';
  }

  List<MatchPlayerInfo> get _userPlayers =>
      widget.userIsHome ? widget.initial.homePlayers : widget.initial.awayPlayers;

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    _formation = formationSlots.containsKey(s.userFormation) ? s.userFormation : '4-3-3';
    _mentality = mentalityKeys.contains(s.userMentality) ? s.userMentality : 'balanced';
    _pressing = s.userPressing.clamp(0, 2);
    _tempo = s.userTempo.clamp(0, 2);
    _width = s.userWidth.clamp(0, 2);
    _passingStyle = s.userPassingStyle.clamp(0, 2);
    _defensiveLine = s.userDefensiveLine.clamp(0, 2);
    _attackFocus = attackFocusKeys.contains(s.userAttackFocus) ? s.userAttackFocus : 'balanced';
    _duties = {for (final p in _userPlayers) p.playerId: p.duty};
    _instructions = {
      for (final p in _userPlayers)
        p.playerId: widget.career.playerInstructions[p.playerId] == null
            ? <PlayerInstruction>[]
            : List<PlayerInstruction>.of(widget.career.playerInstructions[p.playerId]!),
    };
    _selectedPlayerId = _userPlayers.isEmpty ? null : _userPlayers.first.playerId;
  }

  TacticalPlan _basePlan() {
    final s = widget.initial;
    final base = _plan(
      formation: formationSlots.containsKey(s.userFormation) ? s.userFormation : '4-3-3',
      mentality: mentalityKeys.contains(s.userMentality) ? s.userMentality : 'balanced',
      pressing: s.userPressing.clamp(0, 2),
      tempo: s.userTempo.clamp(0, 2),
      width: s.userWidth.clamp(0, 2),
      passingStyle: s.userPassingStyle.clamp(0, 2),
      defensiveLine: s.userDefensiveLine.clamp(0, 2),
      attackFocus: attackFocusKeys.contains(s.userAttackFocus) ? s.userAttackFocus : 'balanced',
    );
    return base.copyWith(
      playerDuties: {for (final p in _userPlayers) p.playerId: p.duty},
      playerInstructions: {
        for (final p in _userPlayers)
          if (widget.career.playerInstructions[p.playerId] != null)
            p.playerId: List<PlayerInstruction>.of(
              widget.career.playerInstructions[p.playerId]!,
            ),
      },
    );
  }

  TacticalPlan _candidatePlan() => _plan(
        formation: _formation,
        mentality: _mentality,
        pressing: _pressing,
        tempo: _tempo,
        width: _width,
        passingStyle: _passingStyle,
        defensiveLine: _defensiveLine,
        attackFocus: _attackFocus,
      );

  TacticalPlan _plan({
    required String formation,
    required String mentality,
    required int pressing,
    required int tempo,
    required int width,
    required int passingStyle,
    required int defensiveLine,
    required String attackFocus,
  }) {
    final slotsByPlayer = {for (final p in _userPlayers) p.playerId: p.slot};
    return TacticalPlan(
      formation: formation,
      mentality: mentality,
      pressing: pressing,
      tempo: tempo,
      width: width,
      passingStyle: passingStyle,
      defensiveLine: defensiveLine,
      attackFocus: attackFocus,
      playerDuties: {
        for (final p in _userPlayers) p.playerId: _duties[p.playerId] ?? p.duty,
      },
      playerInstructions: {
        for (final entry in _instructions.entries)
          if (entry.value.isNotEmpty)
            entry.key: entry.value
                .where((i) =>
                    i.type.isAllowedForSlot(slotsByPlayer[entry.key] ?? 'CM') &&
                    i.isValid)
                .take(instructionLimitForSlot(slotsByPlayer[entry.key] ?? 'CM'))
                .toList(growable: false),
      },
    );
  }

  void _cycleDuty(String playerId) {
    final current = _duties[playerId] ??
        _userPlayers.firstWhere((p) => p.playerId == playerId).duty;
    final next = switch (current) {
      PlayerDuty.defend => PlayerDuty.support,
      PlayerDuty.support => PlayerDuty.attack,
      PlayerDuty.attack => PlayerDuty.defend,
    };
    setState(() => _duties[playerId] = next);
  }

  void _toggleInstruction(String playerId, IndividualInstruction type) {
    final player = _userPlayers.firstWhere((p) => p.playerId == playerId);
    final current = List<PlayerInstruction>.of(_instructions[playerId] ?? const []);
    final existing = current.indexWhere((i) => i.type == type);
    if (existing >= 0) {
      current.removeAt(existing);
    } else {
      final limit = instructionLimitForSlot(player.slot);
      if (current.length >= limit) current.removeAt(0);
      current.add(PlayerInstruction(type));
    }
    setState(() => _instructions[playerId] = current);
  }

  List<String?> _lineupFor(String formation) {
    final players = [..._userPlayers]..sort((a, b) => a.slotIndex.compareTo(b.slotIndex));
    final lineup = List<String?>.filled(11, null);
    for (var i = 0; i < players.length && i < 11; i++) {
      lineup[i] = players[i].playerId;
    }
    return lineup;
  }

  TacticalBoardData _boardFor(TacticalPlan plan) {
    final players = _userPlayers;
    return TacticalBoardData.buildFromLineup(
      data: widget.data,
      state: widget.career,
      plan: plan,
      lineup: _lineupFor(plan.formation),
      energyOverride: {for (final p in players) p.playerId: (p.energy / 100.0).clamp(0.0, 1.0)},
      yellowOverride: {for (final p in players) p.playerId: p.yellowCards},
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = usePhoneLayout(context);
    final portraitPhone = usePhonePortraitLayout(context);
    final landscapePhone = usePhoneLandscapeLayout(context);
    final height = phone
        ? size.height * 0.94
        : math.min(size.height * 0.92, 560.0);
    final width = phone ? size.width - 12 : math.min(size.width - 20, 920.0);
    final basePlan = _basePlan();
    final candidatePlan = _candidatePlan();
    final board = _boardFor(candidatePlan);
    final comparisonKey = '${widget.career.season}|${widget.career.isoDateValue}|'
        '${widget.initial.clockSeconds}|${widget.initial.homeScore}:${widget.initial.awayScore}|'
        '${_planSignature(basePlan)}|${_planSignature(candidatePlan)}';
    if (_comparisonResult == null || _comparisonKey != comparisonKey) {
      _comparisonResult = TacticalComparison.compareLive(
        widget.data,
        widget.career,
        snapshot: widget.initial,
        userIsHome: widget.userIsHome,
        base: basePlan,
        candidate: candidatePlan,
      );
      _comparisonKey = comparisonKey;
    }
    final comparison = _comparisonResult!;
    final verdictColor = comparison.improves
        ? AppColors.teal
        : (comparison.worsens ? AppColors.danger : AppColors.warning);
    final pitchArea = _buildInMatchPitchArea(board);
    final settingsArea = _buildInMatchSettingsArea(comparison, verdictColor);
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: EdgeInsets.all(phone ? 5 : 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 8 : 12, 8, phone ? 8 : 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 16, color: AppColors.accent),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(ArbStrings.ui_335, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${widget.club.shortName} · ${comparison.baseLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              if (portraitPhone) ...[
                Row(
                  children: [
                    Expanded(
                      child: _inMatchMobileTab(0, ArbStrings.ui_1275, Icons.sports_soccer_rounded),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _inMatchMobileTab(1, ArbStrings.ui_623, Icons.tune_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
              ],
              Expanded(
                child: portraitPhone
                    ? (_mobileTab == 0 ? pitchArea : settingsArea)
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: landscapePhone ? 6 : 5, child: pitchArea),
                          const SizedBox(width: 8),
                          Expanded(flex: landscapePhone ? 5 : 6, child: settingsArea),
                        ],
                      ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ArbStrings.ui_350,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 8.5, color: AppColors.textDim, height: 1.2),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(ArbStrings.cancel, style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    key: const ValueKey('apply-tactics'),
                    onPressed: _apply,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(ArbStrings.ui_287, style: TextStyle(fontSize: 11.5)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inMatchMobileTab(int index, String label, IconData icon) {
    final selected = _mobileTab == index;
    return InkWell(
      key: ValueKey('inmatch-mobile-tab-$index'),
      borderRadius: BorderRadius.circular(9),
      onTap: () => setState(() => _mobileTab = index),
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? AppColors.accent.withValues(alpha: 0.6) : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? AppColors.accent : AppColors.textMuted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppColors.accent : AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInMatchPitchArea(TacticalBoardData board) {
    final phone = usePhonePortraitLayout(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: phone ? 26 : 22,
          child: Row(
            children: [
              Text(
                ArbStrings.ui_336,
                style: TextStyle(
                  fontSize: phone ? 10.5 : 8,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                  color: AppColors.accent,
                ),
              ),
              const Spacer(),
              _layerToggle(ArbStrings.ui_337, _showArrows, () => setState(() => _showArrows = !_showArrows)),
              const SizedBox(width: 4),
              _layerToggle(ArbStrings.ui_338, _showLinks, () => setState(() => _showLinks = !_showLinks)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  ArbStrings.ui_1003(((board.averageCohesion * 100).round())),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: phone ? 10 : 8.2,
                    fontWeight: FontWeight.w800,
                    color: AppColors.teal,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: TacticalBoardPitch(
            data: board,
            showArrows: _showArrows,
            showLinks: _showLinks,
            showEmptySlots: false,
          ),
        ),
      ],
    );
  }

  Widget _buildInMatchSettingsArea(TacticalComparison comparison, Color verdictColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExplainCard(
          title: comparison.improves
              ? ArbStrings.ui_339
              : (comparison.worsens ? ArbStrings.ui_340 : ArbStrings.ui_341),
          icon: Icons.compare_arrows_rounded,
          color: verdictColor,
          evidence: [
            'xG: ${formatMetricNumber(comparison.baseXg)} → ${formatMetricNumber(comparison.candidateXg)} '
                '(${comparison.deltaXg >= 0 ? '+' : ''}${formatMetricNumber(comparison.deltaXg)})',
            ArbStrings.ui_1004((formatMetricNumber(comparison.baseOpponentXg)), (formatMetricNumber(comparison.candidateOpponentXg))),
            ArbStrings.ui_1005(((comparison.basePossession * 100).round()), ((comparison.candidatePossession * 100).round()), ((comparison.baseWinProbability * 100).round()), ((comparison.candidateWinProbability * 100).round())),
            for (final warning in comparison.warnings.take(2)) warning,
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _group(ArbStrings.ui_342, [
                  for (final f in formationNames)
                    _chip(f, _formation == f, () => setState(() => _formation = f)),
                ]),
                _group(ArbStrings.ui_343, [
                  for (final key in mentalityKeys)
                    _chip(mentalityLabelsRu[key] ?? key, _mentality == key, () => setState(() => _mentality = key)),
                ]),
                _group(ArbStrings.ui_344, [
                  for (var i = 0; i < defensiveLineLabelsRu.length; i++)
                    _chip(defensiveLineLabelsRu[i], _defensiveLine == i, () => setState(() => _defensiveLine = i)),
                ]),
                _group(ArbStrings.ui_345, [
                  for (final key in attackFocusKeys)
                    _chip(attackFocusLabelsRu[key] ?? key, _attackFocus == key, () => setState(() => _attackFocus = key)),
                ]),
                _group(ArbStrings.ui_346, [
                  for (var i = 0; i < pressingLabelsRu.length; i++)
                    _chip(pressingLabelsRu[i], _pressing == i, () => setState(() => _pressing = i)),
                ]),
                _group(ArbStrings.ui_347, [
                  for (var i = 0; i < tempoLabelsRu.length; i++)
                    _chip(tempoLabelsRu[i], _tempo == i, () => setState(() => _tempo = i)),
                ]),
                _group(ArbStrings.ui_348, [
                  for (var i = 0; i < widthLabelsRu.length; i++)
                    _chip(widthLabelsRu[i], _width == i, () => setState(() => _width = i)),
                ]),
                _group(ArbStrings.ui_349, [
                  for (var i = 0; i < passingStyleLabelsRu.length; i++)
                    _chip(passingStyleLabelsRu[i], _passingStyle == i, () => setState(() => _passingStyle = i)),
                ]),
                _group(ArbStrings.inMatchRolesTitle, [
                  for (final p in _userPlayers)
                    _chip(
                      '${p.shortName}: ${(_duties[p.playerId] ?? p.duty).label}',
                      false,
                      () => _cycleDuty(p.playerId),
                      key: ValueKey('inmatch-duty-${p.playerId}'),
                    ),
                ]),
                _group(ArbStrings.inMatchInstructionsTitle, [
                  for (final p in _userPlayers)
                    _chip(
                      p.shortName,
                      _selectedPlayerId == p.playerId,
                      () => setState(() => _selectedPlayerId = p.playerId),
                      key: ValueKey('inmatch-select-${p.playerId}'),
                    ),
                  if (_selectedPlayerId != null)
                    for (final type in const [
                      IndividualInstruction.stayWide,
                      IndividualInstruction.cutInside,
                      IndividualInstruction.runsBehind,
                      IndividualInstruction.dropDeep,
                      IndividualInstruction.holdPosition,
                      IndividualInstruction.dribbleMore,
                      IndividualInstruction.shootMore,
                      IndividualInstruction.crossMore,
                      IndividualInstruction.throughBalls,
                      IndividualInstruction.pressAggressive,
                      IndividualInstruction.easeOffTackle,
                    ])
                      if (type.isAllowedForSlot(
                        _userPlayers
                                .firstWhere((p) => p.playerId == _selectedPlayerId)
                                .slot,
                      ))
                        _chip(
                          type.label,
                          (_instructions[_selectedPlayerId!] ?? const [])
                              .any((i) => i.type == type),
                          () => _toggleInstruction(_selectedPlayerId!, type),
                          key: ValueKey('inmatch-instruction-${type.key}'),
                        ),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _layerToggle(String label, bool active, VoidCallback onTap) {
    final phone = usePhonePortraitLayout(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: phone ? 8 : 5, vertical: phone ? 4 : 2),
        decoration: BoxDecoration(
          color: active ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: phone ? 10 : 8.2,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _group(String title, List<Widget> chips) {
    final phone = usePhoneLayout(context);
    return Padding(
      padding: EdgeInsets.only(bottom: phone ? 9 : 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: phone ? 10.5 : 8.1,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.textMuted,
            ),
          ),
          SizedBox(height: phone ? 5 : 3),
          Wrap(spacing: phone ? 6 : 4, runSpacing: phone ? 6 : 4, children: chips),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap, {Key? key}) {
    final phone = usePhoneLayout(context);
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(phone ? 9 : 7),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: phone ? 10 : 8, vertical: phone ? 7 : 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(phone ? 9 : 7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: phone ? 11.5 : 10,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.text,
          ),
        ),
      ),
    );
  }

  void _apply() {
    final base = _basePlan();
    final candidate = _candidatePlan();
    final dutyChanges = <String, PlayerDuty>{};
    for (final p in _userPlayers) {
      final next = candidate.dutyFor(p.playerId, p.slot);
      if (next != p.duty) dutyChanges[p.playerId] = next;
    }
    final instructionChanges = <String, List<PlayerInstruction>>{};
    for (final p in _userPlayers) {
      final before = base.instructionsFor(p.playerId);
      final after = candidate.instructionsFor(p.playerId);
      final same = before.length == after.length &&
          List.generate(before.length, (i) => before[i] == after[i])
              .every((sameItem) => sameItem);
      if (!same) instructionChanges[p.playerId] = after;
    }
    final orders = CoachOrders(
      formation: _formation != base.formation ? _formation : null,
      mentality: _mentality != base.mentality ? _mentality : null,
      pressing: _pressing != base.pressing ? _pressing : null,
      tempo: _tempo != base.tempo ? _tempo : null,
      width: _width != base.width ? _width : null,
      passingStyle: _passingStyle != base.passingStyle ? _passingStyle : null,
      defensiveLine: _defensiveLine != base.defensiveLine ? _defensiveLine : null,
      attackFocus: _attackFocus != base.attackFocus ? _attackFocus : null,
      playerDuties: dutyChanges.isEmpty ? null : dutyChanges,
      playerInstructions: instructionChanges.isEmpty ? null : instructionChanges,
    );
    Navigator.of(context).pop(orders.isEmpty ? null : orders);
  }
}

// ---------------------------------------------------------------------------
// Диалог замены
// ---------------------------------------------------------------------------

class InMatchSubstitutionDialog extends StatefulWidget {
  const InMatchSubstitutionDialog({
    super.key,
    required this.initial,
    required this.userIsHome,
    required this.club,
  });

  final MatchSnapshot initial;
  final bool userIsHome;
  final Club club;

  @override
  State<InMatchSubstitutionDialog> createState() => _InMatchSubstitutionDialogState();
}

class _InMatchSubstitutionDialogState extends State<InMatchSubstitutionDialog> {
  String? _outId;
  String? _inId;

  @override
  Widget build(BuildContext context) {
    final s = widget.initial;
    final activeOnPitch = widget.userIsHome ? s.homePlayers : s.awayPlayers;
    final injuredOnPitch = widget.userIsHome ? s.homeInactive : s.awayInactive;
    final onPitch = [...activeOnPitch, ...injuredOnPitch];
    final bench = widget.userIsHome ? s.homeBench : s.awayBench;
    final remaining = s.userSubsRemaining;
    final out = _outId == null ? null : _firstOrNull(onPitch.where((p) => p.playerId == _outId));
    final incoming = _inId == null ? null : _firstOrNull(bench.where((p) => p.playerId == _inId));
    // Вратаря можно заменить только вратарём, а полевого — полевым.
    final validPair = out != null &&
        incoming != null &&
        remaining > 0 &&
        ((out.slot == 'GK') == (incoming.positionGroup == 'GK'));
    final selectingGk = _outId != null && out != null && out.slot == 'GK';
    final selectingOutfield = _outId != null && out != null && out.slot != 'GK';
    final phone = usePhoneLayout(context);
    final height = math.min(
      MediaQuery.sizeOf(context).height * (phone ? 0.84 : 0.88),
      phone ? 520.0 : 330.0,
    );
    final width = math.min(MediaQuery.sizeOf(context).width - (phone ? 12 : 24), 580.0);

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: EdgeInsets.all(phone ? 6 : 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border),
      ),
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: EdgeInsets.fromLTRB(phone ? 10 : 12, 9, phone ? 10 : 12, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.swap_horiz_rounded, size: 16, color: AppColors.accent),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(ArbStrings.ui_281, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      ArbStrings.ui_1006((remaining), (widget.club.shortName)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 9.5, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (remaining <= 0 || bench.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      ArbStrings.ui_351,
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              ArbStrings.ui_352,
                              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 3),
                            Expanded(
                              child: ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: onPitch.length,
                                itemBuilder: (context, index) {
                                  final p = onPitch[index];
                                  final selected = _outId == p.playerId;
                                  return _playerRow(
                                    key: ValueKey('half-out-${p.playerId}'),
                                    title: p.shortName,
                                    subtitle: ArbStrings.ui_1007(
                                      (positionLabel(p.slot)),
                                      (p.energy.round()),
                                      (p.injured
                                          ? ArbStrings.ui_1255
                                          : (p.yellowCards > 0 ? ArbStrings.ui_1226 : '')),
                                    ),
                                    selected: selected,
                                    onTap: () => setState(() {
                                      _outId = selected ? null : p.playerId;
                                      if (_outId == p.playerId && _inId != null) {
                                        // оставляем выбранного на скамейке
                                      }
                                    }),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              ArbStrings.ui_353,
                              style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 3),
                            Expanded(
                              child: ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: bench.length,
                                itemBuilder: (context, index) {
                                  final p = bench[index];
                                  final selected = _inId == p.playerId;
                                  return _playerRow(
                                    key: ValueKey('half-in-${p.playerId}'),
                                    title: p.shortName,
                                    subtitle: positionLabel(p.primaryPosition),
                                    selected: selected,
                                    onTap: () {
                                      if ((selectingGk && p.positionGroup != 'GK') ||
                                          (selectingOutfield && p.positionGroup == 'GK')) {
                                        return;
                                      }
                                      setState(() => _inId = selected ? null : p.playerId);
                                    },
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      out == null
                          ? ArbStrings.ui_354
                          : incoming == null
                              ? ArbStrings.ui_1008((out.shortName))
                              : ArbStrings.ui_1009((out.shortName), (incoming.shortName)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, color: AppColors.textMuted, height: 1.2),
                    ),
                  ),
                  if (phone) ...[
                    const SizedBox(width: 4),
                    Flexible(
                      child: SizedBox(
                        height: 36,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(ArbStrings.cancel, style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: SizedBox(
                        height: 36,
                        child: FilledButton(
                          key: const ValueKey('confirm-substitution'),
                          onPressed: validPair
                              ? () => Navigator.of(context).pop(CoachOrders(substitutions: [
                                    MatchSubstitution(outPlayerId: out.playerId, inPlayerId: incoming.playerId),
                                  ]))
                              : null,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(ArbStrings.ui_355, style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(ArbStrings.cancel, style: TextStyle(fontSize: 11)),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      key: const ValueKey('confirm-substitution'),
                      onPressed: validPair
                          ? () => Navigator.of(context).pop(CoachOrders(substitutions: [
                                MatchSubstitution(outPlayerId: out.playerId, inPlayerId: incoming.playerId),
                              ]))
                          : null,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(ArbStrings.ui_355, style: TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _playerRow({
    required Key key,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        margin: const EdgeInsets.only(bottom: 3),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.16) : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: usePhoneLayout(context) ? 12 : 10.5,
                fontWeight: FontWeight.w800,
                color: selected ? AppColors.accent : AppColors.text,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: usePhoneLayout(context) ? 10 : 8.5,
                color: AppColors.textMuted,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Вспышка и конфетти при забитом голе (одна короткая анимация без blur).
class _GoalCelebrationPainter extends CustomPainter {
  const _GoalCelebrationPainter({required this.progress, required this.colors});

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = (1 - progress).clamp(0.0, 1.0);
    // Мягкая вспышка по краям экрана.
    final flash = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.05,
        colors: [
          Colors.transparent,
          AppColors.accent.withValues(alpha: 0.30 * fade),
        ],
        stops: const [0.45, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, flash);

    // Конфетти: детерминированные частицы в цветах клубов.
    final rng = math.Random(17);
    final count = 46;
    for (var i = 0; i < count; i++) {
      final startX = rng.nextDouble();
      final speed = 0.35 + rng.nextDouble() * 0.55;
      final drift = (rng.nextDouble() - 0.5) * 0.5;
      final rotation = rng.nextDouble() * math.pi;
      final color = colors[i % colors.length];

      final x = (startX + drift * progress) * size.width;
      final y = (-0.08 + speed * progress + 0.55 * progress * progress) * size.height;
      final particleSize = (3.0 + rng.nextDouble() * 4.0);
      final paint = Paint()..color = color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rotation + progress * 7);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: particleSize * 1.7, height: particleSize * 0.7),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _GoalCelebrationPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.colors != colors;
}
